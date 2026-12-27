#!/sbin/sh
#
# ADDOND_VERSION=3
#
# /system/addon.d/60-goreecloud.sh
# Keeps the GoreeCloud add-on when LineageOS updates. The LineageOS updater runs
# it with "backup" before the new system is written and "restore" afterwards.
#
. /tmp/backuptool.functions

# Files the add-on installed.
list_files() {
cat <<EOF
@FILES@
EOF
}

# Folders or files that were added to this phone separately and must stay.
list_kept() {
cat <<EOF
@KEPT@
EOF
}

# Apps of LineageOS itself that must not come back with an update.
list_stock() {
cat <<EOF
@STOCK@
EOF
}

# Only whole app folders, and only in the new system.
remove_stock() {
  list_stock | while read -r ENTRY; do
    case "$ENTRY" in
      *..*|*/*/*/*) continue ;;
      product/app/?*|product/priv-app/?*|system_ext/app/?*|system_ext/priv-app/?*) ;;
      *) continue ;;
    esac
    OUT=$(get_output_path "$S/$ENTRY")
    [ -d "$OUT" ] || continue
    rm -rf "$OUT"
    if [ -e "$OUT" ]; then echo "GoreeCloud: could not remove $ENTRY"; fi
  done
}

# Everything to carry over, as it is under $1 right now.
list_present() {
  ( cd "$1" 2>/dev/null || exit 0
    { list_files; list_kept; } | while read -r ENTRY; do
      [ -n "$ENTRY" ] || continue
      [ -e "$ENTRY" ] && find "$ENTRY" -type f
    done )
}

# Folders below product/app and the like: owned by root, readable by all.
fix_dirs() {
  case "$1" in product/*/*|system_ext/*/*) ;; *) return 0 ;; esac
  chown 0:0 "$(get_output_path "$S/$1")"
  chmod 0755 "$(get_output_path "$S/$1")"
  fix_dirs "$(dirname "$1")"
}

# An app with system permissions stops the phone from starting when its list is missing.
permitted() {
  case "$1" in product/priv-app/*/*) ;; *) return 0 ;; esac
  NAME=${1#product/priv-app/}
  [ -s "$(get_output_path "$S/product/etc/permissions/privapp-permissions-${NAME%%/*}.xml")" ]
}

# A file cut short by a full partition is worse than a missing one.
restore_checked() {
  permitted "$1" || { echo "GoreeCloud: left out, its permission list is missing: $1"; return; }
  SIZE=$(stat -c %s "$C/$S/$1")
  OUT=$(get_output_path "$S/$1")
  # The new system brings its own start animation. It waits beside ours.
  case "$1" in product/media/bootanimation.zip) if [ -f "$OUT" ]; then mv -f "$OUT" "$OUT.original"; fi ;; esac
  restore_file "$S/$1"
  if [ "$(stat -c %s "$OUT" 2>/dev/null)" != "$SIZE" ]; then
    echo "GoreeCloud: could not restore $1"
    rm -f "$OUT"
    if [ -f "$OUT.original" ]; then mv -f "$OUT.original" "$OUT"; fi
    return
  fi
  chown 0:0 "$OUT"
  case "$1" in *.sh) chmod 0755 "$OUT" ;; *) chmod 0644 "$OUT" ;; esac
  fix_dirs "$(dirname "$1")"
}

case "$1" in
  backup)
    list_present "$S" | while read -r FILE; do
      backup_file "$S/$FILE"
    done
  ;;
  restore)
    # The updater may move files out of the backup, so list them all first.
    FOUND=$(list_present "$C/$S")
    echo "$FOUND" | while read -r FILE; do
      [ -n "$FILE" ] && restore_checked "$FILE"
    done
    remove_stock
  ;;
  pre-backup|post-backup|pre-restore|post-restore)
    # Nothing to do
  ;;
esac
