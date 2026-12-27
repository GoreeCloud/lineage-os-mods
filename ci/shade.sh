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
sleep 90; post >/dev/null; uptime
echo "== without our app"; anr
for _ in 1 2 3; do sh input swipe 540 5 540 1500 400; sleep 3; sh input swipe 540 1800 540 200 300; sleep 3; done; anr
sh input swipe 540 5 540 1500 400; sleep 3; cap 60-android; sh cmd statusbar collapse; sleep 2
echo "== with our app"
sh "pm grant $K android.permission.BLUETOOTH_CONNECT; appops set $K WRITE_SETTINGS allow; cmd notification allow_listener $K/$K.L; settings put secure enabled_accessibility_services $K/$K.A; settings put secure accessibility_enabled 1"
sleep 12; state; cap 59-strip
sh dumpsys input | grep -iE -A14 'name=.*shadeproof' | grep -iE 'name=|flags|frame=|touchableRegion' | cut -c1-260 | head -8
sh dumpsys window windows | grep -E 'Window #' | head -14 | cut -c1-150
sh input tap 540 50; sleep 1; sh input swipe 540 60 540 1500 600; sleep 3; cap 58-swipe-from-60; timeout 60 "$A" logcat -d -s GCPROOF:I | cut -c1-200 | tail -12; echo "-- go on"
for _ in 1 2 3; do sh input swipe 540 5 540 1500 400; sleep 3; sh input swipe 540 1800 540 200 300; sleep 3; done
sh input swipe 540 5 540 1500 400; sleep 3; cap 61-ours; sh input swipe 540 1800 540 200 300; sleep 2; cap 62-closed
sh cmd statusbar expand-notifications; sleep 3; cap 63-android-asked; anr
echo "== after a crash of our app"
sh "am crash $K"; sleep 4; state; sh "settings put secure enabled_accessibility_services ''"; sh am force-stop $K; sleep 4; state
sh input swipe 540 5 540 1500 400; sleep 3; cap 64-after-crash; sh cmd statusbar collapse
echo "== back again, then the switches"
sh "settings put secure enabled_accessibility_services $K/$K.A; settings put secure accessibility_enabled 1"; sleep 100
sh input keyevent SLEEP; sleep 2; sh input keyevent WAKEUP; sleep 3; sh input swipe 540 5 540 1500 400; sleep 3; cap 65-lock-screen
timeout 60 "$A" logcat -d -s GCPROOF:I | cut -c1-220; anr
rm -rf out/build
timeout 20 "$A" emu kill; ls out | wc -l; echo end
