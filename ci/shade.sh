#!/bin/bash
# Throwaway test: which parts of Android 17's notification shade can an overlay change?
set -u
mkdir -p out; exec > >(tee out/log.txt) 2>&1
sudo setfacl -m "u:$(id -u):rw" /dev/kvm
export ANDROID_AVD_HOME="$PWD/avd"; mkdir -p "$ANDROID_AVD_HOME"
S="$ANDROID_HOME/cmdline-tools/latest/bin"; I="system-images;android-37.0;default;x86_64"
yes | "$S/sdkmanager" --licenses >/dev/null 2>&1
"$S/sdkmanager" "$I" emulator platform-tools >/dev/null || exit 1
echo no | "$S/avdmanager" create avd -n t -k "$I" -d pixel_6 || exit 1
A="$ANDROID_HOME/platform-tools/adb"
"$ANDROID_HOME/emulator/emulator" -avd t -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect -memory 4096 > out/emulator.txt 2>&1 &
timeout 180 "$A" wait-for-device || { echo "no emulator"; cat out/emulator.txt; exit 1; }
for _ in $(seq 1 150); do [ "$("$A" shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done
timeout 30 "$A" root; sleep 4; timeout 60 "$A" wait-for-device || exit 1; sleep 40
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

shot 00-stock
echo "== shapes"; set_ dimen/notification_corner_radius 0x05 "$(dp 8)"; set_ dimen/notification_corner_radius_small 0x05 "$(dp 8)"; set_ dimen/notification_scrim_corner_radius 0x05 "$(dp 4)"
set_ dimen/notification_divider_height 0x05 "$(dp 12)"; set_ dimen/notification_side_paddings_single 0x05 "$(dp 30)"; set_ dimen/qs_corner_radius 0x05 "$(dp 4)"
restart; shot 01-shapes; reset
echo "== grid"; set_ integer/quick_settings_infinite_grid_num_columns 0x10 6; set_ integer/quick_qs_paginated_grid_num_rows 0x10 1; set_ integer/quick_settings_paginated_grid_num_rows 0x10 3
set_ dimen/qs_tile_margin_horizontal 0x05 "$(dp 2)"; set_ dimen/qs_tile_margin_vertical 0x05 "$(dp 20)"
restart; shot 02-grid; reset
echo "== colors"; set_ color/shade_header_text_color 0x1c 0xffd00000; set_ color/shade_panel_fallback 0x1c 0xff80e080; set_ color/notification_scrim_base 0x1c 0xff8080ff; set_ color/notification_scrim_fallback 0x1c 0xffffc060
restart; shot 03-colors; reset; restart
echo "== palettes"
M='{"android.theme.customization.color_source":"preset","android.theme.customization.theme_style":"MONOCHROMATIC","android.theme.customization.system_palette":"303030","android.theme.customization.accent_color":"303030"}'
D='{"android.theme.customization.color_source":"preset","android.theme.customization.theme_style":"TONAL_SPOT","android.theme.customization.system_palette":"4B3FA8","android.theme.customization.accent_color":"4B3FA8"}'
V='{"android.theme.customization.color_source":"preset","android.theme.customization.theme_style":"VIBRANT","android.theme.customization.system_palette":"4B3FA8","android.theme.customization.accent_color":"4B3FA8"}'
theme "$M"; shot 04-mono; night yes; shot 05-mono-dark; night no
theme "$D"; shot 06-dusk; night yes; shot 07-dusk-dark; night no
theme "$V"; shot 08-vibrant; night yes; shot 09-vibrant-dark; night no
sh 'settings get secure theme_customization_overlay_packages; settings get secure sysui_qs_tiles; for c in accent1_100 accent1_200 accent1_600 accent2_100 accent2_600 accent3_600 neutral1_10 neutral1_50 neutral1_100 neutral1_900 neutral2_100 neutral2_700; do echo "$c $(cmd overlay lookup android android:color/system_$c)"; done'
timeout 20 "$A" emu kill; ls out | wc -l; echo end
