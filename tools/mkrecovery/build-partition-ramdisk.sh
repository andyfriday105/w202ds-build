#!/usr/bin/env bash
# Build a minimal ARM64 "partitioning" recovery ramdisk and package it with a kernel Image into boot.img
# for `fastboot boot` (RAM only, does not write eMMC).
# Ramdisk includes: busybox-static sh, sgdisk/parted, mkfs.fat, mkfs.ext4, blkid, kmod.
# Console: USB CDC-ACM serial gadget (Win10 sees a COM port) + tty0.
# HOST needs: debootstrap, qemu-user-static (binfmt), cpio, gzip, and mkbootimg OR abootimg.
# Usage: KERNEL=path/to/Image OUT=w202ds-partition-boot.img bash build-partition-ramdisk.sh
set -euo pipefail
KERNEL=${KERNEL:-Image}; OUT=${OUT:-w202ds-partition-boot.img}; WORK=${WORK:-$PWD/recovery-work}; REL=${REL:-trixie}
[ -f "$KERNEL" ] || { echo "ERROR: KERNEL image not found: $KERNEL"; exit 1; }
rm -rf "$WORK"; mkdir -p "$WORK/root"
sudo debootstrap --arch=arm64 --foreign --variant=minbase "$REL" "$WORK/root" http://deb.debian.org/debian
sudo cp /usr/bin/qemu-aarch64-static "$WORK/root/usr/bin/" 2>/dev/null || true
sudo chroot "$WORK/root" /debootstrap/debootstrap --second-stage
sudo chroot "$WORK/root" bash -c "echo 'deb http://deb.debian.org/debian $REL main' >/etc/apt/sources.list && apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends gdisk parted e2fsprogs dosfstools util-linux busybox-static kmod"
sudo tee "$WORK/root/init" >/dev/null <<'INIT'
#!/bin/sh
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
mount -t proc proc /proc 2>/dev/null || true
mount -t sysfs sys /sys 2>/dev/null || true
mount -t devtmpfs dev /dev 2>/dev/null || true
modprobe libcomposite 2>/dev/null || true
G=/sys/kernel/config/usb_gadget/g1
if [ -d /sys/kernel/config ]; then
  mkdir -p "$G" 2>/dev/null || true
  echo 0x1d6b > "$G/idVendor" 2>/dev/null || true
  echo 0x0104 > "$G/idProduct" 2>/dev/null || true
  echo 0x0200 > "$G/bcdUSB" 2>/dev/null || true
  mkdir -p "$G/strings/0x409" 2>/dev/null || true
  echo w202ds > "$G/strings/0x409/serialnumber" 2>/dev/null || true
  echo w202ds > "$G/strings/0x409/manufacturer" 2>/dev/null || true
  echo partition > "$G/strings/0x409/product" 2>/dev/null || true
  mkdir -p "$G/configs/c.1/strings/0x409" 2>/dev/null || true
  echo cfg > "$G/configs/c.1/strings/0x409/configuration" 2>/dev/null || true
  mkdir -p "$G/functions/acm.usb0" 2>/dev/null || true
  ln -s "$G/functions/acm.usb0" "$G/configs/c.1/" 2>/dev/null || true
  UDC=$(ls /sys/class/udc 2>/dev/null | head -1)
  [ -n "$UDC" ] && echo "$UDC" > "$G/UDC" 2>/dev/null || true
fi
i=0; while [ ! -c /dev/ttyGS0 ] && [ $i -lt 25 ]; do sleep 0.2; i=$((i+1)); done
echo "== W202DS partition recovery =="
echo "USB serial / COM console; also on tty0."
echo "disk check: ls -l /dev/block/by-name/ ; tools: sgdisk parted mkfs.fat mkfs.ext4 blkid"
if [ -c /dev/ttyGS0 ]; then
  setsid sh -c 'exec sh </dev/ttyGS0 >/dev/ttyGS0 2>&1' &
fi
exec sh -c 'exec sh </dev/console >/dev/console 2>&1'
INIT
sudo chmod +x "$WORK/root/init"
sudo rm -f "$WORK/root/usr/bin/qemu-aarch64-static" 2>/dev/null || true
sudo rm -rf "$WORK/root/debootstrap" 2>/dev/null || true
( cd "$WORK/root" && sudo find . | cpio -o -H newc --owner 0:0 2>/dev/null | gzip -9 ) > "$WORK/ramdisk.cpio.gz"
CMDLINE="console=tty0 console=ttyGS0,115200"
if command -v mkbootimg >/dev/null 2>&1; then
  mkbootimg --kernel "$KERNEL" --ramdisk "$WORK/ramdisk.cpio.gz" --cmdline "$CMDLINE" -o "$OUT"
elif command -v abootimg >/dev/null 2>&1; then
  abootimg --create "$OUT" -k "$KERNEL" -r "$WORK/ramdisk.cpio.gz" -c "cmdline=$CMDLINE"
else
  echo "WARN: mkbootimg/abootimg not found. ramdisk: $WORK/ramdisk.cpio.gz kernel: $KERNEL"; exit 1
fi
echo "built $OUT"; ls -lh "$OUT"
