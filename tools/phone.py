"""Check a connected phone against an add-on package before it is installed.

Reads only. It never restarts the phone, changes a setting or installs anything.
It can save the files the package would replace, so they can be put back later.
"""
import argparse
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import zipfile

from tools import addon

MIN_BATTERY = 40
# LineageOS gives all its own system files this one date.
ROM_DATE = 1230768000


class Phone:
    def __init__(self, adb="adb"):
        self.adb = adb

    def _run(self, *args, timeout=120):
        # -d: the phone on the USB cable, never an emulator that also runs.
        return subprocess.run([self.adb, "-d", *args], capture_output=True, text=True, timeout=timeout)

    def devices(self):
        lines = [line.split() for line in self._run("devices", "-l").stdout.splitlines()[1:]]
        return [words[1] for words in lines if any(w.startswith("usb:") for w in words)]

    def shell(self, command):
        return self._run("shell", command).stdout.replace("\r", "").strip()

    def prop(self, name):
        return self.shell(f"getprop {name}")

    def pull(self, source, target):
        done = self._run("pull", source, str(target))
        if done.returncode:
            raise ValueError(f"could not read {source} from the phone")


def package_paths(phone, package):
    out = phone.shell(f"pm path --user 0 {package}")
    return [line[8:] for line in out.splitlines() if line.startswith("package:")]


def free_kb(phone, folder):
    fields = phone.shell(f"df -kP {folder} | tail -n 1").split()
    return int(fields[3])


def check_drop(phone, drop, stock=()):
    """Refuse to remove anything that LineageOS or another add-on put there."""
    problems, notes = [], []
    reviewed = {s["path"]: s for s in stock}
    others = phone.shell("for f in /system/addon.d/*.sh; do case $f in *goreecloud*) ;; *) cat $f ;; esac; done").splitlines()
    for entry in drop:
        date = phone.shell(f"stat -c %Y /{entry} 2>/dev/null")
        if not date:
            notes.append(f"already gone: {entry}")
        elif entry in reviewed:
            # Named in addon.json on purpose. It must be exactly the app we mean.
            # Android also lists every package whose name only begins like that.
            package = reviewed[entry]["package"]
            owners = [line for line in phone.shell(f"pm list packages -f -u --user 0 {package}").splitlines() if line.strip().endswith("=" + package)]
            if len(owners) != 1 or f"/{entry}/" not in owners[0]:
                problems.append(f"not the app that was reviewed: {entry}")
            else:
                notes.append(f"LineageOS app, will be removed and stay removed: {reviewed[entry]['name']}")
        elif int(date) == ROM_DATE:
            problems.append(f"part of LineageOS itself, not removed: {entry}")
        elif any(line == entry or line.startswith(entry + "/") for line in others):
            problems.append(f"belongs to another add-on, not removed: {entry}")
        else:
            notes.append(f"will be removed from the system: {entry}")
    return problems, notes


def check_privileged(phone, config, asked):
    """A system app that asks for more than its list allows stops Android from starting."""
    problems = []
    for app in config["apps"]:
        if not app.get("privileged"):
            continue
        for name in asked[app["package"]]:
            seen = re.search(r"\bprot=(\S+)", phone.shell(f"dumpsys package permission {name}"))
            if seen and "privileged" in seen[1].split("|") and name not in app["permissions"]:
                problems.append(f"{app['package']}: {name} must be in its list, or the phone would not start")
            if name in app["permissions"] and not (seen and "privileged" in seen[1].split("|")):
                problems.append(f"{app['package']}: {name} is not a permission that this list can give")
    return problems


def examine(phone, config, listed, keep, tools, inspect=addon.inspect_apk, backup=None, drop=(), asked=None):
    """Return (problems, notes)."""
    problems, notes = [], []
    if phone.devices() != ["device"]:
        return ["connect exactly one phone and allow USB debugging on it"], notes
    target = config["target"]
    version = phone.prop("ro.lineage.version")
    if not re.fullmatch(rf"{target['lineage_major']}\.\d+-.*-{target['device']}", version):
        problems.append(f"the phone runs '{version}', not LineageOS {target['lineage_major']} for {target['device']}")
    if phone.prop("ro.build.version.sdk") != str(target["sdk"]):
        problems.append(f"the phone is not on Android SDK {target['sdk']}")
    if phone.prop("ro.boot.dynamic_partitions") != "true" or phone.prop("ro.boot.slot_suffix") not in ("_a", "_b"):
        problems.append("unsupported partition layout")
    level = re.search(r"^\s*level: (\d+)$", phone.shell("dumpsys battery"), re.M)
    if not level or int(level[1]) < MIN_BATTERY:
        problems.append(f"charge the phone to at least {MIN_BATTERY}% first")
    need = sum(e["size"] // 1024 + 4 for e in listed if e["path"].startswith("product/")) + 8192
    free = free_kb(phone, "/product")
    if free < need:
        problems.append(f"/product needs {need} KB and has {free} KB free")
    notes.append(f"{version}, {free // 1024} MB free on /product")

    with tempfile.TemporaryDirectory(prefix="gc-phone-") as folder:
        for app in config["apps"]:
            name = app["package"]
            sources = set(package_paths(phone, name))
            system_file = "/" + addon.app_path(app)
            if phone.shell(f"[ -f {system_file} ] && echo yes") == "yes":
                sources.add(system_file)
            if not sources:
                notes.append(f"{name}: new on this phone")
            for number, source in enumerate(sorted(sources)):
                copy = Path(folder) / f"{name}.{number}.apk"
                phone.pull(source, copy)
                seen = inspect(copy, tools)
                where = "system" if source.startswith("/product/") else "user"
                # Android erases an app's data when the system copy has another signer.
                if seen["signers"] != [app["signer_sha256"]]:
                    problems.append(f"{name}: the installed {where} copy has another signer, its data would be lost")
                notes.append(f"{name}: {where} copy {seen['version_name']} ({seen['version_code']}), "
                             f"package has {app['version_name']} ({app['version_code']})")
                if where == "user" and seen["version_code"] > app["version_code"]:
                    notes.append(f"{name}: the newer user copy stays in use")
    for entry in keep:
        if phone.shell(f"[ -e /{entry} ] && echo yes") != "yes":
            problems.append(f"to be kept, but not on the phone: {entry}")
    problems += check_privileged(phone, config, asked or {})
    more, about = check_drop(phone, drop, config.get("stock_removed", []))
    problems += more
    notes += about
    if backup is not None and not problems:
        backup.mkdir(mode=0o700)
        for entry in drop:
            if phone.shell(f"[ -e /{entry} ] && echo yes") == "yes":
                copy = backup / entry
                copy.parent.mkdir(parents=True, exist_ok=True)
                phone.pull("/" + entry, copy)
                notes.append(f"saved {entry}")
        for entry in listed:
            if phone.shell(f"[ -f /{entry['path']} ] && echo yes") == "yes":
                copy = backup / entry["path"]
                copy.parent.mkdir(parents=True, exist_ok=True)
                phone.pull("/" + entry["path"], copy)
                notes.append(f"saved the current {entry['path']}")
    return problems, notes


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("package", type=Path)
    parser.add_argument("--keep", type=Path, help="the same private list the package was built with")
    parser.add_argument("--backup", type=Path, help="new folder for the files that would be replaced")
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--build-tools", type=Path)
    args = parser.parse_args()
    try:
        config = addon.load_config()
        settings, listed = addon.check_package(args.package.read_bytes())
        if settings["mode"] == "install":
            expected = {addon.app_path(a): a["sha256"] for a in config["apps"]}
            expected.update({path: addon.sha256(data) for path, data in addon.extra_files(config).items()})
            if {e["path"]: e["sha256"] for e in listed if e["path"] != addon.SCRIPT_PATH} != expected:
                raise ValueError("the package was not built from this addon.json")
        tools, asked = addon.build_tools(args.build_tools), {}
        with zipfile.ZipFile(args.package) as z, tempfile.TemporaryDirectory(prefix="gc-asked-") as folder:
            for app in config["apps"]:
                if app.get("privileged") and settings["mode"] == "install":
                    copy = Path(folder) / f"{app['package']}.apk"
                    copy.write_bytes(z.read("payload/" + addon.app_path(app)))
                    asked[app["package"]] = addon.inspect_apk(copy, tools)["permissions"]
        problems, notes = examine(Phone(args.adb), config, listed, addon.read_keep(args.keep),
                                  tools, backup=args.backup, drop=settings["drop"], asked=asked)
        for note in notes:
            print(" ", note)
        for problem in problems:
            print("BLOCKED:", problem, file=sys.stderr)
        print("Not ready." if problems else "The phone matches. Nothing was changed on it.")
        return 1 if problems else 0
    except (OSError, ValueError, KeyError, TypeError, IndexError, zipfile.BadZipFile, subprocess.SubprocessError) as error:
        print("BLOCKED:", error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
