#!/usr/bin/env sh
# W202DS fastboot flash helper (partition-image bundle). Does NOT assume a GPT layout:
# images are partition payloads; set the target partition *labels* for your device.
set -eu
IMAGES=${IMAGES:-./images}
BOOT_LABEL=${BOOT_LABEL:-boot_b}
ROOTFS_LABEL=${ROOTFS_LABEL:-userdata}
echo "== W202DS flash helper =="
echo "boot  -> $BOOT_LABEL  ($IMAGES/uboot-b-uefi.img)"
echo "rootfs-> $ROOTFS_LABEL ($IMAGES/rootfs.ext4)"
command -v fastboot >/dev/null || { echo "fastboot not found"; exit 1; }
ls -l "$IMAGES" || true
fastboot flash "$BOOT_LABEL"   "$IMAGES/uboot-b-uefi.img"
fastboot flash "$ROOTFS_LABEL" "$IMAGES/rootfs.ext4"
# Adjust for your layout: other images (w202ds.fd / ramboot.img / initramfs) may map to other by-name partitions.
fastboot reboot || true
