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
echo "== the launcher of Android goes, the own parts come"
sh pm path com.android.launcher3; L=$(sh pm path com.android.launcher3 | tr -d '\r' | sed 's/package://' | xargs -r dirname); echo "$L"; case "$L" in /system_ext/priv-app/*|/product/priv-app/*|/system/priv-app/*) sh "rm -rf $L";; esac
sh "mkdir -p /product/priv-app/Switch /product/etc/permissions /product/overlay"
timeout 60 "$A" push out/build/own.apk /product/priv-app/Switch/Switch.apk; timeout 60 "$A" push out/build/own.xml /product/etc/permissions/switchproof.xml; timeout 60 "$A" push out/build/overlay.apk /product/overlay/SwitchProofOverlay.apk
sh "chmod 755 /product/priv-app/Switch; chmod 644 /product/priv-app/Switch/Switch.apk /product/etc/permissions/switchproof.xml /product/overlay/SwitchProofOverlay.apk"
timeout 30 "$A" reboot; sleep 25; timeout 240 "$A" wait-for-device || exit 1
for _ in $(seq 1 60); do [ "$(timeout 20 "$A" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done
timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device || exit 1; sleep 45
sh 'wm size 1080x2400; wm density 450; svc power stayon true; input keyevent WAKEUP; wm dismiss-keyguard; settings put global hide_error_dialogs 1'
echo "launcher of Android: $(sh pm path com.android.launcher3)"
sh dumpsys activity recents | grep -E 'mRecentsComponent' ; sh cmd overlay list android | grep switch; sh cmd overlay lookup android android:integer/config_doublePressOnPowerBehavior
sh "settings put secure enabled_accessibility_services $K/$K.G; settings put secure accessibility_enabled 1"; sleep 6
sh cmd overlay enable-exclusive --category com.android.internal.systemui.navbar.gestural; sleep 4; sh settings get secure navigation_mode
sh input keyevent HOME; cap 01-home
sh am start -a android.settings.SETTINGS >/dev/null; sleep 6; sh am start -n com.android.deskclock/.DeskClock >/dev/null; sleep 1; sh am start -a android.intent.action.VIEW -t vnd.android.cursor.dir/contact -d content://com.android.contacts/contacts >/dev/null; sleep 6; cap 02-app
sh am start -a android.settings.SETTINGS >/dev/null; sleep 5; sh am start -n $K/.R >/dev/null; cap 04-switcher 4
top() { sh dumpsys activity activities | grep -m1 topResumed | sed 's/.*u0 //'; }
for k in integer/config_doubleTapPowerGestureMode integer/config_defaultDoubleTapPowerGestureAction integer/config_doublePressOnPowerBehavior integer/config_longPressOnPowerBehavior bool/config_cameraDoubleTapPowerGestureEnabled string/config_doublePressOnPowerTargetActivity; do echo "$k $(sh cmd overlay lookup android android:$k 2>&1 | head -1)"; done
twice() { sh input keyevent HOME; sleep 2; sh "input keyevent POWER POWER"; sleep 4; echo "$1: $(top) $(sh dumpsys power | grep -m1 mWakefulness=)"; timeout 60 "$A" logcat -d -t 400 | grep -iE 'powerPress|MultiPress|target activity|SingleKey|double|WindowManager: |PowerManagerService: (Waking|Going)' | tail -12 | cut -c1-200; }
sh "settings put secure camera_double_tap_power_gesture_disabled 1"; sleep 2; twice "camera gesture off"; cap 08-power 0
sh "settings put secure double_tap_power_button_gesture_enabled 0"; sleep 2; twice "both off"; cap 09-power 0
sh dumpsys window policy | grep -iE 'OnPower|Power' | head -20
sh dumpsys activity service SystemUIService >/dev/null; sh "settings list global" | grep -i power_button
sh reboot; sleep 25; timeout 240 "$A" wait-for-device; for _ in $(seq 1 60); do [ "$(timeout 20 "$A" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done; timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device; sleep 40; sh 'input keyevent WAKEUP; wm dismiss-keyguard'; twice "both off, after a restart"
sh "locksettings set-pin 1234; svc power stayon false"; sh input keyevent HOME; sleep 1; sh input keyevent SLEEP; sleep 4; sh "input keyevent POWER POWER"; sleep 4; echo "from a dark, locked screen: $(top) $(sh dumpsys power | grep -m1 mWakefulness=) locked=$(sh dumpsys window | grep -m1 -o 'mDreamingLockscreen=[a-z]*')"; cap 10-power-locked 0
sh input keyevent SLEEP; sleep 4; sh "input keyevent POWER"; sleep 3; echo "one press: $(top) $(sh dumpsys power | grep -m1 mWakefulness=)"
echo "== log"; timeout 60 "$A" logcat -d -s GCPROOF | tail -90 | cut -c1-230
timeout 60 "$A" logcat -d -b crash | grep -E 'Process:|Exception' | sort | uniq -c | head; timeout 60 "$A" logcat -d -b events | grep -c am_anr
rm -rf out/build; timeout 20 "$A" emu kill; echo end
