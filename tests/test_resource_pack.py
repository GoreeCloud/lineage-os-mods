import copy
import hashlib
import io
import json
from pathlib import Path
import struct
import tempfile
import unittest
import wave
import zipfile
from tools.resource_pack import ROOT, load, pack_bytes, publish, verify

class ResourcePackTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.manifest=load(ROOT/"compatibility.json")
        cls.pack=pack_bytes(cls.manifest,"none")

    def test_determinism(self):
        self.assertEqual(self.pack,pack_bytes(self.manifest,"none"))

    def test_contents_and_integrity(self):
        with zipfile.ZipFile(io.BytesIO(self.pack)) as z:
            self.assertIsNone(z.testzip())
            m=json.loads(z.read("manifest.json"))
            self.assertEqual(m["kind"],"development-resource-pack-not-flashable")
            self.assertEqual(m["gapps"],"none")
            self.assertEqual(m["device"],"dre")
            self.assertEqual(set(z.namelist()),{"manifest.json"}|{e["path"] for e in m["entries"]})
            for e in m["entries"]:
                b=z.read(e["path"])
                self.assertEqual(len(b),e["size"])
                self.assertEqual(hashlib.sha256(b).hexdigest(),e["sha256"])
            for name in ("midnight","daylight"):
                data=z.read("assets/wallpaper-"+name+".png")
                self.assertEqual(data[:8],b"\x89PNG\r\n\x1a\n")
                self.assertEqual(struct.unpack(">II",data[16:24]),(1080,2400))
            with wave.open(io.BytesIO(z.read("assets/notification.wav")),"rb") as w:
                self.assertEqual((w.getnchannels(),w.getsampwidth(),w.getframerate()),(1,2,24000))
                self.assertEqual(w.getnframes(),10320)
            with zipfile.ZipFile(io.BytesIO(z.read("assets/bootanimation.zip"))) as b:
                self.assertIsNone(b.testzip())
                self.assertEqual(len(b.namelist()),13)
            self.assertFalse(any(n.endswith(".apk") or n.startswith("META-INF") for n in z.namelist()))

    def test_gapps_separate_selection(self):
        other=pack_bytes(self.manifest,"separate")
        self.assertNotEqual(self.pack,other)
        with zipfile.ZipFile(io.BytesIO(other)) as z:
            self.assertEqual(json.loads(z.read("manifest.json"))["gapps"],"separate")
            self.assertFalse(any("MindTheGapps" in n for n in z.namelist()))

    def test_drift_blocks(self):
        bad=copy.deepcopy(self.manifest)
        bad["files"][-1]["sha256"]="0"*64
        with self.assertRaises(ValueError):
            pack_bytes(bad,"none")

    def test_wrong_device_blocks(self):
        bad=copy.deepcopy(self.manifest)
        bad["device"]="other"
        with self.assertRaises(ValueError):
            pack_bytes(bad,"none")

    def test_no_overwrite_and_tampering(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/"resources.zip"
            publish(p,self.pack)
            verify(p,self.pack)
            with self.assertRaises(FileExistsError):
                publish(p,b"wrong")
            verify(p,self.pack)
            p.write_bytes(self.pack+b"extra")
            with self.assertRaises(ValueError):
                verify(p,self.pack)

    def test_link_and_bad_name(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/"pack.zip"
            publish(p,self.pack)
            link=Path(d)/"alias.zip"
            link.symlink_to(p)
            with self.assertRaises(ValueError):
                verify(link,self.pack)
            with self.assertRaises(ValueError):
                publish(Path(d)/"bootanimation.zip",self.pack)
