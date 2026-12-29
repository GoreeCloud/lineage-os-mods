"""Build or check the GoreeCloud add-on package for LineageOS recovery.

The package installs the apps named in addon/addon.json into the system, or
removes them again. It can also remove other apps that were added to the system,
and the LineageOS apps in the reviewed stock_removed list. APKs are given at build time and never kept in this
repository. Each one must match its reviewed checksum, package, version and
signer, and must not be a debug build.
"""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import zipfile

from tools.bootanimation import write_entry
from tools.resource_pack import publish

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "addon"
SCRIPT_PATH = "system/addon.d/60-goreecloud.sh"
RECEIPT_PATH = "product/etc/goreecloud/addon.list"
REPLACED = "product/media/bootanimation.zip"
META = "META-INF/com/google/android/"
MAX_APK = 200 * 1024 * 1024
MAX_PACKAGE = 1024 * 1024 * 1024
HEX64 = re.compile(r"[0-9a-f]{64}")
# The public Android debug certificate names; anyone can hold such a key.
DEBUG_SIGNER = re.compile(r"CN=Android Debug\b", re.I)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def load_config(path=ADDON / "addon.json"):
    config = json.loads(Path(path).read_text(encoding="utf-8"))
    if config["schema"] != 1:
        raise ValueError("unknown addon.json schema")
    if not re.fullmatch(r"\d+\.\d+\.\d+(-[a-z]+\.\d+)?", config["version"]):
        raise ValueError("invalid add-on version")
    target = config["target"]
    if not re.fullmatch(r"[a-z0-9_]+", target["device"]) or type(target["sdk"]) is not int \
            or not re.fullmatch(r"\d+", target["lineage_major"]):
        raise ValueError("invalid target")
    if not config["apps"]:
        raise ValueError("no apps listed")
    names, packages = set(), set()
    for app in config["apps"]:
        if not re.fullmatch(r"GoreeCloud[A-Za-z0-9]+", app["name"]):
            raise ValueError(f"invalid app folder name: {app['name']}")
        if not re.fullmatch(r"com\.goreecloud(\.[a-z][a-z0-9_]*)+", app["package"]):
            raise ValueError(f"not a GoreeCloud package: {app['package']}")
        if type(app["version_code"]) is not int or app["version_code"] < 1:
            raise ValueError(f"invalid version code: {app['package']}")
        for key in ("sha256", "signer_sha256"):
            if not HEX64.fullmatch(app[key]):
                raise ValueError(f"invalid {key}: {app['package']}")
        if app["name"] in names or app["package"] in packages:
            raise ValueError(f"listed twice: {app['package']}")
        privileged, allowed = app.get("privileged", False), app.get("permissions", [])
        if type(privileged) is not bool or bool(allowed) != privileged or len(set(allowed)) != len(allowed) \
                or not all(re.fullmatch(r"(android|lineageos)\.permission\.[A-Z_]+", p) for p in allowed):
            raise ValueError(f"system permissions not accepted: {app['package']}")
        names.add(app["name"])
        packages.add(app["package"])
    stock_paths_seen = set()
    for stock in config.get("stock_removed", []):
        if not re.fullmatch(r"(product|system_ext)/(priv-)?app/[A-Za-z0-9._+-]+", stock["path"]) or ".." in stock["path"] or "." in stock["path"].split("/"):
            raise ValueError(f"not an app folder: {stock['path']}")
        if not re.fullmatch(r"[a-z][a-z0-9_]*(\.[a-z][A-Za-z0-9_]*)+", stock["package"]):
            raise ValueError(f"invalid package: {stock['package']}")
        if stock["package"] in packages or stock["path"].rsplit("/", 1)[-1] in names:
            raise ValueError(f"both installed and removed: {stock['package']}")
        if stock["path"] in stock_paths_seen:
            raise ValueError("stock removal path listed twice")
        stock_paths_seen.add(stock["path"])
        packages.add(stock["package"])
    for entry in config.get("replaced", []):
        if entry["path"] != REPLACED or not HEX64.fullmatch(entry["sha256"]) or entry["source"] != Path(entry["source"]).name:
            raise ValueError(f"not a file that may be replaced: {entry['path']}")
    if len(config.get("replaced", [])) > 1:
        raise ValueError("a file is replaced twice")
    return config


def stock_paths(config):
    return [stock["path"] for stock in config.get("stock_removed", [])]


def app_path(app):
    folder = "priv-app" if app.get("privileged") else "app"
    return f"product/{folder}/{app['name']}/{app['name']}.apk"


def permission_path(app):
    return f"product/etc/permissions/privapp-permissions-{app['name']}.xml"


def permission_list(app):
    """Android gives an app these permissions only when a file of the system names them."""
    lines = "".join(f'        <permission name="{p}" />\n' for p in sorted(app["permissions"]))
    return (f'<?xml version="1.0" encoding="utf-8"?>\n<permissions>\n    <privapp-permissions package="{app["package"]}">\n'
            f'{lines}    </privapp-permissions>\n</permissions>\n').encode()


def extra_files(config):
    """Everything besides the apps: permission lists and the file that replaces one of LineageOS."""
    files = {permission_path(a): permission_list(a) for a in config["apps"] if a.get("privileged")}
    for entry in config.get("replaced", []):
        data = (ADDON / "files" / entry["source"]).read_bytes()
        if sha256(data) != entry["sha256"]:
            raise ValueError(f"checksum differs from the reviewed one: {entry['source']}")
        files[entry["path"]] = data
    return files


def overlaps(a, b):
    return a == b or a.startswith(b + "/") or b.startswith(a + "/")


def read_keep(path, own=()):
    """Folders or files already on the phone that the update script must keep."""
    if path is None:
        return []
    entries = []
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        entry = line.strip()
        if not entry or entry.startswith("#"):
            continue
        if ".." in entry or "." in entry.split("/") or not re.fullmatch(r"(product|system_ext)(/[A-Za-z0-9._+-]+){2,}", entry):
            raise ValueError(f"invalid keep entry: {entry}")
        if any(overlaps(p, entry) for p in own):
            raise ValueError(f"the add-on installs this itself: {entry}")
        if entry not in entries:
            entries.append(entry)
    return entries


def read_drop(path, own=(), keep=()):
    """Other additions to take out of the system: an app's folder or a settings file."""
    if path is None:
        return []
    entries = []
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        entry = line.strip()
        if not entry or entry.startswith("#"):
            continue
        if ".." in entry or "." in entry.split("/") or not re.fullmatch(
                r"(product|system_ext)/(priv-)?app/[A-Za-z0-9._+-]+|product/etc/sysconfig/[A-Za-z0-9._+-]+\.xml", entry):
            raise ValueError(f"cannot be removed: {entry}")
        if any(overlaps(p, entry) for p in own):
            raise ValueError(f"the add-on installs this itself: {entry}")
        if any(overlaps(k, entry) for k in keep):
            raise ValueError(f"both kept and removed: {entry}")
        if entry not in entries:
            entries.append(entry)
    return entries


def validate_keep_stock(config, keep):
    """Refuse a backup entry that would be removed by the OTA script."""
    if any(overlaps(k, stock) for k in keep for stock in stock_paths(config)):
        raise ValueError("a stock removal overlaps a kept path")


def modification_preview(config, keep=(), drop=()):
    """Describe the reviewed manifest only; never infer device state."""
    validate_keep_stock(config, keep)
    apps = sorted(config["apps"], key=lambda a: a["package"])
    files = [
        {"path": app_path(a), "operation": "install-apk", "sha256": a["sha256"]}
        for a in apps
    ]
    files += [
        {"path": permission_path(a), "operation": "write-allowlist",
         "sha256": sha256(permission_list(a))}
        for a in apps if a.get("privileged")
    ]
    files += [
        {"path": e["path"], "operation": "replace", "sha256": e["sha256"]}
        for e in config.get("replaced", [])
    ]
    files += [
        {"path": SCRIPT_PATH, "operation": "generate-ota-script"},
        {"path": RECEIPT_PATH, "operation": "generate-install-receipt"},
    ]
    return {
        "schema": 1,
        "scope": "manifest-intent-only",
        "device_verified": False,
        "install_authorized": False,
        "version": config["version"],
        "target": config["target"],
        "apps": [{"package": a["package"], "version_name": a["version_name"],
                  "version_code": a["version_code"], "signer_sha256": a["signer_sha256"],
                  "privileged": a.get("privileged", False),
                  "permissions": sorted(a.get("permissions", []))} for a in apps],
        "files": sorted(files, key=lambda f: f["path"]),
        "stock_removals": sorted(stock_paths(config)),
        "additional_removals": sorted(set(drop) - set(stock_paths(config))),
        "ota_keep": sorted(set(keep)),
        "limitations": ["No device, APK, ROM or recovery validation performed",
                        "No rollback or installation authorization established"],
    }


def build_tools(explicit=None):
    """Newest Android build-tools folder that has both needed programs."""
    if explicit:
        folders = [Path(explicit)]
    else:
        sdk = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT") or Path.home() / "Android/Sdk"
        found = [d for d in (Path(sdk) / "build-tools").glob("*") if re.fullmatch(r"\d+(\.\d+)*", d.name)]
        folders = sorted(found, key=lambda d: [int(n) for n in d.name.split(".")], reverse=True)
    for folder in folders:
        if (folder / "aapt2").is_file() and (folder / "apksigner").is_file():
            return folder
    raise ValueError("Android build-tools with aapt2 and apksigner not found")


def run(*command):
    done = subprocess.run([str(c) for c in command], capture_output=True, text=True, timeout=120)
    if done.returncode:
        raise ValueError(f"{Path(command[0]).name} refused {Path(command[-1]).name}")
    return done.stdout


def inspect_apk(path, tools):
    """Identity of an APK as Android's own tools report it."""
    certs = run(tools / "apksigner", "verify", "--print-certs", path)
    badging = run(tools / "aapt2", "dump", "badging", path)
    first = re.search(r"^package: name='([^']+)' versionCode='(\d+)' versionName='([^']*)'", badging, re.M)
    signers = re.findall(r"^Signer .*certificate SHA-256 digest: ([0-9a-f]{64})$", certs, re.M)
    if not first:
        raise ValueError(f"no package name in {path.name}")
    with zipfile.ZipFile(path) as z:
        packed = [i.filename for i in z.infolist()
                  if i.filename.startswith("lib/arm64-v8a/") and i.compress_type != zipfile.ZIP_STORED]
    return {
        "package": first[1], "version_code": int(first[2]), "version_name": first[3],
        "signers": sorted(set(signers)), "debug_signer": bool(DEBUG_SIGNER.search(certs)),
        "debuggable": bool(re.search(r"^application-debuggable", badging, re.M)),
        "packed_libs": packed, "permissions": sorted(set(re.findall(r"^uses-permission: name='([^']+)'", badging, re.M))),
    }


def check_apk(app, path, tools, inspect=inspect_apk):
    """Return the APK's bytes, or refuse it with the reason."""
    name = app["package"]
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"{name}: {path.name} is missing")
    if path.stat().st_size > MAX_APK:
        raise ValueError(f"{name}: file is too large")
    data = path.read_bytes()
    if sha256(data) != app["sha256"]:
        raise ValueError(f"{name}: checksum differs from the reviewed one")
    seen = inspect(path, tools)
    if (seen["package"], seen["version_code"], seen["version_name"]) != (name, app["version_code"], app["version_name"]):
        raise ValueError(f"{name}: package or version differs from the reviewed one")
    if seen["debug_signer"]:
        raise ValueError(f"{name}: signed with the Android debug key")
    if seen["signers"] != [app["signer_sha256"]]:
        raise ValueError(f"{name}: signer differs from the reviewed one")
    if seen["debuggable"]:
        raise ValueError(f"{name}: debug build")
    if seen["packed_libs"]:
        # Android does not unpack these for an app inside the system.
        raise ValueError(f"{name}: compressed native libraries would not load from the system")
    if set(app.get("permissions", [])) - set(seen["permissions"]):
        raise ValueError(f"{name}: a listed system permission is not asked for by the app")
    return data


def update_script(files, keep, stock=()):
    text = (ADDON / "recovery/60-goreecloud.sh").read_text(encoding="utf-8")
    if any(text.count(mark) != 1 for mark in ("@FILES@", "@KEPT@", "@STOCK@")):
        raise ValueError("update script template changed")
    return text.replace("@FILES@", "\n".join(files)).replace("@KEPT@", "\n".join(keep)).replace("@STOCK@", "\n".join(stock)).encode()


def stamp(listing):
    """A date from 2035 on for the installed app folders, different for each content."""
    return 2051222400 + int(sha256(listing)[:6], 16)


def conf(config, mode, listing=b""):
    target = config["target"]
    return (f"mode={mode}\nversion={config['version']}\ndevice={target['device']}\n"
            f"sdk={target['sdk']}\nlineage_major={target['lineage_major']}\nstamp={stamp(listing)}\n").encode()


def package_bytes(config, mode, apks=None, keep=(), drop=()):
    """apks maps a package name to its already checked bytes."""
    entries = [("lib.sh", (ADDON / "recovery/lib.sh").read_bytes())]
    if mode == "install":
        validate_keep_stock(config, keep)
        payload = {app_path(a): apks[a["package"]] for a in config["apps"]} | extra_files(config)
        payload[SCRIPT_PATH] = update_script(sorted(payload) + [RECEIPT_PATH], keep, stock_paths(config))
        drop = [*drop, *(p for p in stock_paths(config) if p not in drop)]
        # The update script goes last: it must only exist once the apps do.
        order = sorted(p for p in payload if p != SCRIPT_PATH) + [SCRIPT_PATH]
        listing = "".join(f"{sha256(payload[p])} {len(payload[p])} {p}\n" for p in order)
        entries.append(("payload.list", listing.encode()))
        if drop:
            entries.append(("drop.list", "".join(f"{d}\n" for d in drop).encode()))
        entries += [("payload/" + p, payload[p]) for p in order]
        entries.append(("addon.conf", conf(config, mode, listing.encode())))
    elif mode == "remove":
        entries.append(("addon.conf", conf(config, mode)))
    else:
        raise ValueError("mode must be install or remove")
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as z:
        write_entry(z, META + "update-binary", (ADDON / "recovery/update-binary").read_bytes())
        write_entry(z, META + "updater-script", b"# See update-binary.\n")
        for name, data in entries:
            write_entry(z, name, data)
    return out.getvalue()


def check_package(data):
    """Read a finished package back and compare it with its own list."""
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        names = z.namelist()
        if len(names) != len(set(names)) or z.testzip():
            raise ValueError("damaged package")
        settings = dict(line.split("=", 1) for line in z.read("addon.conf").decode().splitlines())
        settings["drop"] = z.read("drop.list").decode().splitlines() if "drop.list" in names else []
        listed = []
        if settings["mode"] == "install":
            for line in z.read("payload.list").decode().splitlines():
                digest, size, path = line.split(" ")
                body = z.read("payload/" + path)
                if sha256(body) != digest or len(body) != int(size):
                    raise ValueError(f"list does not match: {path}")
                listed.append({"path": path, "size": int(size), "sha256": digest})
        if {n for n in names if n.startswith("payload/")} != {"payload/" + e["path"] for e in listed}:
            raise ValueError("unlisted file in the package")
        for name in ("lib.sh", META + "update-binary"):
            source = ADDON / "recovery" / name.rsplit("/", 1)[-1]
            if z.read(name) != source.read_bytes():
                raise ValueError(f"{name} is not this version of the installer")
    return settings, listed


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    build = commands.add_parser("build", help="make a package")
    build.add_argument("package", type=Path)
    build.add_argument("--mode", choices=["install", "remove"], default="install")
    build.add_argument("--apks", type=Path, help="folder with <package name>.apk for every listed app")
    build.add_argument("--keep", type=Path, help="private list of other additions the update script must keep")
    build.add_argument("--drop", type=Path, help="private list of other additions to remove from the system")
    build.add_argument("--build-tools", type=Path)
    preview = commands.add_parser("preview", help="show manifest intent as JSON without installing")
    preview.add_argument("--keep", type=Path, help="optional private keep list")
    preview.add_argument("--drop", type=Path, help="optional private drop list")
    check = commands.add_parser("check", help="read a finished package back")
    check.add_argument("package", type=Path)
    args = parser.parse_args()
    try:
        config = load_config()
        if args.command == "preview":
            own = [app_path(a) for a in config["apps"]] + [*extra_files(config), RECEIPT_PATH]
            keep = read_keep(args.keep, own)
            drop = read_drop(args.drop, own, keep)
            print(json.dumps(modification_preview(config, keep, drop), indent=2, sort_keys=True))
            return 0
        if args.command == "build":
            apks, keep, drop = {}, [], []
            if args.mode == "install":
                if not args.apks:
                    raise ValueError("--apks is required")
                own = [app_path(a) for a in config["apps"]] + [*extra_files(config), RECEIPT_PATH]
                keep = read_keep(args.keep, own)
                drop = read_drop(args.drop, own, keep)
                validate_keep_stock(config, keep)
                tools = build_tools(args.build_tools)
                apks = {a["package"]: check_apk(a, args.apks / f"{a['package']}.apk", tools) for a in config["apps"]}
            elif args.keep or args.drop:
                raise ValueError("--keep and --drop belong to an install package")
            data = package_bytes(config, args.mode, apks, keep, drop)
            check_package(data)
            publish(args.package, data)
        else:
            if args.package.stat().st_size > MAX_PACKAGE:
                raise ValueError("package is too large")
            data = args.package.read_bytes()
        settings, listed = check_package(data)
        print(f"{settings['mode']} package {settings['version']} for {settings['device']}, "
              f"SDK {settings['sdk']}: {len(listed)} files, {len(data)} bytes")
        for entry in listed:
            print(f"  {entry['path']}")
        for entry in settings["drop"]:
            print(f"  removes {entry}")
        print("SHA-256:", sha256(data))
        return 0
    except (OSError, ValueError, KeyError, TypeError, zipfile.BadZipFile, subprocess.SubprocessError) as error:
        print("BLOCKED:", error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
