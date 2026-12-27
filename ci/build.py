"""Throwaway: build the proof app."""
import os, pathlib, re, subprocess
H = os.environ["ANDROID_HOME"]
bt = str(max(pathlib.Path(H, "build-tools").iterdir(), key=lambda p: [int(x) if x.isdigit() else 0 for x in p.name.split(".")]))
jar = str(max((p for p in pathlib.Path(H, "platforms").glob("android-3[67]*/android.jar")), key=lambda p: p.stat().st_mtime))
out = pathlib.Path("out/build"); (out / "cls").mkdir(parents=True)
run = lambda *a: subprocess.run([str(x) for x in a], check=True)
run("keytool", "-genkeypair", "-keystore", out / "t.p12", "-storepass", "testtest", "-alias", "t", "-keyalg", "RSA", "-validity", "30", "-dname", "CN=test")
run(bt + "/aapt2", "compile", "--dir", "ci/own/res", "-o", out / "r.zip"); run(bt + "/aapt2", "link", "-I", jar, "--manifest", "ci/own/AndroidManifest.xml", "-o", out / "raw.apk", out / "r.zip")
run("javac", "-nowarn", "-source", "17", "-target", "17", "-cp", jar, "-d", out / "cls", *pathlib.Path("ci/own/src").glob("*.java")); run(bt + "/d8", "--lib", jar, "--min-api", "34", "--output", out, *(out / "cls").rglob("*.class")); run("zip", "-qj", out / "raw.apk", out / "classes.dex")
run(bt + "/zipalign", "-f", "4", out / "raw.apk", out / "al.apk"); run(bt + "/apksigner", "sign", "--ks", out / "t.p12", "--ks-pass", "pass:testtest", "--out", out / "own.apk", out / "al.apk")
perms = re.findall(r'android\.permission\.[A-Z_]+(?="/>)', open("ci/own/AndroidManifest.xml").read())
(out / "own.xml").write_text('<permissions><privapp-permissions package="com.goreecloud.switchproof">' + "".join(f'<permission name="{p}"/>' for p in perms) + "</privapp-permissions></permissions>")
run(bt + "/aapt2", "compile", "--dir", "ci/overlay/res", "-o", out / "o.zip"); run(bt + "/aapt2", "link", "-I", jar, "--manifest", "ci/overlay/AndroidManifest.xml", "-o", out / "o1.apk", out / "o.zip"); run(bt + "/zipalign", "-f", "4", out / "o1.apk", out / "o2.apk"); run(bt + "/apksigner", "sign", "--ks", out / "t.p12", "--ks-pass", "pass:testtest", "--out", out / "overlay.apk", out / "o2.apk")
run(bt + "/aapt2", "compile", "--dir", "ci/overlay2/res", "-o", out / "p.zip"); run(bt + "/aapt2", "link", "-I", jar, "--manifest", "ci/overlay2/AndroidManifest.xml", "-o", out / "p1.apk", out / "p.zip"); run(bt + "/zipalign", "-f", "4", out / "p1.apk", out / "p2.apk"); run(bt + "/apksigner", "sign", "--ks", out / "t.p12", "--ks-pass", "pass:testtest", "--out", out / "overlay2.apk", out / "p2.apk")
print("built")
