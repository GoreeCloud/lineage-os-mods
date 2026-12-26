"""Throwaway: build overlay files and a small tile app for the shade test."""
import os, pathlib, subprocess, sys
H = os.environ["ANDROID_HOME"]
bt = str(max(pathlib.Path(H, "build-tools").iterdir(), key=lambda p: [int(x) if x.isdigit() else 0 for x in p.name.split(".")]))
jar = str(max((p for p in pathlib.Path(H, "platforms").glob("android-*/android.jar")), key=lambda p: p.stat().st_mtime))
out = pathlib.Path("out/build"); out.mkdir(parents=True, exist_ok=True)
run = lambda *a: subprocess.run([str(x) for x in a], check=True)
key = out / "t.p12"
run("keytool", "-genkeypair", "-keystore", key, "-storepass", "testtest", "-alias", "t", "-keyalg", "RSA", "-validity", "30", "-dname", "CN=test")
def finish(raw, name):
    run(bt + "/zipalign", "-f", "4", raw, out / f"{name}.al"); run(bt + "/apksigner", "sign", "--ks", key, "--ks-pass", "pass:testtest", "--out", out / f"{name}.apk", out / f"{name}.al")
def overlay(name, dimens, ints, light, dark, target="com.android.systemui"):
    d = out / name; (d / "res/values").mkdir(parents=True); (d / "res/values-night").mkdir()
    (d / "AndroidManifest.xml").write_text(f'<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.goreecloud.shadetest.{name}"><uses-sdk android:minSdkVersion="36" android:targetSdkVersion="36"/><application android:hasCode="false"/><overlay android:targetPackage="{target}" android:isStatic="false" android:priority="1"/></manifest>')
    v = "".join(f'<dimen name="{k}">{x}dp</dimen>' for k, x in dimens.items()) + "".join(f'<integer name="{k}">{x}</integer>' for k, x in ints.items())
    c = lambda m: "".join(f'<color name="{k}">{x}</color>' for k, x in m.items())
    (d / "res/values/v.xml").write_text(f"<resources>{v}{c(light)}</resources>"); (d / "res/values-night/v.xml").write_text(f"<resources>{c(dark)}</resources>")
    run(bt + "/aapt2", "compile", "--dir", d / "res", "-o", d / "r.zip"); run(bt + "/aapt2", "link", "-I", jar, "--manifest", d / "AndroidManifest.xml", "-o", d / "raw.apk", d / "r.zip"); finish(d / "raw.apk", name)
S = lambda corner, small, scrim, gap, side, tile, mh, mv: {"notification_corner_radius": corner, "notification_corner_radius_small": small, "notification_scrim_corner_radius": scrim, "notification_divider_height": gap, "notification_side_paddings_single": side, "qs_corner_radius": tile, "qs_tile_margin_horizontal": mh, "qs_tile_margin_vertical": mv}
C = lambda head, panel, scrim: {"shade_header_text_color": head, "shade_panel_fallback": panel, "notification_scrim_fallback": scrim}
overlay("extreme", S(6, 6, 2, 14, 30, 4, 2, 20), {}, C("#ff000000", "#ffb0e0b0", "#fff0d0a0"), C("#ffffffff", "#ff204020", "#ff402000"))
own = S(26, 8, 36, 4, 16, 26, 10, 10); rows = {"quick_settings_paginated_grid_num_rows": 5}
overlay("dusk", own, rows, C("#ff1d1742", "#ffded7fd", "#ffcec4f9"), C("#fff1edff", "#ff17133f", "#ff332a73"))
overlay("navy", own, rows, {}, {})
overlay("paper", own, rows, C("#ff202020", "#ffe2e2e2", "#ffcfcfcf"), C("#fff4f4f4", "#ff121212", "#ff363636"))
overlay("fw", {}, {}, {"system_surface_effect_1_light": "#fffffbff", "system_surface_effect_1_dark": "#ff2b2468"}, {}, "android")
overlay("fwp", {}, {}, {"system_surface_effect_1_light": "#ffffffff", "system_surface_effect_1_dark": "#ff303030"}, {}, "android")
a = out / "app"; (a / "src").mkdir(parents=True)
T = [("Quiet", "Quiet hours", "Until 7:00", "notify", 2), ("Remote", "Remote access", "Off", "commander", 1), ("Freeze", "Freeze Work", "Off", "spaces", 1), ("Ask", "Ask AI", "", "ai", 1), ("Sync", "Sync", "Offline", "spaces", 0)]
(a / "src/T.java").write_text("package com.goreecloud.shadetest;import android.service.quicksettings.*;" + "".join(f'class {n}0{{}}' for n, *_ in T) + "abstract class T extends TileService{abstract void set(Tile t);public void onStartListening(){Tile t=getQsTile();set(t);t.updateTile();}}")
for n, l, s, i, st in T:
    (a / f"src/{n}.java").write_text(f'package com.goreecloud.shadetest;import android.service.quicksettings.*;public class {n} extends T{{void set(Tile t){{t.setState({st});t.setLabel("{l}");t.setSubtitle("{s}");}}}}')
(a / "AndroidManifest.xml").write_text('<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.goreecloud.shadetest"><uses-sdk android:minSdkVersion="34" android:targetSdkVersion="36"/><application android:label="Tile test">' + "".join(f'<service android:name=".{n}" android:label="{l}" android:icon="@drawable/c_{i}" android:exported="true" android:permission="android.permission.BIND_QUICK_SETTINGS_TILE"><intent-filter><action android:name="android.service.quicksettings.action.QS_TILE"/></intent-filter></service>' for n, l, s, i, st in T) + "</application></manifest>")
run(bt + "/aapt2", "compile", "--dir", "ci/tiles/res", "-o", a / "r.zip"); run(bt + "/aapt2", "link", "-I", jar, "--manifest", a / "AndroidManifest.xml", "-o", a / "raw.apk", a / "r.zip")
(a / "cls").mkdir(); run("javac", "-source", "17", "-target", "17", "-cp", jar, "-d", a / "cls", *(a / "src").glob("*.java")); run(bt + "/d8", "--lib", jar, "--min-api", "34", "--output", a, *(a / "cls").rglob("*.class")); run("zip", "-qj", a / "raw.apk", a / "classes.dex"); finish(a / "raw.apk", "tiles")
print("built with", bt, jar)
