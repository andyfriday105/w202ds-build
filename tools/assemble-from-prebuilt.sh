#!/usr/bin/env bash
# Assemble a coherent W202DS set from PREBUILT kernel-side artifacts
# (e.g. the public 'build-kernel-side' workflow output) + your rootfs + loader + real PARTUUID.
# NO kernel compile here. Produces rootfs.ext4 + bootable esp.img + consistency report.
#
# PREBUILT_DIR must contain: Image, config, modules-<release>.tar.gz,
#                            initramfs-arm64.cpio.lz4, w202ds-server.dtb
# Required env: PREBUILT_DIR ROOTFS_TAR LOADER ROOT_PARTUUID REIMUKS
#   REIMUKS = a reimuks checkout (only needs scripts/boot_bundle.py + scripts/esp.py; no build)
# Optional: DTB PROFILE(server) ESP_SIZE_MIB(512) OUTDIR(./coherent) OPTIONS("")
set -euo pipefail
die(){ echo "ERROR: $*" >&2; exit 1; }
PREBUILT_DIR=${PREBUILT_DIR:-}; ROOTFS_TAR=${ROOTFS_TAR:-}; LOADER=${LOADER:-}; ROOT_PARTUUID=${ROOT_PARTUUID:-}
REIMUKS=${REIMUKS:-}; DTB=${DTB:-}; PROFILE=${PROFILE:-server}; ESP_SIZE_MIB=${ESP_SIZE_MIB:-512}; OUTDIR=${OUTDIR:-$PWD/coherent}; OPTIONS=${OPTIONS:-}
[ -d "$PREBUILT_DIR" ] || die "PREBUILT_DIR not found"
[ -f "$ROOTFS_TAR" ] || die "ROOTFS_TAR not found"
[ -f "$LOADER" ] || die "LOADER not found"
[ -f "$REIMUKS/scripts/boot_bundle.py" ] || die "REIMUKS checkout with scripts/boot_bundle.py required"
echo "$ROOT_PARTUUID" | grep -Eiq '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' || die "ROOT_PARTUUID not canonical GPT UUID"
for t in python3 dtc mkfs.fat mcopy mtype fsck.fat mkfs.ext4 tar; do command -v "$t" >/dev/null 2>&1 || die "missing tool: $t"; done

IMAGE="$PREBUILT_DIR/Image"; CONFIG="$PREBUILT_DIR/config"; INITRD="$PREBUILT_DIR/initramfs-arm64.cpio.lz4"
MODTGZ=$(ls "$PREBUILT_DIR"/modules-*.tar.gz 2>/dev/null | head -1 || true)
[ -z "$DTB" ] && DTB="$PREBUILT_DIR/w202ds-server.dtb"
[ -f "$IMAGE" ] || die "no Image in PREBUILT_DIR"
[ -n "$MODTGZ" ] || die "no modules-*.tar.gz in PREBUILT_DIR"
[ -f "$INITRD" ] || die "no initramfs in PREBUILT_DIR"
[ -f "$DTB" ] || die "no dtb (set DTB=)"
REL=$(basename "$MODTGZ"); REL=${REL#modules-}; REL=${REL%.tar.gz}
mkdir -p "$OUTDIR"; OUTDIR=$(cd "$OUTDIR" && pwd)
echo "release=$REL profile=$PROFILE partuuid=$ROOT_PARTUUID"

echo "== rootfs.ext4 (embed matched modules + Image-$REL) =="
rm -rf "$OUTDIR/rootfs" "$OUTDIR/kmods"; mkdir -p "$OUTDIR/rootfs" "$OUTDIR/kmods"
sudo tar -xzf "$ROOTFS_TAR" -C "$OUTDIR/rootfs"
tar -xzf "$MODTGZ" -C "$OUTDIR/kmods"; MODDIR="$OUTDIR/kmods/$REL"
[ -d "$MODDIR" ] || die "modules tar does not contain $REL"
sudo rm -rf "$OUTDIR/rootfs/lib/modules/"* "$OUTDIR/rootfs/usr/lib/modules/"* "$OUTDIR/rootfs/boot/Image-"* 2>/dev/null || true
sudo mkdir -p "$OUTDIR/rootfs/lib/modules" "$OUTDIR/rootfs/boot"
sudo cp -a "$MODDIR" "$OUTDIR/rootfs/lib/modules/$REL"
sudo cp "$IMAGE" "$OUTDIR/rootfs/boot/Image-$REL"
USED=$(sudo du -sm "$OUTDIR/rootfs" | cut -f1); SIZE=$((USED+1024))
sudo rm -f "$OUTDIR/rootfs.ext4"; sudo truncate -s ${SIZE}M "$OUTDIR/rootfs.ext4"
sudo mkfs.ext4 -F -L w202ds-rootfs -m 0 -d "$OUTDIR/rootfs" "$OUTDIR/rootfs.ext4"
echo "  rootfs.ext4 ${SIZE}MiB"

echo "== bootable esp.img (same Image+dtb+initramfs+PARTUUID) =="
PAY="$OUTDIR/esp_payload"; rm -rf "$PAY"
set -- --profile "$PROFILE" --image "$IMAGE" --initrd "$INITRD" --dtb "$DTB" --output "$PAY" --root-partuuid "$ROOT_PARTUUID"
[ -f "$CONFIG" ] && set -- "$@" --kernel-config "$CONFIG"
[ -n "$OPTIONS" ] && set -- "$@" --options "$OPTIONS"
python3 "$REIMUKS/scripts/boot_bundle.py" "$@"
case "$PROFILE" in server) PD=DebianServer;; kde) PD=DebianKDE;; gnome) PD=DebianGNOME;; *) die "bad PROFILE";; esac
mkdir -p "$PAY/EFI/$PD" "$PAY/EFI/BOOT"
cp -f "$LOADER" "$PAY/EFI/$PD/bootaa64.efi"
cp -f "$LOADER" "$PAY/EFI/BOOT/BOOTAA64.EFI"
python3 "$REIMUKS/scripts/esp.py" --tree "$PAY" --output "$OUTDIR/esp.img" --size-mib "$ESP_SIZE_MIB"

echo "== consistency report =="
{ echo "kernel_release=$REL"; echo "image_sha256=$(sha256sum "$IMAGE" | cut -d' ' -f1)"
  echo "modules_dir=$REL"; echo "modules_ko=$(find "$MODDIR" -name '*.ko' | wc -l)"
  echo "dtb_sha256=$(sha256sum "$DTB" | cut -d' ' -f1)"
  echo "initramfs_sha256=$(sha256sum "$INITRD" | cut -d' ' -f1)"
  echo "root_partuuid=$ROOT_PARTUUID"
  echo "esp_manifest_root_partuuid=$(python3 -c "import json;print(json.load(open('$PAY/manifest.json'))['root_partuuid'])")"
  echo "esp_img_sha256=$(sha256sum "$OUTDIR/esp.img" | cut -d' ' -f1)"; } | tee "$OUTDIR/consistency.txt"
[ "$(python3 -c "import json;print(json.load(open('$PAY/manifest.json'))['root_partuuid'])")" = "$ROOT_PARTUUID" ] || die "PARTUUID mismatch in esp payload"
echo "== DONE =="; ls -lh "$OUTDIR/rootfs.ext4" "$OUTDIR/esp.img"
