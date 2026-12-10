#!/usr/bin/env bash
# Build a minimal ARM64 "partitioning" recovery ramdisk (debootstrap minbase + sgdisk/parted/e2fsprogs/dosfstools/util-linux)
# and wrap it with a kernel Image into boot.img for `fastboot boot`.
# HOST needs: debootstrap, qemu-user-static (binfmt), cpio, gzip, and mkbootimg (android) or abootimg.
# EXPERIMENTAL: `fastboot boot` support and boot header format vary by device; verify on your unit.
# Usage: KERNEL=path/to/Image OUT=boot.img bash build-partition-ramdisk.sh
set -euo pipefail
KERNEL=${KERNEL:-Image}; OUT=${OUT:-boot.img}; WORK=${WORK:-$PWD/recovery-work}; REL=${REL:-trixie}
rm -rf "$WORK"; mkdir -p "$WORK/root"
sudo debootstrap --arch=arm64 --foreign --variant=minbase "$REL" "$WORK/root" http://deb.debian.org/debian
sudo cp /usr/bin/qemu-aarch64-static "$WORK/root/usr/bin/" 2>/dev/null || true
sudo chroot "$WORK/root" /debootstrap/debootstrap --second-stage
sudo chroot "$WORK/root" bash -c "echo 'deb http://deb.debian.org/debian $REL main' >/etc/apt/sources.list && apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends gdisk parted e2fsprogs dosfstools util-linux busybox-static kmod"
sudo tee "$WORK/root/init" >/dev/null <<'INIT'
#!/bin/sh
mount -t proc proc /proc; mount -t sysfs sys /sys; mount -t devtmpfs dev /dev 2>/dev/null || true
echo "== W202DS partition recovery =="
echo "disk: /dev/block/sda (verify) ; tools: sgdisk parted mkfs.fat mkfs.ext4 blkid"
exec sh -c 'exec sh </dev/console >/dev/console 2>&1'
INIT
sudo chmod +x "$WORK/root/init"
sudo rm -f "$WORK/root/usr/bin/qemu-aarch64-static" "$WORK/root/debootstrap/debootstrap" 2>/dev/null || true
( cd "$WORK/root" && sudo find . | cpio -o -H newc --owner 0:0 2>/dev/null | gzip -9 ) > "$WORK/ramdisk.cpio.gz"
if command -v mkbootimg >/dev/null 2>&1; then
  mkbootimg --kernel "$KERNEL" --ramdisk "$WORK/ramdisk.cpio.gz" --cmdline "console=tty0" -o "$OUT"
  echo "built $OUT"
else
  echo "WARN: mkbootimg not found. ramdisk ready: $WORK/ramdisk.cpio.gz (kernel: $KERNEL)."
  echo "Package manually into an Android boot image, e.g.: abootimg --create $OUT -k $KERNEL -r $WORK/ramdisk.cpio.gz"
  exit 1
fi
