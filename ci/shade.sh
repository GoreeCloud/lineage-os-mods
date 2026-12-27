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
sh mkdir -p /product/priv-app/ShadeProof /product/etc/permissions
timeout 60 "$A" push out/build/own.apk /product/priv-app/ShadeProof/ShadeProof.apk; timeout 60 "$A" push out/build/own.xml /product/etc/permissions/shadeproof.xml
sh 'chmod 755 /product/priv-app/ShadeProof; chmod 644 /product/priv-app/ShadeProof/ShadeProof.apk /product/etc/permissions/shadeproof.xml'
timeout 30 "$A" reboot; sleep 25; timeout 240 "$A" wait-for-device || exit 1
for _ in $(seq 1 60); do [ "$(timeout 20 "$A" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done
timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device || exit 1; sleep 20
sh 'wm size 1080x2400; wm density 450; svc power stayon true; input keyevent WAKEUP; wm dismiss-keyguard'
K=com.goreecloud.shadeproof
sh pm path $K | grep -q /product/priv-app/ || { echo "the app is not part of the system"; exit 1; }
state() { sh dumpsys statusbar | grep -iE 'mDisabled1|pkg=com.goree' | head -4; }
cap() { timeout 60 "$A" exec-out screencap -p > "out/$1.png"; }
anr() { echo "hangs so far: $(timeout 60 "$A" logcat -d -b events 2>/dev/null | grep -c 'am_anr')"; timeout 60 "$A" logcat -d -b events 2>/dev/null | grep 'am_anr' | cut -c1-170 | tail -4; }
sh 'settings put global hide_error_dialogs 1; settings put global window_animation_scale 0; settings put global transition_animation_scale 0'
post() { sh "cmd notification post -S bigtext -t 'Server check' a 'Everything is running.'"; sh "cmd notification post -t 'Backup finished' b 'All folders are saved.'"; sh "cmd notification post -t 'Photos added' c 'Twelve new photos.'"; }
sleep 60
sh "pm grant $K android.permission.BLUETOOTH_CONNECT; appops set $K WRITE_SETTINGS allow; cmd notification allow_listener $K/$K.L; settings put secure enabled_accessibility_services $K/$K.A; settings put secure accessibility_enabled 1"
sleep 12
echo "== own status bar"; state; cap 70-bar-home; sh am start -W -a android.settings.DISPLAY_SETTINGS >/dev/null; sleep 4; cap 71-bar-app; sh cmd uimode night yes; sleep 3; cap 72-bar-dark; sh cmd uimode night no; sh input keyevent HOME; sleep 2
echo "== own settings"; sh cmd package resolve-activity --brief -a android.settings.SETTINGS | tail -1; sh am start -W -n $K/.S | grep -E 'Status'; sleep 12; cap 73-settings; sh input keyevent HOME
echo "== own lock page"; sh locksettings set-pin 1234; sleep 2; sh input keyevent SLEEP; sleep 7; sh input keyevent WAKEUP; sleep 4; cap 74-lock
sh input keyevent HOME; sleep 2; cap 75-home-pressed; echo "home pressed, still locked: $(sh dumpsys window | grep -m1 -oE 'mDreamingLockscreen=[a-z]+') $(sh dumpsys trust | grep -m1 -oE 'deviceLocked=[0-9]')"
sh input keyevent SLEEP; sleep 5; sh input keyevent WAKEUP; sleep 3; sh input swipe 540 1700 540 500 250; sleep 3; cap 76-pin
sh input text 9999; sh input keyevent ENTER; sleep 3; echo "wrong PIN: $(sh dumpsys trust | grep -m1 -oE 'deviceLocked=[0-9]')"; cap 77-wrong-pin
sleep 2; sh input text 1234; sh input keyevent ENTER; sleep 4; echo "right PIN: $(sh dumpsys trust | grep -m1 -oE 'deviceLocked=[0-9]')"; cap 78-open
timeout 60 "$A" logcat -d -s GCPROOF:I AndroidRuntime:E | sed -E 's/^[0-9-]+ [0-9:.]+ +[0-9]+ +[0-9]+ //' | cut -c1-230; anr
if [ -d ci/boot ]; then echo "== boot animation"; (cd ci/boot && zip -q0r ../../out/bootanimation.zip desc.txt part*); sh mkdir -p /product/media; timeout 60 "$A" push out/bootanimation.zip /product/media/bootanimation.zip; sh "chmod 644 /product/media/bootanimation.zip; rm -f /data/bootanim; setprop service.bootanim.exit 0; setprop ctl.start bootanim"; for i in 1 2 3 4 5 6; do sleep 1; cap "79-boot$i"; done; sh 'setprop service.bootanim.exit 1'; sleep 3; sh 'getprop init.svc.bootanim'; timeout 60 "$A" logcat -d -s BootAnimation | tail -5 | cut -c1-160; fi
rm -rf out/build
timeout 20 "$A" emu kill; ls out | wc -l; echo end
