#!/bin/bash
# Back up, flash or restore the original Drop CTRL (v1).
#   ./flash.sh backup            save the current firmware to backups/
#   ./flash.sh flash             flash out/drop-ctrl-via.hex (needs a backup first)
#   ./flash.sh flash --persist   also turn on SmartEEPROM, so VIA key changes
#                                survive unplugging (rewrites a chip config page)
#   ./flash.sh restore FILE      flash a saved backup
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

mdloader=.build/mdloader/build/mdloader
app_start=0x4000
# The top 16 KB of flash belongs to SmartEEPROM when that is on. Reading it crashes
# mdloader's helper on the chip, so stop at 0x3C000.
app_size=0x38000

die() { echo "$*" >&2; exit 1; }
usage() { sed -n '2,7s/^# \{0,1\}//p' "$0"; exit 2; }

# Firmware must start with a stack pointer in RAM and an entry point in flash.
check_image() {
  local size sp entry
  size=$(stat -c %s "$1")
  (( size >= 8 && size <= app_size )) || die "$1 has an unexpected size ($size bytes)"
  read -r sp entry < <(od -An -tu4 -N8 "$1")
  (( sp > 0x20000000 && sp <= 0x20020000 && entry >= app_start && entry < 0x40000 )) || die "$1 does not look like CTRL firmware"
}

prepare() {
  [[ -x $mdloader ]] || die "Run ./build.sh first"
  # mdloader takes the first serial device it finds, so there must be no other.
  compgen -G '/dev/ttyACM*' >/dev/null && die "Unplug other serial devices first: $(echo /dev/ttyACM*)"
  return 0
}

confirm() {
  local answer
  echo "$1"
  read -rp "Type FLASH to continue: " answer
  [[ $answer == FLASH ]] || die "Nothing was changed"
}

bootloader_hint() {
  echo "Now press the reset button (pinhole underneath), or hold Fn+B for a second and let go."
}

case ${1:-} in
backup)
  prepare
  mkdir -p backups
  file=backups/ctrl-$(date +%Y%m%d-%H%M%S).bin
  bootloader_hint
  # Without --ignore-eep, mdloader rewrites the chip's config page even on a read.
  # Read twice and compare, because this file is the only way back.
  for copy in "$file" "$file.second"; do
    "$mdloader" --first --ignore-eep --upload "$copy" --addr "$app_start" --size "$app_size"
    [[ -f $copy ]] || die "No backup was written. Unplug the keyboard and plug it back in before trying again."
  done
  cmp "$file" "$file.second" || die "The two reads differ, so do not trust $file"
  rm "$file.second"
  (( $(stat -c %s "$file") == app_size )) || die "The backup is incomplete: $file"
  check_image "$file"
  sha256sum "$file" | tee "$file.sha256"
  echo "Backup saved. Unplug the keyboard and plug it back in to use it again."
  ;;
flash)
  prepare
  hex=out/drop-ctrl-via.hex
  [[ -f $hex ]] || die "Run ./build.sh first"
  compgen -G 'backups/*.bin.sha256' >/dev/null || die "Run ./flash.sh backup first"
  sha256sum --quiet -c backups/*.bin.sha256 || die "A backup is damaged"
  options=(--ignore-eep)
  case ${2:-} in
  --persist) options=() ;;
  "") ;;
  *) usage ;;
  esac
  confirm "This replaces the keyboard's firmware with $hex."
  bootloader_hint
  "$mdloader" --first "${options[@]}" --download "$hex" --restart
  ;;
restore)
  [[ -f ${2:-} ]] || usage
  prepare
  check_image "$2"
  confirm "This replaces the keyboard's firmware with $2."
  bootloader_hint
  "$mdloader" --first --ignore-eep --download "$2" --restart
  ;;
*) usage ;;
esac
