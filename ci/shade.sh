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

sh mkdir -p /product/priv-app/ShadeProof /product/etc/permissions
timeout 60 "$A" push out/build/own.apk /product/priv-app/ShadeProof/ShadeProof.apk; timeout 60 "$A" push out/build/own.xml /product/etc/permissions/shadeproof.xml
sh 'chmod 755 /product/priv-app/ShadeProof; chmod 644 /product/priv-app/ShadeProof/ShadeProof.apk /product/etc/permissions/shadeproof.xml'
timeout 30 "$A" reboot; sleep 25; timeout 240 "$A" wait-for-device
for _ in $(seq 1 60); do [ "$(sh getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done; timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device; sleep 40; sh id | cut -c1-20
sh 'wm size 1080x2400; wm density 450; svc power stayon true; input keyevent WAKEUP; wm dismiss-keyguard; settings put system screen_brightness 120'
K=com.goreecloud.shadeproof
state() { sh dumpsys statusbar | grep -iE 'mDisabled1|pkg=com.goree|disabled' | head -6; }
cap() { timeout 60 "$A" exec-out screencap -p > "out/$1.png"; }
sh 'cmd notification post -S bigtext -t "Server check" a "Everything is running."; cmd notification post -t "Backup finished" b "All folders are saved."; cmd notification post -t "Photos added" c "Twelve new photos."' >/dev/null
sh "dumpsys package $K | grep -E 'codePath|flags=|STATUS_BAR: granted'"
sh input swipe 540 5 540 1500 400; sleep 3; cap 50-before-swipe; sh cmd statusbar collapse; sleep 2
sh "pm grant $K android.permission.BLUETOOTH_CONNECT; appops set $K WRITE_SETTINGS allow; cmd notification allow_listener $K/$K.L; settings put secure enabled_accessibility_services $K/$K.A; settings put secure accessibility_enabled 1"
sleep 5; state
sh input swipe 540 5 540 1500 400; sleep 3; cap 51-after-swipe
sh cmd statusbar expand-notifications; sleep 3; cap 52-android-asked
sleep 45; timeout 60 "$A" logcat -d -s GCPROOF:I AndroidRuntime:E | cut -c1-260
sh input keyevent SLEEP; sleep 2; sh input keyevent WAKEUP; sleep 3; cap 53-after-lock
rm -rf out/build
timeout 20 "$A" emu kill; ls out | wc -l; echo end
