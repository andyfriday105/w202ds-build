#!/usr/bin/env sh
# W202DS fastboot flash helper (partition-image bundle) — SAFE版：
# 打印 镜像->分区 映射、校验、二次确认、失败回滚提示。按需修改目标 by-name 标签。
# 用法:
#   IMAGES=./images BOOT_LABEL=boot_b ROOTFS_LABEL=userdata sh flash_w202ds.sh --dry-run   # 只预览
#   ... sh flash_w202ds.sh          # 交互确认后刷写
#   ... sh flash_w202ds.sh -y       # 免交互（脚本/批量）
#   EXTRA="rootfs_a:rootfs.ext4 dtb:something.img" sh flash_w202ds.sh  # 额外映射(label:文件)
set -eu
IMAGES=${IMAGES:-./images}
BOOT_LABEL=${BOOT_LABEL:-boot_b}
ROOTFS_LABEL=${ROOTFS_LABEL:-userdata}
EXTRA=${EXTRA:-}
DRY=0; ASSUME=0
for a in "$@"; do case "$a" in
  --dry-run) DRY=1;; -y|--yes) ASSUME=1;; -h|--help) sed -n '2,12p' "$0"; exit 0;;
  *) echo "unknown arg: $a" >&2; exit 2;; esac; done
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

log "-- integrity (SHA256SUMS.txt)"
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
  log "-- ALL FLASHES OK. Reboot with: fastboot reboot"
  log "   A/B 设备：请勿刷 boot_a，保留 A 槽作兜底。"
  log "   首次验证建议先只刷 boot_b + rootfs，确认能起再动其它分区。"
else
  log ""
  log "!! FLASH FAILED — 回滚建议："
  log "   1) 不要反复重启进入可能损坏的目标槽；"
  log "   2) A/B 设备从 A 槽启动兜底（勿刷 boot_a）；"
  log "   3) 回刷整机原厂 boot/rootfs（官方固件）；或"
  log "   4) 进 EDL(Unisoc BootROM) 用 spd_dump/ResearchDownload 恢复（见 tools/ 里脚本/说明）。"
  exit 1
fi
