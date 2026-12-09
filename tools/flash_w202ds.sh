#!/usr/bin/env sh
# W202DS fastboot flash helper (partition-image bundle) - SAFE version.
# Prints image->partition mapping, verifies SHA256, asks for confirmation,
# and prints rollback guidance on failure.
# Usage:
#   IMAGES=./images BOOT_LABEL=boot_b ROOTFS_LABEL=userdata sh flash_w202ds.sh --dry-run
#   IMAGES=./images BOOT_LABEL=boot_b ROOTFS_LABEL=userdata sh flash_w202ds.sh
#   sh flash_w202ds.sh -y            # no prompt
#   EXTRA="label:file label:file" sh flash_w202ds.sh   # extra image mappings
set -eu
IMAGES=${IMAGES:-./images}
BOOT_LABEL=${BOOT_LABEL:-boot_b}
ROOTFS_LABEL=${ROOTFS_LABEL:-userdata}
EXTRA=${EXTRA:-}
DRY=0; ASSUME=0
for a in "$@"; do case "$a" in
  --dry-run) DRY=1;; -y|--yes) ASSUME=1;; -h|--help) sed -n '2,12p' "$0"; exit 0;;
  *) echo "Unknown arg: $a" >&2; exit 2;; esac; done
log(){ printf '%s\n' "$*"; }
die(){ printf 'ERROR: %s\n' "$*" >&2; exit 1; }

[ -d "$IMAGES" ] || die "images dir not found: $IMAGES"
print_map(){ lbl=$1; f=$2; if [ -f "$f" ]; then sz=$(wc -c <"$f" | tr -d ' '); log "  $f  ->  partition [$lbl]   (${sz} bytes)"; else log "  MISSING: $f  (-> [$lbl])"; fi; }

log "== W202DS flash plan =="
print_map "$BOOT_LABEL" "$IMAGES/uboot-b-uefi.img"
print_map "$ROOTFS_LABEL" "$IMAGES/rootfs.ext4"
for pair in $EXTRA; do print_map "${pair%%:*}" "$IMAGES/${pair#*:}"; done

log "-- required image check"
[ -f "$IMAGES/uboot-b-uefi.img" ] || die "missing $IMAGES/uboot-b-uefi.img"
[ -f "$IMAGES/rootfs.ext4" ] || die "missing $IMAGES/rootfs.ext4"

log "-- integrity check (SHA256SUMS.txt)"
if [ -f SHA256SUMS.txt ]; then (sha256sum -c SHA256SUMS.txt) || die "checksum failed"; else log "  WARN: no SHA256SUMS.txt (skipped)"; fi

if [ "$DRY" = 1 ]; then log "-- dry-run: nothing flashed. Set BOOT_LABEL/ROOTFS_LABEL then run without --dry-run."; exit 0; fi

command -v fastboot >/dev/null 2>&1 || die "fastboot not found in PATH"
fastboot devices 2>/dev/null | grep -q . || die "no fastboot device (unlock bootloader? 'fastboot devices' empty)"
if [ "$ASSUME" != 1 ]; then
  printf 'Proceed to FLASH boot=[%s] rootfs=[%s]?  Type YES: ' "$BOOT_LABEL" "$ROOTFS_LABEL"; read ans
  [ "$ans" = YES ] || die "aborted by user"
fi

fail=0
doflash(){ lbl=$1; f=$2; log "-- flashing $f -> [$lbl]"; fastboot flash "$lbl" "$f" || { fail=1; return 1; }; }
doflash "$BOOT_LABEL" "$IMAGES/uboot-b-uefi.img" || true
[ "$fail" = 0 ] && { doflash "$ROOTFS_LABEL" "$IMAGES/rootfs.ext4" || true; }
for pair in $EXTRA; do [ "$fail" = 0 ] && { doflash "${pair%%:*}" "$IMAGES/${pair#*:}" || true; }; done

if [ "$fail" = 0 ]; then
  log ""
  log "-- ALL FLASHES OK. Reboot: fastboot reboot"
  log "   A/B device: do NOT flash boot_a (keep slot A fallback). First test boot_b + rootfs only."
else
  log ""
  log "!! FLASH FAILED -- rollback guidance:"
  log "   1) Do not reboot repeatedly into the possibly-bad slot;"
  log "   2) A/B device: boot from slot A as fallback (do NOT flash boot_a);"
  log "   3) Re-flash stock boot/rootfs from official firmware; OR"
  log "   4) Recover via EDL (Unisoc BootROM) using spd_dump/ResearchDownload."
  exit 1
fi
