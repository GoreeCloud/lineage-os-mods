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
echo "== swipe up"; sh input swipe 540 2385 540 1500 120; cap 03-after-up; sh dumpsys activity activities | grep -m1 topResumed
sh am start -a android.settings.SETTINGS >/dev/null; sleep 4
echo "== swipe up and hold"; sh "input motionevent DOWN 540 2385; input motionevent MOVE 540 2100; input motionevent MOVE 540 1800; sleep 1; input motionevent UP 540 1800"; cap 04-switcher 4; sh dumpsys activity activities | grep -m1 topResumed
echo "== open and close"; sh am start -n $K/.R --es do open >/dev/null; sleep 6; sh dumpsys activity activities | grep -m1 topResumed; sh am start -n $K/.R --es do close >/dev/null; cap 05-after-close 4
echo "== Android's own ways"; sh input keyevent APP_SWITCH; sleep 3; sh dumpsys activity activities | grep -m1 topResumed; cap 06-key
sh am start -a android.settings.SETTINGS >/dev/null; sleep 4; echo "back gesture"; sh input swipe 2 1200 600 1200 200; sleep 3; sh dumpsys activity activities | grep -m1 topResumed
sh cmd overlay enable-exclusive --category com.android.internal.systemui.navbar.threebutton; sleep 5; sh am start -a android.settings.SETTINGS >/dev/null; sleep 4; sh input tap 860 2365; sleep 1; sh input tap 850 2340; cap 07-button 3; sh dumpsys activity activities | grep -m1 topResumed
sh cmd overlay enable-exclusive --category com.android.internal.systemui.navbar.gestural; sleep 3
echo "== power twice"; sh input keyevent HOME; sleep 2; sh "input keyevent POWER; input keyevent POWER"; cap 08-power 3; sh dumpsys activity activities | grep -m1 topResumed; sh dumpsys power | grep -m1 mWakefulness=
sh input keyevent HOME; sleep 2; sh input keyevent --doubletap POWER 2>&1 | head -2; cap 09-power 3; sh dumpsys activity activities | grep -m1 topResumed
echo "== power twice while locked"; sh "locksettings set-pin 1234"; sh "svc power stayon false"; sh input keyevent HOME; sleep 1; sh input keyevent SLEEP; sleep 4; sh "input keyevent POWER; input keyevent POWER"; cap 10-power-locked 3; sh dumpsys activity activities | grep -m1 topResumed; sh dumpsys power | grep -m1 mWakefulness=
echo "== log"; timeout 60 "$A" logcat -d -s GCPROOF | tail -90 | cut -c1-230
timeout 60 "$A" logcat -d -b crash | grep -E 'Process:|Exception' | sort | uniq -c | head; timeout 60 "$A" logcat -d -b events | grep -c am_anr
rm -rf out/build; timeout 20 "$A" emu kill; echo end
