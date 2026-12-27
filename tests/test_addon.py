import copy
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
import zipfile

from tools import addon, phone

ROOT = Path(__file__).resolve().parents[1]
SHELLS = [s for s in (["dash"], ["busybox", "sh"]) if shutil.which(s[0])]


def fake_config(apks):
    config = copy.deepcopy(addon.load_config())
    for app in config["apps"]:
        app["sha256"] = addon.sha256(apks[app["package"]])
    return config


def identity(app, **changes):
    seen = {"package": app["package"], "version_code": app["version_code"], "version_name": app["version_name"],
            "signers": [app["signer_sha256"]], "debug_signer": False, "debuggable": False, "packed_libs": [],
            "permissions": ["android.permission.VIBRATE", *app.get("permissions", [])]}
    return {**seen, **changes}


class Config(unittest.TestCase):
    def test_shipped_list_is_valid(self):
        config = addon.load_config()
        self.assertEqual(config["target"], {"device": "dre", "sdk": 37, "lineage_major": "24"})

    def test_bad_entries_are_refused(self):
        good = json.loads((ROOT / "addon/addon.json").read_text())
        changes = [("package", "org.example.app"), ("name", "../x"), ("version_code", "79"),
                   ("sha256", "0" * 63), ("signer_sha256", "G" * 64), ("package", good["apps"][1]["package"])]
        for key, value in changes:
            with self.subTest(key=key, value=value), tempfile.TemporaryDirectory() as folder:
                bad = copy.deepcopy(good)
                bad["apps"][0][key] = value
                path = Path(folder) / "addon.json"
                path.write_text(json.dumps(bad))
                with self.assertRaises(ValueError):
                    addon.load_config(path)

    def test_removed_lineageos_apps_are_checked(self):
        good = json.loads((ROOT / "addon/addon.json").read_text())
        self.assertEqual(addon.stock_paths(addon.load_config()), ["system_ext/priv-app/AudioFX", "system_ext/app/FM2",
                                                                         "product/priv-app/Contacts", "product/app/Jelly",
                                                                         "product/app/Twelve", "product/app/ExactCalculator"])
        for key, value in (("path", "system_ext"), ("path", "system_ext/priv-app"), ("path", "system_ext/priv-app/A/oat"),
                           ("path", "system/priv-app/Settings"), ("path", "product/app/.."), ("path", "product/app/GoreeCloudLauncher"),
                           ("package", "com.goreecloud.launcher"), ("package", "x; rm")):
            with self.subTest(key=key, value=value), tempfile.TemporaryDirectory() as folder:
                bad = copy.deepcopy(good)
                bad["stock_removed"][0][key] = value
                path = Path(folder) / "addon.json"
                path.write_text(json.dumps(bad))
                with self.assertRaises(ValueError):
                    addon.load_config(path)

    def test_no_apk_or_private_list_is_tracked(self):
        files = subprocess.run(["git", "ls-files"], cwd=ROOT, capture_output=True, text=True).stdout.splitlines()
        self.assertFalse([f for f in files if f.endswith((".apk", ".jks", ".keystore")) or f.startswith("local/")])


class Keep(unittest.TestCase):
    def read(self, text, own=()):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "keep.txt"
            path.write_text(text)
            return addon.read_keep(path, own)

    def test_entries(self):
        self.assertEqual(self.read("# note\n\nproduct/app/Example\nproduct/app/Example\n"), ["product/app/Example"])
        self.assertEqual(addon.read_keep(None), [])

    def test_refused(self):
        for bad in ("/product/app/X", "product/app/../x", "product/app", "vendor/app/x", "product/app/$(id)", "product/app/X/"):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                self.read(bad)
        with self.assertRaises(ValueError):
            self.read("product/app/Own", ["product/app/Own/Own.apk"])


class Drop(unittest.TestCase):
    def read(self, text, own=(), keep=()):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "drop.txt"
            path.write_text(text)
            return addon.read_drop(path, own, keep)

    def test_entries(self):
        good = ["product/app/Example", "product/priv-app/Example", "system_ext/priv-app/Example", "product/etc/sysconfig/x.xml"]
        self.assertEqual(self.read("# note\n" + "\n".join(good + good[:1])), good)
        self.assertEqual(addon.read_drop(None), [])

    def test_refused(self):
        for bad in ("product/app", "product/app/X/lib", "system/app/X", "vendor/app/X", "product/app/../etc",
                    "product/etc/build.prop", "product/etc/sysconfig", "/product/app/X", "product/app/X/", "product/overlay/X.apk"):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                self.read(bad)
        with self.assertRaises(ValueError):
            self.read("product/app/Own", own=["product/app/Own/Own.apk"])
        with self.assertRaises(ValueError):
            self.read("product/app/Example", keep=["product/app/Example"])


class ApkGate(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.path = Path(self.folder.name) / "app.apk"
        self.path.write_bytes(b"apk")
        self.app = {**addon.load_config()["apps"][0], "sha256": addon.sha256(b"apk")}

    def check(self, **changes):
        return addon.check_apk(self.app, self.path, None, lambda *_: identity(self.app, **changes))

    def test_reviewed_apk_is_accepted(self):
        self.assertEqual(self.check(), b"apk")

    def test_wrong_apks_are_refused(self):
        for changes in ({"package": "com.goreecloud.other"}, {"version_code": 1}, {"version_name": "9"},
                        {"signers": ["0" * 64]}, {"signers": []}, {"signers": [self.app["signer_sha256"], "0" * 64]},
                        {"debug_signer": True}, {"debuggable": True}, {"packed_libs": ["lib/arm64-v8a/x.so"]}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                self.check(**changes)

    def test_changed_or_missing_file_is_refused(self):
        self.path.write_bytes(b"other")
        with self.assertRaises(ValueError):
            self.check()
        self.path.unlink()
        with self.assertRaises(ValueError):
            self.check()


class Package(unittest.TestCase):
    def setUp(self):
        self.apks = {a["package"]: a["package"].encode() * 9 for a in addon.load_config()["apps"]}
        self.config = fake_config(self.apks)

    def test_install_package(self):
        data = addon.package_bytes(self.config, "install", self.apks, ["product/app/Example"])
        self.assertEqual(data, addon.package_bytes(self.config, "install", self.apks, ["product/app/Example"]))
        settings, listed = addon.check_package(data)
        self.assertEqual(settings["mode"], "install")
        self.assertEqual(listed[-1]["path"], addon.SCRIPT_PATH)
        self.assertEqual(len(listed), len(self.config["apps"]) + len(addon.extra_files(self.config)) + 1)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "p.zip"
            path.write_bytes(data)
            with zipfile.ZipFile(path) as z:
                script = z.read("payload/" + addon.SCRIPT_PATH).decode()
        self.assertIn("# ADDOND_VERSION=3", script)
        self.assertIn("\nproduct/app/Example\n", script)
        self.assertIn("\n" + addon.RECEIPT_PATH + "\n", script)
        self.assertNotIn("@", script)

    def test_removal_list_is_in_the_package(self):
        settings, _ = addon.check_package(addon.package_bytes(self.config, "install", self.apks, drop=["product/app/Example"]))
        stock = addon.stock_paths(self.config)
        self.assertEqual(settings["drop"], ["product/app/Example", *stock])
        self.assertEqual(addon.check_package(addon.package_bytes(self.config, "install", self.apks))[0]["drop"], stock)
        script = addon.update_script(["product/app/A/A.apk"], [], stock).decode()
        self.assertIn("\n" + "\n".join(stock) + "\n", script)
        none = addon.package_bytes({**self.config, "stock_removed": []}, "install", self.apks)
        self.assertEqual(addon.check_package(none)[0]["drop"], [])

    def test_each_content_has_its_own_date(self):
        def date(apks):
            return int(addon.check_package(addon.package_bytes(fake_config(apks), "install", apks))[0]["stamp"])
        one, two = date(self.apks), date({**self.apks, "com.goreecloud.identity": b"newer"})
        self.assertNotEqual(one, two)
        for value in (one, two, addon.stamp(b"")):
            self.assertTrue(2051222400 <= value < 2 ** 31)

    def test_remove_package_has_no_payload(self):
        settings, listed = addon.check_package(addon.package_bytes(self.config, "remove"))
        self.assertEqual((settings["mode"], listed), ("remove", []))

    def test_changed_package_is_refused(self):
        data = addon.package_bytes(self.config, "install", self.apks)
        body = self.apks["com.goreecloud.identity"]
        changed = data.replace(body, b"X" + body[1:])
        self.assertNotEqual(data, changed)
        with self.assertRaises((ValueError, zipfile.BadZipFile)):
            addon.check_package(changed)


class FakePhone:
    def __init__(self, config, **changes):
        self.answers = {
            "getprop ro.lineage.version": "24.0-20261106-NIGHTLY-dre", "getprop ro.build.version.sdk": "37",
            "getprop ro.boot.dynamic_partitions": "true", "getprop ro.boot.slot_suffix": "_a",
            "dumpsys battery": "  level: 90", "df -kP /product | tail -n 1": "/dev/x 1 1 700000 1% /product",
            **{f"pm path --user 0 {a['package']}": "package:/data/app/x/base.apk" for a in config["apps"]},
            **{f"dumpsys package permission {name}": "prot=signature|privileged"
               for a in config["apps"] for name in a.get("permissions", [])}, **changes}
        self.connected = ["device"]

    devices = lambda self: self.connected
    prop = lambda self, name: self.answers[f"getprop {name}"]
    shell = lambda self, command: self.answers.get(command, "")

    def pull(self, source, target):
        Path(target).write_bytes(source.encode())


class SystemParts(unittest.TestCase):
    """An app with system permissions, and the start animation."""
    P = "android.permission.STATUS_BAR"

    def setUp(self):
        self.config = addon.load_config()
        self.app = {**self.config["apps"][0], "privileged": True, "permissions": [self.P, "android.permission.MODIFY_PHONE_STATE"]}
        self.config["apps"] = [self.app]

    def load(self, change):
        config = json.loads((ROOT / "addon/addon.json").read_text())
        change(config)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "addon.json"
            path.write_text(json.dumps(config))
            return addon.load_config(path)

    def test_the_app_and_its_list(self):
        folder = self.app["name"]
        self.assertEqual(addon.app_path(self.app), f"product/priv-app/{folder}/{folder}.apk")
        files = addon.extra_files(self.config)
        text = files[f"product/etc/permissions/privapp-permissions-{folder}.xml"].decode()
        self.assertIn(f'<privapp-permissions package="{self.app["package"]}">', text)
        self.assertEqual(text.count("<permission name="), 2)
        data = addon.package_bytes({**self.config, "apps": [{**self.app, "sha256": addon.sha256(b"x")}]}, "install", {self.app["package"]: b"x"})
        self.assertIn(f"product/etc/permissions/privapp-permissions-{folder}.xml", [e["path"] for e in addon.check_package(data)[1]])

    def test_bad_permission_lists_are_refused(self):
        for changes in ({"privileged": True}, {"privileged": True, "permissions": []}, {"permissions": [self.P]}, {"privileged": "yes", "permissions": [self.P]},
                        {"privileged": True, "permissions": [self.P, self.P]}, {"privileged": True, "permissions": ['x" /><permission name="y']}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                self.load(lambda c: c["apps"][0].update(changes))

    def test_a_listed_permission_must_be_asked_for(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "a.apk"
            path.write_bytes(b"apk")
            app = {**self.app, "sha256": addon.sha256(b"apk")}
            self.assertEqual(addon.check_apk(app, path, None, lambda *_: identity(app)), b"apk")
            with self.assertRaises(ValueError):
                addon.check_apk(app, path, None, lambda *_: identity(app, permissions=[self.P]))

    def test_the_phone_would_not_start_without_a_complete_list(self):
        def problems(asked, **levels):
            device = FakePhone(self.config, **{f"dumpsys package permission android.permission.{k}": f"uid=1000 type=0 prot={v}" for k, v in levels.items()})
            return phone.check_privileged(device, self.config, {self.app["package"]: ["android.permission." + a for a in asked]})
        both = {"STATUS_BAR": "signature|privileged", "MODIFY_PHONE_STATE": "signature|privileged|role"}
        self.assertEqual(problems(both, **both), [])
        self.assertEqual(problems([*both, "VIBRATE"], **both, VIBRATE="normal"), [])
        self.assertEqual(len(problems([*both, "REBOOT"], **both, REBOOT="signature|privileged")), 1)
        self.assertEqual(len(problems(both, **{**both, "STATUS_BAR": "signature"})), 1)

    def test_only_the_start_animation_can_be_replaced(self):
        self.assertIn(addon.REPLACED, addon.extra_files(addon.load_config()))
        for key, value in (("path", "product/etc/build.prop"), ("path", "product/media/../x"), ("source", "../addon.json"), ("sha256", "0")):
            with self.subTest(key=key, value=value), self.assertRaises(ValueError):
                self.load(lambda c: c["replaced"][0].update({key: value}))
        with self.assertRaises(ValueError):
            self.load(lambda c: c["replaced"].append(c["replaced"][0]))
        with self.assertRaises(ValueError):
            addon.extra_files({"apps": [], "replaced": [{"path": addon.REPLACED, "source": "bootanimation.zip", "sha256": "0" * 64}]})

    def test_the_start_animation_is_complete(self):
        with zipfile.ZipFile(ROOT / "addon/files/bootanimation.zip") as z:
            self.assertIsNone(z.testzip())
            self.assertEqual({i.compress_type for i in z.infolist()}, {zipfile.ZIP_STORED})
            lines = z.read("desc.txt").decode().splitlines()
            self.assertEqual(lines[0], "720 720 30")
            self.assertEqual([line.split()[:2] for line in lines[1:]], [["c", "1"], ["c", "0"], ["c", "1"]])
            frames = [n for n in z.namelist() if n.endswith(".png")]
            self.assertEqual(frames, sorted(frames, key=lambda n: n[-8:]))
            self.assertEqual(len(frames), 150)


class PhoneCheck(unittest.TestCase):
    def setUp(self):
        self.config = addon.load_config()
        self.apps = {a["package"]: a for a in self.config["apps"]}

    def problems(self, keep=(), device=None, listed=(), drop=(), extra=(), **changes):
        asked = {name: [*a.get("permissions", []), *extra] for name, a in self.apps.items()}

        def inspect(path, tools):
            return identity(self.apps[path.name.rsplit(".", 2)[0]], **changes)
        return phone.examine(device or FakePhone(self.config), self.config, list(listed), keep, None, inspect, drop=drop, asked=asked)[0]

    def test_matching_phone(self):
        self.assertEqual(self.problems(), [])

    def test_an_incomplete_permission_list_is_refused(self):
        name = "android.permission.MADE_UP"
        device = FakePhone(self.config, **{f"dumpsys package permission {name}": "prot=signature|privileged"})
        found = self.problems(device=device, extra=[name])
        self.assertEqual(len(found), sum(bool(a.get("privileged")) for a in self.apps.values()))
        self.assertIn("would not start", found[0])

    def test_unsuitable_phones(self):
        for changes in ({"getprop ro.lineage.version": "23.2-20261106-NIGHTLY-dre"},
                        {"getprop ro.lineage.version": "24.0-20261106-NIGHTLY-other"},
                        {"getprop ro.build.version.sdk": "36"}, {"getprop ro.boot.slot_suffix": ""},
                        {"dumpsys battery": "  level: 12"}, {"df -kP /product | tail -n 1": "/dev/x 1 1 100 1% /product"}):
            with self.subTest(changes=changes):
                self.assertEqual(len(self.problems(device=FakePhone(self.config, **changes))), 1)

    def test_no_or_several_phones(self):
        for connected in ([], ["device", "device"], ["unauthorized"]):
            device = FakePhone(self.config)
            device.connected = connected
            self.assertEqual(len(self.problems(device=device)), 1)

    def test_other_signer_would_erase_data(self):
        self.assertEqual(len(self.problems(signers=["0" * 64])), len(self.apps))

    def test_only_own_additions_can_be_removed(self):
        answers = {"stat -c %Y /product/app/Added 2>/dev/null": "11424000", "stat -c %Y /product/app/Stock 2>/dev/null": "1230768000",
                   "stat -c %Y /product/app/Gapp 2>/dev/null": "11424000",
                   "for f in /system/addon.d/*.sh; do case $f in *goreecloud*) ;; *) cat $f ;; esac; done": "product/app/Gapp/Gapp.apk"}
        for name, count in (("Added", 0), ("Stock", 1), ("Gapp", 1), ("Gone", 0)):
            with self.subTest(name=name):
                self.assertEqual(len(self.problems(device=FakePhone(self.config, **answers), drop=[f"product/app/{name}"])), count)

    def test_a_reviewed_lineageos_app_must_be_the_one_meant(self):
        stock = self.config["stock_removed"][0]
        date = {f"stat -c %Y /{stock['path']} 2>/dev/null": "1230768000"}
        ask = f"pm list packages -f -u --user 0 {stock['package']}"
        right = f"package:/{stock['path']}/AudioFX.apk={stock['package']}"
        for owner, count in ((right, 0), ("", 1), (right.replace("AudioFX", "Other"), 1), (right + ".more", 1),
                             (f"{right}\npackage:/system/priv-app/More/More.apk={stock['package']}picker", 0), (f"{right}\n{right}", 1)):
            with self.subTest(owner=owner):
                device = FakePhone(self.config, **date, **{ask: owner})
                self.assertEqual(len(self.problems(device=device, drop=[stock["path"]])), count)

    def test_an_emulator_is_not_the_phone(self):
        class Adb(phone.Phone):
            def _run(self, *args, timeout=120):
                text = "List of devices attached\nemulator-5590 device product:sdk\nabc device usb:1-9 product:x\n\n"
                return subprocess.CompletedProcess(args, 0, text, "")
        self.assertEqual(Adb().devices(), ["device"])

    def test_missing_kept_entry(self):
        self.assertEqual(len(self.problems(keep=["product/app/Example"])), 1)


class Installer(unittest.TestCase):
    def test_installer_and_update_script(self):
        self.assertTrue(SHELLS, "dash or busybox is needed")
        for shell in SHELLS:
            with self.subTest(shell=shell[0]), tempfile.TemporaryDirectory() as folder:
                done = subprocess.run([*shell, str(ROOT / "tests/installer.sh"), str(ROOT / "addon/recovery"), folder],
                                      capture_output=True, text=True, timeout=120)
                self.assertEqual(done.returncode, 0, done.stdout + done.stderr)


if __name__ == "__main__":
    unittest.main()
