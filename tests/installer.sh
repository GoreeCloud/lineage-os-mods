#!/bin/sh
# Tests for lib.sh and the update script, in temporary folders only.
# Runs on a computer and, unchanged, in the phone's own shell:
#   sh installer.sh <folder with lib.sh and 60-goreecloud.sh> <empty work folder>
SRC="$1"
T="$2"
FAILED=0
COUNT=0

ok() {
  COUNT=$((COUNT + 1))
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; FAILED=$((FAILED + 1)); fi
}
yes_no() { if "$@" >/dev/null 2>&1; then echo yes; else echo no; fi; }
text_of() { cat "$1" 2>/dev/null; }

add() { # path, content: one file in the package
  mkdir -p "$STAGE/payload/$(dirname "$1")"
  printf '%s' "$2" > "$STAGE/payload/$1"
  echo "$(sha256sum "$STAGE/payload/$1" | cut -d' ' -f1) $(stat -c %s "$STAGE/payload/$1") $1" >> "$STAGE/payload.list"
}

fresh() {
  rm -rf "$T/phone" "$T/stage" "$T/work"
  STAGE="$T/stage" WORK="$T/work" SYS_DIR="$T/phone/system" PROD_DIR="$T/phone/product" EXT_DIR="$T/phone/system_ext" LABEL=no
  mkdir -p "$STAGE/payload" "$WORK" "$SYS_DIR/addon.d" "$PROD_DIR/etc" "$PROD_DIR/app/GoreeCloudLauncher" "$EXT_DIR"
  echo "ro.build.version.sdk=37" > "$SYS_DIR/build.prop"
  echo "ro.lineage.version=24.0-20261106-NIGHTLY-dre" > "$PROD_DIR/etc/build.prop"
  printf 'mode=install\nversion=1\ndevice=dre\nsdk=37\nlineage_major=24\nstamp=2055000000\n' > "$STAGE/addon.conf"
  printf old-launcher > "$PROD_DIR/app/GoreeCloudLauncher/GoreeCloudLauncher.apk"
  add product/app/GoreeCloudLauncher/GoreeCloudLauncher.apk new-launcher
  add product/app/GoreeCloudIdentity/GoreeCloudIdentity.apk identity
  add system/addon.d/60-goreecloud.sh script
}
tree() { ( cd "$T/phone" && find . -type f -o -type d | sort | while read -r f; do [ -f "$f" ] && sha256sum "$f" || echo "$f"; done ) | sha256sum; }

. "$SRC/lib.sh"
L=product/app/GoreeCloudLauncher/GoreeCloudLauncher.apk
I=product/app/GoreeCloudIdentity/GoreeCloudIdentity.apk

fresh
ok "all tools are present" yes "$(yes_no need_tools)"
ok "the right phone is accepted" yes "$(yes_no check_target)"
ok "a good package is accepted" yes "$(yes_no check_payload)"
ok "there is space" yes "$(yes_no check_space)"
ok "it installs" yes "$(yes_no install_all)"
ok "the new launcher is in place" new-launcher "$(text_of "$T/phone/$L")"
ok "the new app is in place" identity "$(text_of "$T/phone/$I")"
ok "an app file can be read by all" 644 "$(stat -c %a "$T/phone/$I")"
ok "a new app folder can be read by all" 755 "$(stat -c %a "$(dirname "$T/phone/$I")")"
ok "the update script can run" 755 "$(stat -c %a "$SYS_DIR/addon.d/60-goreecloud.sh")"
ok "the receipt matches the package" "$(hash_of "$STAGE/payload.list")" "$(hash_of "$T/phone/$RECEIPT")"
ok "Android will look at the new app again" "2055000000 2055000000" "$(stat -c %Y "$T/phone/$L") $(stat -c %Y "$(dirname "$T/phone/$L")")"
ok "no half-written file is left" "" "$(find "$T/phone" -name '*.gc-new')"

rm -rf "$WORK"
ok "installing again works" yes "$(yes_no install_all)"

# A later version that no longer has Identity.
rm -rf "$WORK"; grep -v GoreeCloudIdentity "$STAGE/payload.list" > "$T/list"; cp "$T/list" "$STAGE/payload.list"
ok "a later version installs" yes "$(yes_no install_all)"
ok "a retired app is gone" no "$(yes_no test -e "$(dirname "$T/phone/$I")")"

rm -rf "$WORK"; ok "it can be removed" yes "$(yes_no remove_all)"
ok "the launcher folder is gone" no "$(yes_no test -e "$PROD_DIR/app/GoreeCloudLauncher")"
ok "the update script is gone" no "$(yes_no test -e "$SYS_DIR/addon.d/60-goreecloud.sh")"
ok "the receipt folder is gone" no "$(yes_no test -e "$PROD_DIR/etc/goreecloud")"
ok "the system's own files stay" yes "$(yes_no test -s "$PROD_DIR/etc/build.prop")"
rm -rf "$WORK"; ok "removing twice is refused" no "$(yes_no remove_all)"

# --- The start animation: LineageOS's own file waits beside ours ---
B=product/media/bootanimation.zip
boot() { fresh; mkdir -p "$PROD_DIR/media"; printf stock-boot > "$T/phone/$B"; add "$B" our-boot; add product/etc/permissions/privapp-permissions-GoreeCloudShade.xml list; add product/priv-app/GoreeCloudShade/GoreeCloudShade.apk shade; }
boot; BEFORE=$(tree)
ok "the start animation installs" yes "$(yes_no install_all)"
ok "ours is in place" our-boot "$(text_of "$T/phone/$B")"
ok "the original waits" stock-boot "$(text_of "$T/phone/$B.original")"
ok "an app with system permissions is in place" "shade list" "$(text_of "$PROD_DIR/priv-app/GoreeCloudShade/GoreeCloudShade.apk") $(text_of "$PROD_DIR/etc/permissions/privapp-permissions-GoreeCloudShade.xml")"
ok "Android will look at it again" 2055000000 "$(stat -c %Y "$PROD_DIR/priv-app/GoreeCloudShade")"
rm -rf "$WORK"; ok "installing again works" yes "$(yes_no install_all)"
ok "the original is still LineageOS's" stock-boot "$(text_of "$T/phone/$B.original")"
rm -rf "$WORK"; grep -v "$B" "$STAGE/payload.list" > "$T/list"; cp "$T/list" "$STAGE/payload.list"
ok "a version without it installs" yes "$(yes_no install_all)"
ok "then LineageOS's own is back" stock-boot "$(text_of "$T/phone/$B")"
ok "and nothing waits any more" no "$(yes_no test -e "$T/phone/$B.original")"
boot; install_all >/dev/null; rm -rf "$WORK"
ok "removing works with it" yes "$(yes_no remove_all)"
ok "removing gives LineageOS's own back" stock-boot "$(text_of "$T/phone/$B")"
ok "the app with system permissions is gone" "no no" "$(yes_no test -e "$PROD_DIR/priv-app/GoreeCloudShade") $(yes_no test -e "$PROD_DIR/etc/permissions/privapp-permissions-GoreeCloudShade.xml")"
ok "the shared folders stay" "yes yes" "$(yes_no test -d "$PROD_DIR/media") $(yes_no test -d "$PROD_DIR/etc/permissions")"
boot; rm -rf "$SYS_DIR/addon.d"; printf x > "$SYS_DIR/addon.d"; grep -v " system/" "$STAGE/payload.list" > "$T/list"; grep " system/" "$STAGE/payload.list" >> "$T/list"; cp "$T/list" "$STAGE/payload.list"; mkdir -p "$PROD_DIR/etc/permissions" "$PROD_DIR/priv-app"; BEFORE=$(tree)
ok "a failure after the start animation is noticed" no "$(yes_no install_all)"
ok "it can be undone" yes "$(yes_no roll_back)"
ok "with LineageOS's own as before" "$BEFORE" "$(tree)"
boot; install_all >/dev/null; rm -rf "$WORK"; grep -v "$B" "$STAGE/payload.list" > "$T/list"; cp "$T/list" "$STAGE/payload.list"; rm -rf "$SYS_DIR/addon.d"; printf x > "$SYS_DIR/addon.d"; grep -v " system/" "$STAGE/payload.list" > "$T/list"; grep " system/" "$STAGE/payload.list" >> "$T/list"; cp "$T/list" "$STAGE/payload.list"; BEFORE=$(tree)
ok "a failure after giving it back is noticed" no "$(yes_no install_all)"
ok "that can be undone too" yes "$(yes_no roll_back)"
ok "with ours and the waiting original as before" "$BEFORE" "$(tree)"

fresh; install_all >/dev/null; rm -rf "$WORK"; printf mine > "$T/phone/$I"
ok "removing works with a changed file" yes "$(yes_no remove_all)"
ok "a changed file is kept" mine "$(text_of "$T/phone/$I")"

# LineageOS changes two lines of the update script when it carries it over.
U=system/addon.d/60-goreecloud.sh
carried() {
  fresh; grep -v " $U\$" "$STAGE/payload.list" > "$T/list"; cp "$T/list" "$STAGE/payload.list"
  add "$U" "$(cat "$SRC/60-goreecloud.sh")"
  install_all >/dev/null; rm -rf "$WORK"
  sed -i '0,/#!\/sbin\/sh/{s|#!/sbin/sh|#!/system/bin/sh|}' "$SYS_DIR/addon.d/60-goreecloud.sh"
  sed -i 's|. /tmp/backuptool.functions|. /postinstall/tmp/backuptool.functions|g' "$SYS_DIR/addon.d/60-goreecloud.sh"
}
carried
ok "the carried-over script really differs" no "$(yes_no test "$(hash_of "$SYS_DIR/addon.d/60-goreecloud.sh")" = "$(hash_of "$STAGE/payload/$U")")"
ok "removing works after an update" yes "$(yes_no remove_all)"
ok "the carried-over script is gone too" no "$(yes_no test -e "$SYS_DIR/addon.d/60-goreecloud.sh")"
carried; echo "# mine" >> "$SYS_DIR/addon.d/60-goreecloud.sh"
ok "removing works with a script someone changed" yes "$(yes_no remove_all)"
ok "a script someone changed is kept" yes "$(yes_no test -e "$SYS_DIR/addon.d/60-goreecloud.sh")"

# Fail in the middle: the update script's folder is a file, so it cannot be written.
fresh; rm -rf "$SYS_DIR/addon.d"; printf x > "$SYS_DIR/addon.d"; BEFORE=$(tree)
ok "a failed write is noticed" no "$(yes_no install_all)"
ok "it can be rolled back" yes "$(yes_no roll_back)"
ok "everything is as before" "$BEFORE" "$(tree)"

# --- Removing other apps from the system ---
other() {
  mkdir -p "$PROD_DIR/app/Other/lib/arm64" "$PROD_DIR/etc/sysconfig"
  printf other > "$PROD_DIR/app/Other/Other.apk"; printf lib > "$PROD_DIR/app/Other/lib/arm64/a.so"
  printf hide > "$PROD_DIR/etc/sysconfig/hide.xml"; printf stays > "$PROD_DIR/etc/sysconfig/stays.xml"
  mkdir -p "$PROD_DIR/app/OtherToo"; printf too > "$PROD_DIR/app/OtherToo/OtherToo.apk"
  printf '%s\n' product/app/Other product/etc/sysconfig/hide.xml product/app/NotThere > "$STAGE/drop.list"
}
fresh; other
ok "a removal list is accepted" yes "$(yes_no check_payload)"
ok "installing with a removal list works" yes "$(yes_no install_all)"
ok "the other app is gone" no "$(yes_no test -e "$PROD_DIR/app/Other")"
ok "its settings file is gone" no "$(yes_no test -e "$PROD_DIR/etc/sysconfig/hide.xml")"
ok "a similar name stays" too "$(text_of "$PROD_DIR/app/OtherToo/OtherToo.apk")"
ok "another settings file stays" stays "$(text_of "$PROD_DIR/etc/sysconfig/stays.xml")"
ok "the new launcher is still installed" new-launcher "$(text_of "$T/phone/$L")"
ok "nothing is left waiting" no "$(yes_no test -e "$PROD_DIR/$ATTIC")"
rm -rf "$WORK"; ok "running it again works" yes "$(yes_no install_all)"
fresh; other; rm -rf "$SYS_DIR/addon.d"; printf x > "$SYS_DIR/addon.d"; BEFORE=$(tree)
ok "a failure after the removal is noticed" no "$(yes_no install_all)"
ok "the removal can be undone" yes "$(yes_no roll_back)"
ok "the other app is back, all as before" "$BEFORE" "$(tree)"
ok "a LineageOS app folder can be named" yes "$(yes_no droppable system_ext/app/Stock)"
for bad in system_ext/app system_ext/app/Stock/oat product/app product/app/ product/app/Other/lib product/etc product/etc/build.prop product/etc/sysconfig system/app/X \
  product/app/../etc product/priv-app system_ext/priv-app product/overlay/X.apk; do
  ok "removal refused: $bad" no "$(yes_no droppable "$bad")"
done
fresh; echo product/app/GoreeCloudLauncher > "$STAGE/drop.list"
ok "removing what is installed is refused" no "$(yes_no check_payload)"

fresh; BEFORE=$(tree); printf 'mode=install\nversion=1\ndevice=dre\nsdk=37\nlineage_major=24\n' > "$STAGE/addon.conf"
ok "a package without a date is refused" no "$(yes_no install_all)"
ok "and undone" yes "$(yes_no roll_back)"
ok "with all as before" "$BEFORE" "$(tree)"
for bad in "" 0 1766700000 9999999999 20512224000 205122240 2051222x00 '2055000000;id'; do
  ok "date refused: '$bad'" no "$(yes_no countable_date "$bad")"
done
for good in 2051222400 2067999615; do ok "date accepted: $good" yes "$(yes_no countable_date "$good")"; done

fresh; echo "ro.build.version.sdk=36" > "$SYS_DIR/build.prop"
ok "another Android version is refused" no "$(yes_no check_target)"
fresh; echo "ro.lineage.version=24.0-20261106-NIGHTLY-other" > "$PROD_DIR/etc/build.prop"
ok "another phone is refused" no "$(yes_no check_target)"
fresh; echo "ro.lineage.version=25.0-20261106-NIGHTLY-dre" > "$PROD_DIR/etc/build.prop"
ok "another LineageOS version is refused" no "$(yes_no check_target)"
fresh; rm "$PROD_DIR/etc/build.prop"
ok "a system without a version is refused" no "$(yes_no check_target)"

fresh; printf new-lauNcher > "$STAGE/payload/$L"
ok "a changed file is refused" no "$(yes_no check_payload)"
fresh; printf longer-launcher > "$STAGE/payload/$L"
ok "a wrong size is refused" no "$(yes_no check_payload)"
fresh; rm "$STAGE/payload/$I"
ok "a missing file is refused" no "$(yes_no check_payload)"
fresh; : > "$STAGE/payload.list"
ok "an empty list is refused" no "$(yes_no check_payload)"
for bad in ../etc/passwd product/../../x /product/app/x vendor/app/x product//x 'product/a b' 'product/$(id)' product/app/ data/x; do
  ok "path refused: $bad" no "$(yes_no safe_path "$bad")"
done
fresh; echo "$(hash_of "$STAGE/addon.conf") 999999999999 product/app/Big/Big.apk" >> "$STAGE/payload.list"
ok "a size the shell cannot count is refused" no "$(yes_no check_space)"
fresh
for n in 1 2 3 4; do echo "$(hash_of "$STAGE/addon.conf") 999999999 product/app/Big$n/Big$n.apk" >> "$STAGE/payload.list"; done
free_kb() { echo 3000000; }
ok "a package that is too big is refused" no "$(yes_no check_space)"
free_kb() { echo 5000000; }
ok "the same package fits with more space" yes "$(yes_no check_space)"

# --- The update script, with a stand-in for LineageOS's own functions ---
fresh
UPD="$T/upd"; rm -rf "$UPD"; mkdir -p "$UPD/fn"
cat > "$UPD/fn/backuptool.functions" <<'EOF'
backup_file() { if [ -e "$1" ]; then mkdir -p "$C/$(dirname "$1")"; cp -p "$1" "$C/$1"; fi; }
get_output_path() { echo "$NEW/${1#"$S"/}"; }
restore_file() { o=$(get_output_path "$1"); mkdir -p "$(dirname "$o")"; mv "$C/$1" "$o"; [ "$CUT" != "$(basename "$o")" ] || printf x > "$o"; }
EOF
sed -e "s|/tmp/backuptool.functions|$UPD/fn/backuptool.functions|" -e "s|chown 0:0|: chown|" \
  -e "s|@FILES@|$L|" -e "s|@KEPT@|product/app/Other|" \
  -e "s|@STOCK@|system_ext/priv-app/Stock|" "$SRC/60-goreecloud.sh" > "$UPD/run.sh"
mkdir -p "$PROD_DIR/app/Other/lib/arm64"; printf other > "$PROD_DIR/app/Other/Other.apk"; printf lib > "$PROD_DIR/app/Other/lib/arm64/a.so"
ln -s "$PROD_DIR" "$SYS_DIR/product"
export S="$SYS_DIR" C="$UPD/backup" NEW="$UPD/new" CUT=none
update() { rm -rf "$C" "$NEW"; mkdir -p "$C" "$NEW/product/app" "$NEW/system_ext/priv-app/Stock/oat" "$NEW/system_ext/priv-app/StockToo"
  printf stock > "$NEW/system_ext/priv-app/Stock/Stock.apk"; printf too > "$NEW/system_ext/priv-app/StockToo/StockToo.apk"; for s in pre-backup backup post-backup pre-restore restore post-restore; do sh "$UPD/run.sh" "$s" || return 1; done; }
ok "an update runs" yes "$(yes_no update)"
ok "an add-on app survives" old-launcher "$(text_of "$NEW/$L")"
ok "a kept app survives" other "$(text_of "$NEW/product/app/Other/Other.apk")"
ok "its library survives" lib "$(text_of "$NEW/product/app/Other/lib/arm64/a.so")"
ok "a restored folder can be read by all" 755 "$(stat -c %a "$NEW/product/app/Other/lib/arm64")"
ok "nothing else is carried over" 3 "$(find "$NEW/product" -type f | wc -l | tr -d ' ')"
ok "a LineageOS app stays removed" no "$(yes_no test -e "$NEW/system_ext/priv-app/Stock")"
ok "a LineageOS app with a similar name stays" too "$(text_of "$NEW/system_ext/priv-app/StockToo/StockToo.apk")"
for bad in system_ext system_ext/priv-app system_ext/priv-app/ system_ext/priv-app/StockToo/oat system_ext/priv-app/../priv-app product/etc /; do
  sed "s|^system_ext/priv-app/Stock\$|$bad|" "$UPD/run.sh" > "$UPD/bad.sh"
  mv "$UPD/run.sh" "$UPD/good.sh"; mv "$UPD/bad.sh" "$UPD/run.sh"; update >/dev/null 2>&1; mv "$UPD/good.sh" "$UPD/run.sh"
  ok "the update script refuses to remove: $bad" "too stock" "$(text_of "$NEW/system_ext/priv-app/StockToo/StockToo.apk") $(text_of "$NEW/system_ext/priv-app/Stock/Stock.apk")"
done
export CUT=Other.apk
update >/dev/null 2>&1
ok "a file cut short is dropped" no "$(yes_no test -e "$NEW/product/app/Other/Other.apk")"
ok "the others are still restored" old-launcher "$(text_of "$NEW/$L")"

export CUT=none
sed -i "s|^product/app/Other\$||" "$UPD/run.sh"
ok "an update runs with nothing extra to keep" yes "$(yes_no update)"
ok "then only the add-on is carried over" "$NEW/$L" "$(find "$NEW/product" -type f)"

# --- An update with the start animation and an app with system permissions ---
SHADE=product/priv-app/GoreeCloudShade/GoreeCloudShade.apk; LIST=product/etc/permissions/privapp-permissions-GoreeCloudShade.xml
mkdir -p "$PROD_DIR/media" "$PROD_DIR/priv-app/GoreeCloudShade" "$PROD_DIR/etc/permissions"
printf our-boot > "$PROD_DIR/media/bootanimation.zip"; printf old-stock > "$PROD_DIR/media/bootanimation.zip.original"; printf shade > "$PROD_DIR/${SHADE#product/}"; printf list > "$PROD_DIR/${LIST#product/}"
sed -e "s|/tmp/backuptool.functions|$UPD/fn/backuptool.functions|" -e "s|chown 0:0|: chown|" -e "s|@FILES@|$LIST\nproduct/media/bootanimation.zip\n$SHADE|" -e "s|@KEPT@||" -e "s|@STOCK@||" "$SRC/60-goreecloud.sh" > "$UPD/run.sh"
parts() { rm -rf "$C" "$NEW"; mkdir -p "$C" "$NEW/product/media" "$NEW/product/priv-app"; printf new-stock > "$NEW/product/media/bootanimation.zip"; for s in pre-backup backup post-backup pre-restore restore post-restore; do sh "$UPD/run.sh" "$s" || return 1; done; }
ok "an update with them runs" yes "$(yes_no parts)"
ok "our start animation survives" our-boot "$(text_of "$NEW/product/media/bootanimation.zip")"
ok "the new system's own waits" new-stock "$(text_of "$NEW/product/media/bootanimation.zip.original")"
ok "the app and its list survive" "shade list" "$(text_of "$NEW/$SHADE") $(text_of "$NEW/$LIST")"
export CUT=bootanimation.zip; parts >/dev/null 2>&1
ok "ours cut short gives way to the new system's own" new-stock "$(text_of "$NEW/product/media/bootanimation.zip")"
export CUT=privapp-permissions-GoreeCloudShade.xml; parts >/dev/null 2>&1
ok "without its list the app is left out, so the phone starts" "no no" "$(yes_no test -e "$NEW/$LIST") $(yes_no test -e "$NEW/$SHADE")"
export CUT=none

rm -rf "$T/phone" "$T/stage" "$T/work" "$UPD" "$T/list"
echo "$COUNT checks, $FAILED failed"
[ "$FAILED" = 0 ]
