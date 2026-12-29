"""Read-only manifest preview and conflict regressions."""
import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from tools import addon


class Preview(unittest.TestCase):
    def test_current_manifest(self):
        config = addon.load_config()
        report = addon.modification_preview(config)
        self.assertFalse(report["device_verified"])
        self.assertFalse(report["install_authorized"])
        self.assertEqual(len(report["apps"]), len(config["apps"]))
        self.assertEqual(report["stock_removals"], sorted(addon.stock_paths(config)))
        files = {f["path"]: f for f in report["files"]}
        for app in config["apps"]:
            self.assertEqual(files[addon.app_path(app)]["sha256"], app["sha256"])
            if app.get("privileged"):
                self.assertEqual(files[addon.permission_path(app)]["sha256"],
                                 addon.sha256(addon.permission_list(app)))
        self.assertIn(addon.RECEIPT_PATH, files)
        self.assertIn(addon.SCRIPT_PATH, files)

    def test_order_independent(self):
        config = addon.load_config()
        other = copy.deepcopy(config)
        other["apps"].reverse()
        other["stock_removed"].reverse()
        self.assertEqual(addon.modification_preview(config), addon.modification_preview(other))

    def test_stock_conflicts(self):
        config = addon.load_config()
        stock = addon.stock_paths(config)[0]
        for keep in ([stock], [stock + "/base.apk"], [stock.rsplit("/", 1)[0]]):
            with self.subTest(keep=keep), self.assertRaises(ValueError):
                addon.modification_preview(config, keep=keep)
            with self.assertRaises(ValueError):
                addon.package_bytes(config, "install", {}, keep=keep)
        self.assertEqual(addon.modification_preview(config, keep=["product/app/Other"])["ota_keep"],
                         ["product/app/Other"])

    def test_duplicate_stock_path(self):
        config = addon.load_config()
        config["stock_removed"][1]["path"] = config["stock_removed"][0]["path"]
        with tempfile.TemporaryDirectory() as folder:
            file = Path(folder) / "config.json"
            file.write_text(json.dumps(config))
            with self.assertRaisesRegex(ValueError, "listed twice"):
                addon.load_config(file)

    def test_overlap_both_directions(self):
        self.assertTrue(addon.overlaps("product/app/A", "product/app/A/base.apk"))
        self.assertTrue(addon.overlaps("product/app/A/base.apk", "product/app/A"))
        self.assertFalse(addon.overlaps("product/app/A", "product/app/AB"))

    def test_dot_alias_refused(self):
        with tempfile.TemporaryDirectory() as folder:
            file = Path(folder) / "keep"
            file.write_text("product/app/./Jelly\n")
            with self.assertRaises(ValueError):
                addon.read_keep(file)
            file.write_text("product/app/.\n")
            with self.assertRaises(ValueError):
                addon.read_drop(file)
            config = addon.load_config()
            config["stock_removed"][0]["path"] = "product/app/."
            file.write_text(json.dumps(config))
            with self.assertRaises(ValueError):
                addon.load_config(file)

    def test_cli_deterministic_and_refuses_conflict(self):
        cmd = [sys.executable, "-B", "-m", "tools.addon", "preview"]
        first = subprocess.check_output(cmd)
        self.assertEqual(first, subprocess.check_output(cmd))
        self.assertEqual(json.loads(first)["schema"], 1)
        with tempfile.TemporaryDirectory() as folder:
            file = Path(folder) / "keep"
            file.write_text(addon.stock_paths(addon.load_config())[0] + "\n")
            result = subprocess.run(cmd + ["--keep", str(file)], capture_output=True)
            self.assertEqual(result.returncode, 1)
            self.assertFalse(result.stdout)
            self.assertIn(b"BLOCKED", result.stderr)
