import hashlib
import json
import pathlib
import struct
import tempfile
import unittest
import zipfile
from tools.bootanimation import build, WIDTH, HEIGHT, FRAMES
from tools.check_compatibility import compatible

ROOT = pathlib.Path(__file__).resolve().parents[1]

class ModificationTests(unittest.TestCase):
    def test_metadata_match(self):
        lock=json.loads((ROOT/"compatibility.json").read_text())
        self.assertTrue(compatible(lock,lock))

    def test_gapps_drift(self):
        lock=json.loads((ROOT/"compatibility.json").read_text())
        other=json.loads(json.dumps(lock))
        other["files"][-1]["sha256"]="0"*64
        self.assertFalse(compatible(lock,other))

    def test_rom_drift(self):
        lock=json.loads((ROOT/"compatibility.json").read_text())
        other=json.loads(json.dumps(lock))
        other["build_date"]="2099-01-01"
        self.assertFalse(compatible(lock,other))

    def test_duplicate_rejected(self):
        lock=json.loads((ROOT/"compatibility.json").read_text())
        lock["files"].append(lock["files"][0])
        with self.assertRaises(ValueError):
            compatible(lock,lock)

    def test_boot_asset(self):
        with tempfile.TemporaryDirectory() as d:
            a=pathlib.Path(d)/"a.zip"
            b=pathlib.Path(d)/"b.zip"
            build(a)
            build(b)
            self.assertEqual(hashlib.sha256(a.read_bytes()).digest(),hashlib.sha256(b.read_bytes()).digest())
            with zipfile.ZipFile(a) as z:
                self.assertIsNone(z.testzip())
                self.assertEqual(len(z.namelist()),FRAMES+1)
                self.assertTrue(z.read("desc.txt").startswith(f"{WIDTH} {HEIGHT} ".encode()))
                self.assertEqual(struct.unpack(">II",z.read("part0/0000.png")[16:24]),(WIDTH,HEIGHT))
                self.assertTrue(all(i.compress_type==zipfile.ZIP_STORED for i in z.infolist()))
            with self.assertRaises(FileExistsError):
                build(a)
