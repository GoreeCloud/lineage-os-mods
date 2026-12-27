#!/sbin/sh
# GoreeCloud add-on: the installer's working parts.
#
# Sourced by update-binary in recovery, and by the tests with temporary folders.
# Nothing here mounts anything or names a real partition. The caller sets:
#   STAGE     unpacked package: addon.conf, payload.list, drop.list, payload/
#   WORK      private scratch folder for the journal and the old files
#   SYS_DIR   where /system is, PROD_DIR where /product is, EXT_DIR /system_ext
#   LABEL     "yes" to set owner and SELinux label (recovery), "no" in tests
# payload.list lines are "<sha256> <bytes> <path>", path like product/app/X/X.apk

RECEIPT=product/etc/goreecloud/addon.list
UPDATE_SCRIPT=system/addon.d/60-goreecloud.sh
# Dropped apps wait here, on their own partition, until everything else is done.
ATTIC=.goreecloud-dropped
# The one file of LineageOS that is replaced. Its original waits beside it.
REPLACED=product/media/bootanimation.zip
FILE_LABEL=u:object_r:system_file:s0

say() { echo "$1"; }

# Every tool used below, so a missing one is found before anything is written.
need_tools() {
  local t
  for t in cat chmod cp cut df dirname grep mkdir mv rm rmdir sed sha256sum stat sync tail touch tr; do
    command -v "$t" >/dev/null 2>&1 || { say "Recovery has no '$t' command."; return 1; }
  done
}

prop() { grep -m 1 "^$2=" "$1" 2>/dev/null | cut -d= -f2-; }

# Only these three partitions, and no way to climb out of them.
safe_path() {
  case "$1" in
    *..*|*//*|*[!A-Za-z0-9._/+-]*|*/) return 1 ;;
    product/?*|system/?*|system_ext/?*) return 0 ;;
    *) return 1 ;;
  esac
}

real_path() {
  case "$1" in
    product/*) echo "$PROD_DIR/${1#product/}" ;;
    system_ext/*) echo "$EXT_DIR/${1#system_ext/}" ;;
    system/*) echo "$SYS_DIR/${1#system/}" ;;
  esac
}

# What may be dropped: one app's whole folder, or one settings file.
droppable() {
  safe_path "$1" || return 1
  case "$1" in
    product/app/*/*|product/priv-app/*/*|system_ext/app/*/*|system_ext/priv-app/*/*|product/etc/sysconfig/*/*) return 1 ;;
    product/app/?*|product/priv-app/?*|system_ext/app/?*|system_ext/priv-app/?*|product/etc/sysconfig/?*.xml) return 0 ;;
    *) return 1 ;;
  esac
}

attic_path() {
  case "$1" in
    product/*) echo "$PROD_DIR/$ATTIC/${1#product/}" ;;
    system_ext/*) echo "$EXT_DIR/$ATTIC/${1#system_ext/}" ;;
  esac
}

hash_of() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }

# Is the installed file still the one that was listed? LineageOS changes two lines
# of the update script when it carries it over, so that change alone is accepted.
unchanged() {
  local file
  file=$(real_path "$1")
  [ "$(hash_of "$file")" = "$2" ] && return 0
  [ "$1" = "$UPDATE_SCRIPT" ] || return 1
  [ "$(sed -e '1s|^#!/system/bin/sh$|#!/sbin/sh|' \
    -e 's|^\. /postinstall/tmp/backuptool\.functions$|. /tmp/backuptool.functions|' "$file" | sha256sum | cut -d' ' -f1)" = "$2" ]
}

# The installed system must be the one this package was made for.
check_target() {
  local want_device want_sdk want_major version sdk
  want_device=$(prop "$STAGE/addon.conf" device)
  want_sdk=$(prop "$STAGE/addon.conf" sdk)
  want_major=$(prop "$STAGE/addon.conf" lineage_major)
  if [ -z "$want_device" ] || [ -z "$want_sdk" ] || [ -z "$want_major" ]; then
    say "The package does not name its target."
    return 1
  fi
  sdk=$(prop "$SYS_DIR/build.prop" ro.build.version.sdk)
  version=$(prop "$PROD_DIR/etc/build.prop" ro.lineage.version)
  [ -n "$version" ] || version=$(prop "$SYS_DIR/build.prop" ro.lineage.version)
  if [ "$sdk" != "$want_sdk" ]; then
    say "Made for Android SDK $want_sdk, this system has '$sdk'."
    return 1
  fi
  case "$version" in
    "$want_major".*-"$want_device") return 0 ;;
  esac
  say "Made for LineageOS $want_major on $want_device, this system is '$version'."
  return 1
}

# Every file must be listed, complete and unchanged before the first write.
check_payload() {
  local sum size path count=0
  [ -s "$STAGE/payload.list" ] || { say "The package has no file list."; return 1; }
  while read -r sum size path; do
    safe_path "$path" || { say "Refused path: $path"; return 1; }
    [ -f "$STAGE/payload/$path" ] || { say "Missing from the package: $path"; return 1; }
    [ "$(stat -c %s "$STAGE/payload/$path")" = "$size" ] || { say "Wrong size: $path"; return 1; }
    [ "$(hash_of "$STAGE/payload/$path")" = "$sum" ] || { say "Damaged file: $path"; return 1; }
    count=$((count + 1))
  done < "$STAGE/payload.list"
  if [ -f "$STAGE/drop.list" ]; then
    while read -r path; do
      droppable "$path" || { say "Refused to remove: $path"; return 1; }
      cut -d' ' -f3 "$STAGE/payload.list" | grep -Fq "$path/" && { say "Both installed and removed: $path"; return 1; }
    done < "$STAGE/drop.list"
  fi
  say "$count files checked."
}

# Android's shell counts in 32 bits, so a size of ten digits or more would wrap.
countable() { case "$1" in ''|*[!0-9]*|??????????*) return 1 ;; esac; }

free_kb() { df -kP "$1" 2>/dev/null | tail -n 1 | tr -s ' ' | cut -d' ' -f4; }

# New files are written beside the old ones, so old space is not counted as free.
check_space() {
  local prefix sum size path need free
  for prefix in product system system_ext; do
    need=0
    while read -r sum size path; do
      countable "$size" || { say "Size not accepted: $path"; return 1; }
      case "$path" in "$prefix"/*) need=$((need + size / 1024 + 4)) ;; *) continue ;; esac
      # The original is copied before it is replaced.
      if [ "$path" = "$REPLACED" ] && [ -f "$(real_path "$path")" ]; then
        size=$(stat -c %s "$(real_path "$path")")
        countable "$size" || { say "Size not accepted: $path"; return 1; }
        need=$((need + size / 1024 + 4))
      fi
    done < "$STAGE/payload.list"
    [ "$need" -gt 0 ] || continue
    free=$(free_kb "$(real_path "$prefix/.")")
    countable "$free" || { say "Could not read the free space of $prefix."; return 1; }
    if [ "$free" -lt $((need + 8192)) ]; then
      say "Not enough space on $prefix: $need KB needed, $free KB free."
      return 1
    fi
  done
}

# Remember what was there, so roll_back can put it back.
remember() {
  local path="$1" dest
  dest=$(real_path "$path")
  if [ -e "$dest" ]; then
    mkdir -p "$WORK/old/$(dirname "$path")" || return 1
    cp -p "$dest" "$WORK/old/$path" || return 1
    [ "$(hash_of "$dest")" = "$(hash_of "$WORK/old/$path")" ] || return 1
    echo "old $path" >> "$WORK/journal"
  else
    echo "new $path" >> "$WORK/journal"
  fi
}

own() {
  chmod "$1" "$2" || return 1
  [ "$LABEL" = yes ] || return 0
  chown 0:0 "$2" && chcon "$FILE_LABEL" "$2"
}

# Create missing folders one at a time so each gets the right owner and label.
make_dir() {
  [ -d "$1" ] && return 0
  make_dir "$(dirname "$1")" || return 1
  mkdir "$1" && own 0755 "$1"
}

# Write beside the target, check the copy, then swap it in.
put_file() {
  local from="$1" dest="$2" sum="$3" mode=0644
  case "$dest" in *.sh) mode=0755 ;; esac
  make_dir "$(dirname "$dest")" || return 1
  rm -f "$dest.gc-new"
  if cp "$from" "$dest.gc-new" && own "$mode" "$dest.gc-new" \
    && [ "$(hash_of "$dest.gc-new")" = "$sum" ] && mv -f "$dest.gc-new" "$dest"; then
    return 0
  fi
  rm -f "$dest.gc-new"
  return 1
}

# Only folders this add-on can own: one app's folder, those inside it, its receipt's.
drop_empty_dir() {
  case "$1" in
    product/app/?*|product/priv-app/?*|system_ext/priv-app/?*|product/etc/goreecloud) ;;
    *) return 0 ;;
  esac
  rmdir "$(real_path "$1")" 2>/dev/null || return 0
  drop_empty_dir "$(dirname "$1")"
}

empty_attic() { rm -rf "${PROD_DIR:?}/$ATTIC" "${EXT_DIR:?}/$ATTIC"; }

# Move apps out of the system. A move is instant and can be undone completely.
drop_others() {
  local path away
  [ -f "$STAGE/drop.list" ] || return 0
  empty_attic || return 1
  while read -r path; do
    [ -e "$(real_path "$path")" ] || { say "Already gone: $path"; continue; }
    away=$(attic_path "$path")
    mkdir -p "$(dirname "$away")" || return 1
    echo "moved $path" >> "$WORK/journal"
    mv "$(real_path "$path")" "$away" || { say "Could not remove $path"; return 1; }
    say "Removed ${path##*/}"
  done < "$STAGE/drop.list"
}

roll_back() {
  local kind path dest bad=0
  [ -f "$WORK/journal" ] || return 0
  while read -r kind path; do
    dest=$(real_path "$path")
    if [ "$kind" = moved ]; then
      [ -e "$dest" ] || mv "$(attic_path "$path")" "$dest" || { say "Could not restore $path"; bad=1; }
    elif [ "$kind" = old ]; then
      put_file "$WORK/old/$path" "$dest" "$(hash_of "$WORK/old/$path")" || { say "Could not restore $path"; bad=1; }
    else
      rm -f "$dest"
      drop_empty_dir "$(dirname "$path")"
    fi
  done < "$WORK/journal"
  [ "$bad" = 0 ] && empty_attic
  sync
  return $bad
}

listed() { cut -d' ' -f3 "$STAGE/payload.list" | grep -Fxq "$1"; }

forget_file() { remember "$1" && rm -f "$(real_path "$1")"; }

# Save LineageOS's own file once, the first time ours takes its place.
keep_original() {
  local dest
  dest=$(real_path "$1")
  if [ ! -f "$dest" ] || [ -e "$dest.original" ]; then return 0; fi
  grep -Fq " $1" "$(real_path "$RECEIPT")" 2>/dev/null && return 0
  remember "$1.original" && put_file "$dest" "$dest.original" "$(hash_of "$dest")"
}

# Put it back when ours goes.
give_back() {
  local dest
  [ "$1" = "$REPLACED" ] || return 0
  dest=$(real_path "$1")
  [ -f "$dest.original" ] || return 0
  put_file "$dest.original" "$dest" "$(hash_of "$dest.original")" && forget_file "$1.original"
}

# Files an earlier version of this add-on installed and this one no longer has.
remove_retired() {
  local sum size path
  [ -f "$(real_path "$RECEIPT")" ] || return 0
  cp "$(real_path "$RECEIPT")" "$WORK/receipt.before" || return 1
  while read -r sum size path; do
    safe_path "$path" || continue
    listed "$path" && continue
    [ -e "$(real_path "$path")" ] || continue
    if ! unchanged "$path" "$sum"; then
      say "Kept, because it was changed: $path"
      continue
    fi
    forget_file "$path" || return 1
    give_back "$path" || return 1
    drop_empty_dir "$(dirname "$path")"
  done < "$WORK/receipt.before"
}

# Android keeps what it once read about a system app until the app's folder is newer
# than that note. Recovery's clock is often in 1970, so it would never look again.
# The package therefore brings its own date, far ahead and different for each content.
set_dates() {
  local stamp sum size path
  stamp=$(prop "$STAGE/addon.conf" stamp)
  countable_date "$stamp" || { say "The package has no valid date."; return 1; }
  while read -r sum size path; do
    case "$path" in
      product/app/*/*.apk|product/priv-app/*/*.apk) touch -d "@$stamp" "$(real_path "$path")" "$(real_path "$(dirname "$path")")" || return 1 ;;
    esac
  done < "$STAGE/payload.list"
}

# Ten digits, all of them in 2035, as tools/addon.py makes them.
countable_date() {
  case "$1" in
    *[!0-9]*) return 1 ;;
    205[1-9]??????|206[0-7]??????) return 0 ;;
    *) return 1 ;;
  esac
}

start_journal() {
  mkdir -p "$WORK/old" || return 1
  : > "$WORK/journal"
}

install_all() {
  local sum size path
  start_journal || return 1
  drop_others || return 1
  remove_retired || return 1
  while read -r sum size path; do
    if [ "$path" = "$REPLACED" ]; then keep_original "$path" || { say "Could not save the original $path"; return 1; }; fi
    remember "$path" || { say "Could not save the old $path"; return 1; }
    put_file "$STAGE/payload/$path" "$(real_path "$path")" "$sum" || { say "Could not write $path"; return 1; }
  done < "$STAGE/payload.list"
  remember "$RECEIPT" || return 1
  put_file "$STAGE/payload.list" "$(real_path "$RECEIPT")" "$(hash_of "$STAGE/payload.list")" || return 1
  set_dates || { say "Could not set the dates."; return 1; }
  sync
  while read -r sum size path; do
    [ "$(hash_of "$(real_path "$path")")" = "$sum" ] || { say "Read back failed: $path"; return 1; }
  done < "$STAGE/payload.list"
  # The last step, after which the dropped apps cannot come back.
  empty_attic || say "Some space could not be freed."
  sync
}

# Removes exactly what the receipt on the phone lists, and nothing changed since.
remove_all() {
  local sum size path
  start_journal || return 1
  [ -f "$(real_path "$RECEIPT")" ] || { say "The add-on is not installed."; return 1; }
  cp "$(real_path "$RECEIPT")" "$WORK/receipt.before" || return 1
  while read -r sum size path; do
    safe_path "$path" || { say "Skipped an unsafe line in the receipt."; continue; }
    [ -e "$(real_path "$path")" ] || continue
    if ! unchanged "$path" "$sum"; then
      say "Kept, because it was changed: $path"
      continue
    fi
    forget_file "$path" || return 1
    give_back "$path" || return 1
    drop_empty_dir "$(dirname "$path")"
  done < "$WORK/receipt.before"
  forget_file "$RECEIPT" || return 1
  drop_empty_dir "$(dirname "$RECEIPT")"
  sync
}
