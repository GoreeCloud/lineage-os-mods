#!/bin/bash
# Throwaway test: which parts of Android 17's notification shade can an overlay change?
set -u
mkdir -p out; exec > >(tee out/log.txt) 2>&1
python3 ci/build.py || exit 1
sudo setfacl -m "u:$(id -u):rw" /dev/kvm
export ANDROID_AVD_HOME="$PWD/avd"; mkdir -p "$ANDROID_AVD_HOME"
S="$ANDROID_HOME/cmdline-tools/latest/bin"; I="system-images;android-37.0;default;x86_64"
yes | "$S/sdkmanager" --licenses >/dev/null 2>&1
"$S/sdkmanager" "$I" emulator platform-tools >/dev/null || exit 1
echo no | "$S/avdmanager" create avd -n t -k "$I" -d pixel_6 || exit 1
A="$ANDROID_HOME/platform-tools/adb"
"$ANDROID_HOME/emulator/emulator" -avd t -no-window -no-audio -no-boot-anim -no-snapshot -writable-system -gpu swiftshader_indirect -memory 4096 > out/emulator.txt 2>&1 &
timeout 180 "$A" wait-for-device || { echo "no emulator"; cat out/emulator.txt; exit 1; }
for _ in $(seq 1 150); do [ "$("$A" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done
timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device || exit 1; sleep 40
timeout 60 "$A" remount; timeout 30 "$A" reboot; sleep 25; timeout 240 "$A" wait-for-device || exit 1
for _ in $(seq 1 60); do [ "$(timeout 20 "$A" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done
timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device || exit 1; timeout 60 "$A" remount; sleep 10
sh() { timeout 60 "$A" shell "$@" </dev/null; }
sh getprop ro.build.fingerprint; sh id
sh 'wm size 1080x2400; wm density 450; svc power stayon true; input keyevent WAKEUP; wm dismiss-keyguard; settings put system screen_brightness 120'
sh 'cmd notification post -S bigtext -t "Server check" a "Everything is running. The last check was one minute ago."; cmd notification post -t "Backup finished" b "All folders are saved."; cmd notification post -t "Photos added" c "Twelve new photos are in Gallery."' >/dev/null
P=com.android.systemui N=0
restart() { sh pkill -f com.android.systemui; sleep 14; sh 'input keyevent WAKEUP; wm dismiss-keyguard; input keyevent HOME'; sleep 2; }
shot() {
  sh cmd statusbar expand-notifications; sleep 3; timeout 60 "$A" exec-out screencap -p > "out/$1-shade.png"
  sh cmd statusbar expand-settings; sleep 3; timeout 60 "$A" exec-out screencap -p > "out/$1-tiles.png"; sh cmd statusbar collapse; sleep 2
}
set_() { # type/name type-id value
  N=$((N+1)); sh "cmd overlay fabricate --target $P --name t$N $P:$1 $2 $3 && cmd overlay enable --user 0 com.android.shell:t$N"; echo "$1 $2 $3 -> $(sh cmd overlay lookup --user 0 $P $P:$1 | tr -d '\r')"
}
dp() { printf '0x%x' $(( ($1 << 8) | 1 )); }
reset() { for i in $(seq 1 $N); do sh "cmd overlay disable --user 0 com.android.shell:t$i" >/dev/null 2>&1; done; }
theme() { sh "settings put secure theme_customization_overlay_packages '$1'"; sleep 8; }
night() { sh cmd uimode night "$1"; sleep 5; }

for n in extreme dusk navy paper fw fwp; do timeout 60 "$A" push out/build/$n.apk /product/overlay/ShadeTest_$n.apk; done
timeout 60 "$A" install -r out/build/tiles.apk
timeout 30 "$A" reboot; sleep 25; timeout 240 "$A" wait-for-device
for _ in $(seq 1 60); do [ "$(sh getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done; timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device; sleep 40; sh id | cut -c1-20
sh 'wm size 1080x2400; wm density 450; svc power stayon true; input keyevent WAKEUP; wm dismiss-keyguard; settings put system screen_brightness 120'
sh 'cmd overlay list --user 0 | grep shadetest'
sh 'settings put global disable_window_blurs 1'
X='custom(com.goreecloud.shadetest'
sh "settings put secure sysui_qs_tiles 'wifi,bt,$X/.Quiet),$X/.Remote),$X/.Sync),$X/.Freeze),$X/.Ask),flashlight,rotation,alarm,airplane,screenrecord'"
note() { sh "cmd notification post -S bigtext -t 'Server check' a 'Everything is running. The last check was one minute ago.'; cmd notification post -t 'Backup finished' b 'All folders are saved.'; cmd notification post -t 'Photos added' c 'Twelve new photos are in Gallery.'" >/dev/null; }
use() { for n in extreme dusk navy paper fw fwp; do sh cmd overlay disable --user 0 com.goreecloud.shadetest.$n; done; [ -z "$1" ] || sh cmd overlay enable --user 0 "com.goreecloud.shadetest.$1"; restart; note; sleep 3; }
D='{"android.theme.customization.color_source":"preset","android.theme.customization.theme_style":"VIBRANT","android.theme.customization.system_palette":"4B3FA8","android.theme.customization.accent_color":"4B3FA8"}'
M='{"android.theme.customization.color_source":"preset","android.theme.customization.theme_style":"MONOCHROMATIC","android.theme.customization.system_palette":"303030","android.theme.customization.accent_color":"303030"}'
sh cmd statusbar help | grep -iE 'tile' | head
fw() { sh cmd overlay enable --user 0 "com.goreecloud.shadetest.$1"; sh cmd overlay set-priority "com.goreecloud.shadetest.$1" highest --user 0; restart; note; sleep 3; }
for t in cell cast dnd wallet battery controls screenrecord; do sh cmd statusbar remove-tile $t; done
for t in Quiet Remote Sync Freeze Ask; do sh cmd statusbar add-tile "com.goreecloud.shadetest/com.goreecloud.shadetest.$t"; sleep 1; done
sleep 4; sh 'settings get secure sysui_qs_tiles'
theme "$D"; use dusk; fw fw; shot 41-dusk; night yes; shot 42-dusk-dark; night no
theme "$M"; use paper; fw fwp; shot 43-paper; night yes; shot 44-paper-dark; night no
rm -rf out/build
timeout 20 "$A" emu kill; ls out | wc -l; echo end
