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
"$ANDROID_HOME/emulator/emulator" -avd t -no-window -no-audio -no-snapshot -writable-system -gpu swiftshader_indirect -memory 4096 > out/emulator.txt 2>&1 &
timeout 180 "$A" wait-for-device || { echo "no emulator"; cat out/emulator.txt; exit 1; }
for _ in $(seq 1 150); do [ "$("$A" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done
timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device || exit 1; sleep 40
timeout 60 "$A" remount; timeout 30 "$A" reboot; sleep 25; timeout 240 "$A" wait-for-device || exit 1
for _ in $(seq 1 60); do [ "$(timeout 20 "$A" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done
timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device || exit 1; timeout 60 "$A" remount; sleep 10
sh() { timeout 60 "$A" shell "$@" </dev/null; }
cap() { sleep "${2:-2}"; timeout 60 "$A" exec-out screencap -p > "out/$1.png"; }
K=com.goreecloud.switchproof
echo "== only the camera name changes, everything else is Android's own"
sh "mkdir -p /product/priv-app/Switch /product/etc/permissions /product/overlay"
timeout 60 "$A" push out/build/own.apk /product/priv-app/Switch/Switch.apk; timeout 60 "$A" push out/build/own.xml /product/etc/permissions/switchproof.xml; timeout 60 "$A" push out/build/overlay2.apk /product/overlay/SwitchProofOverlay2.apk
sh "chmod 755 /product/priv-app/Switch; chmod 644 /product/priv-app/Switch/Switch.apk /product/etc/permissions/switchproof.xml /product/overlay/SwitchProofOverlay2.apk"
sh reboot; sleep 25; timeout 240 "$A" wait-for-device || exit 1
for _ in $(seq 1 60); do [ "$(timeout 20 "$A" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done
timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device; sleep 50
sh 'svc power stayon false; settings put system screen_off_timeout 600000; input keyevent WAKEUP; wm dismiss-keyguard; settings put global hide_error_dialogs 1'
sh cmd overlay lookup com.android.systemui com.android.systemui:string/config_cameraGesturePackage
top() { sh dumpsys activity activities | grep -m1 topResumed | sed 's/.*u0 //'; }
log() { timeout 60 "$A" logcat -d | grep -E 'START u0|GestureLauncher|Camera(Gesture|Launch|Intents)|CentralSurfaces|GCPROOF|StatusBarManager|KeyguardService|ActivityTaskManager: .*(denied|Background)|Unable to start' | tail -16 | cut -c1-260; }
go() { sh input keyevent HOME; sleep 3; timeout 60 "$A" logcat -c; echo "-- $1: $2"; sh "$2"; sleep 9; echo "result: $(top) $(sh dumpsys power | grep -m1 mWakefulness=)"; log; sh "input keyevent WAKEUP"; sleep 1; sh wm dismiss-keyguard; sleep 2; }
for n in 1 2 3; do go "try $n" "input keyevent POWER POWER"; done
go "slower" "input keyevent POWER; input keyevent POWER"
cap 08-power 0
sh "locksettings set-pin 1234"; sleep 2
for n in 1 2; do sh input keyevent SLEEP; sleep 6; timeout 60 "$A" logcat -c; echo "-- dark and locked $n"; sh "input keyevent POWER POWER"; sleep 9; echo "result: $(sh dumpsys activity activities | grep -m2 -E 'ResumedActivity' | tr -s ' ' | tr '\n' ' ') $(sh dumpsys power | grep -m1 mWakefulness=)"; log; cap "10-locked$n" 0; done
echo "== power and volume up together"; sh input keyevent WAKEUP; sh "wm dismiss-keyguard; input text 1234; input keyevent ENTER"; sleep 4; sh input keyevent HOME; sleep 2
sh dumpsys window policy | grep -E 'LongPressOnPower|PowerVolUp|KeyChord'
sh "input keycombination -t 700 POWER VOLUME_UP" ; cap 11-chord 3; sh "dumpsys window windows" | grep -oE 'Window \{[^}]*(GlobalActions|ActionsDialog)[^}]*\}' | head -2
timeout 60 "$A" logcat -d -b crash | grep -E 'Process:' | sort | uniq -c | head -5
rm -rf out/build; timeout 20 "$A" emu kill; echo end
