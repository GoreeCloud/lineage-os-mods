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
if [ -d ci/boot ]; then echo "== boot animation"; (cd ci/boot && zip -q0r ../../out/bootanimation.zip desc.txt part*); timeout 60 "$A" remount | tail -1; sh "mkdir -p /product/media; setprop debug.sf.nobootanim 0"; timeout 60 "$A" push out/bootanimation.zip /product/media/bootanimation.zip; sh "chmod 644 /product/media/bootanimation.zip; rm -f /data/bootanim; setprop service.bootanim.exit 0; setprop ctl.start bootanim"; for i in 1 2 3 4 5 6; do cap "79-boot$i"; sleep 0.3; done; sh "getprop init.svc.bootanim"; sh 'setprop service.bootanim.exit 1'; sleep 3; sh 'getprop init.svc.bootanim'; timeout 60 "$A" logcat -d -s BootAnimation | tail -5 | cut -c1-160; fi
rm -rf out/build
timeout 20 "$A" emu kill; ls out | wc -l; echo end
