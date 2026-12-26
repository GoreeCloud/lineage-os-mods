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
            "signers": [app["signer_sha256"]], "debug_signer": False, "debuggable": False, "packed_libs": []}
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
        self.assertEqual(len(listed), len(self.config["apps"]) + 1)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "p.zip"
            path.write_bytes(data)
            with zipfile.ZipFile(path) as z:
                script = z.read("payload/" + addon.SCRIPT_PATH).decode()
        self.assertIn("# ADDOND_VERSION=3", script)
        self.assertIn("\nproduct/app/Example\n", script)
        self.assertIn("\n" + addon.RECEIPT_PATH + "\n", script)
        self.assertNotIn("@", script)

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
            **{f"pm path --user 0 {a['package']}": "package:/data/app/x/base.apk" for a in config["apps"]}, **changes}
        self.connected = ["device"]

    devices = lambda self: self.connected
    prop = lambda self, name: self.answers[f"getprop {name}"]
    shell = lambda self, command: self.answers.get(command, "")

    def pull(self, source, target):
        Path(target).write_bytes(source.encode())


class PhoneCheck(unittest.TestCase):
    def setUp(self):
        self.config = addon.load_config()
        self.apps = {a["package"]: a for a in self.config["apps"]}

    def problems(self, keep=(), device=None, listed=(), **changes):
        def inspect(path, tools):
            return identity(self.apps[path.name.rsplit(".", 2)[0]], **changes)
        return phone.examine(device or FakePhone(self.config), self.config, list(listed), keep, None, inspect)[0]

    def test_matching_phone(self):
        self.assertEqual(self.problems(), [])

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
