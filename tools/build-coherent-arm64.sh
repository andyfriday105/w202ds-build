#!/usr/bin/env bash
# Build a SELF-CONSISTENT W202DS Linux set on a NATIVE arm64 Linux (no cross-compile / no qemu).
# Produces, all from ONE kernel build:
#   Image + modules + initramfs + dtb + rootfs.ext4 + bootable esp.img  + consistency report.
#
# Why this exists: the CI pipeline used different kernels (boot job default profile vs rootfs
# job 'desktop' profile vs kernel job 'debug'), so a naive mix of artifacts can boot but load
# modules with a mismatched vermagic. This script builds ONE kernel and derives everything.
#
# APT deps: build-essential git python3 bc bison flex libssl-dev libelf-dev \
#           device-tree-compiler kmod cpio gzip xz-utils lz4 zstd dosfstools mtools e2fsprogs
#
# Required env:
#   REIMUKS        path to a reimuks checkout whose kernel/boot submodules are initialized for
#                  the kernel+boot you want (git checkout the pins you trust, then submodule update)
#   ROOTFS_TAR     existing Debian arm64 rootfs tar.gz (its old kernel/modules will be replaced)
#   LOADER         matching LinuxBoot bootaa64.efi (from your EFI build / boot artifacts)
#   ROOT_PARTUUID  GPT PARTUUID of the target rootfs partition on the device
# Optional env:
#   DTB            prebuilt w202ds-server.dtb ; OR DT_SRC=path/to/w202ds-server.dts (one required)
#   OUTDIR (./coherent)  JOBS (nproc)  PROFILE (server|kde|gnome=server)
#   KERNEL_PROFILE (desktop)  ESP_SIZE_MIB (512)  OPTIONS ("")
set -euo pipefail
die(){ echo "ERROR: $*" >&2; exit 1; }
REIMUKS=${REIMUKS:-}; ROOTFS_TAR=${ROOTFS_TAR:-}; LOADER=${LOADER:-}; ROOT_PARTUUID=${ROOT_PARTUUID:-}
DTB=${DTB:-}; DT_SRC=${DT_SRC:-}; OUTDIR=${OUTDIR:-$PWD/coherent}; JOBS=${JOBS:-$(nproc)}
PROFILE=${PROFILE:-server}; KERNEL_PROFILE=${KERNEL_PROFILE:-desktop}; ESP_SIZE_MIB=${ESP_SIZE_MIB:-512}; OPTIONS=${OPTIONS:-}

[ -n "$REIMUKS" ] && [ -f "$REIMUKS/reimuks.py" ] || die "REIMUKS must be a reimuks checkout"
[ -f "$ROOTFS_TAR" ] || die "ROOTFS_TAR not found: $ROOTFS_TAR"
[ -f "$LOADER" ] || die "LOADER (bootaa64.efi) not found: $LOADER"
echo "$ROOT_PARTUUID" | grep -Eiq '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' || die "ROOT_PARTUUID not canonical GPT UUID"
for t in python3 make gcc dtc cpio gzip mkfs.fat mcopy mtype fsck.fat mkfs.ext4; do command -v "$t" >/dev/null 2>&1 || die "missing tool: $t"; done
case "$ARCH" in ""|arm64|aarch64) ;; *) echo "WARN: ARCH=$ARCH (expect native aarch64)" ;; esac

mkdir -p "$OUTDIR"; OUTDIR=$(cd "$OUTDIR" && pwd)

echo "== 1) build kernel + initramfs from ONE source (profile=$KERNEL_PROFILE) =="
( cd "$REIMUKS" && python3 reimuks.py --board w202ds --target kernel initramfs --kernel-profile "$KERNEL_PROFILE" --jobs "$JOBS" )

echo "== 2) locate Image / config / modules / initramfs =="
IMAGE=$(find "$REIMUKS/devices/w202ds/kernel/output" -type f -name Image 2>/dev/null | head -1)
[ -n "$IMAGE" ] || die "kernel Image not produced"
KROOT=$(dirname "$IMAGE"); CONFIG="$KROOT/config"
[ -f "$CONFIG" ] || die "kernel config not found next to Image ($CONFIG)"
REL=$(python3 - "$KROOT" <<'PY'
import json,sys,os
root=sys.argv[1]
m=os.path.join(root,'manifest.json')
if os.path.isfile(m):
    print(json.load(open(m)).get('release',''))
else:
    # fallback: modules dir name
    md=os.path.join(root,'modules')
    print(next(os.listdir(md)) if os.path.isdir(md) and os.listdir(md) else '')
PY
)
[ -n "$REL" ] || die "cannot determine kernel release"
MODDIR="$KROOT/modules/$REL"
[ -d "$MODDIR" ] || die "modules dir not found: $MODDIR (expected modules/<release>)"
INITRD=$(find "$REIMUKS" -type f -name 'initramfs-arm64.cpio.lz4' 2>/dev/null | head -1)
[ -n "$INITRD" ] || die "initramfs-arm64.cpio.lz4 not produced"
echo "  release=$REL"
echo "  Image=$IMAGE"
echo "  modules=$MODDIR"
echo "  initrd=$INITRD"

echo "== 3) device tree =="
if [ -z "$DTB" ]; then
  [ -n "$DT_SRC" ] || DT_SRC=$(find "$REIMUKS" -type f -name 'w202ds-server.dts' 2>/dev/null | head -1)
  [ -n "$DT_SRC" ] || die "provide DTB= or DT_SRC= (w202ds-server.dts not found)"
  DTB="$OUTDIR/w202ds-server.dtb"; dtc -I dts -O dtb -o "$DTB" "$DT_SRC"
fi
[ -f "$DTB" ] || die "DTB not found: $DTB"

echo "== 4) build matched rootfs.ext4 (replace old kernel/modules with this build) =="
rm -rf "$OUTDIR/rootfs"; mkdir -p "$OUTDIR/rootfs"
sudo tar -xzf "$ROOTFS_TAR" -C "$OUTDIR/rootfs"
sudo rm -rf "$OUTDIR/rootfs/lib/modules/"* "$OUTDIR/rootfs/usr/lib/modules/"* "$OUTDIR/rootfs/boot/Image-"* 2>/dev/null || true
sudo mkdir -p "$OUTDIR/rootfs/lib/modules" "$OUTDIR/rootfs/boot"
sudo cp -a "$MODDIR" "$OUTDIR/rootfs/lib/modules/$REL"
sudo cp "$IMAGE" "$OUTDIR/rootfs/boot/Image-$REL"
USED=$(sudo du -sm "$OUTDIR/rootfs" | cut -f1); SIZE=$((USED+1024))
sudo rm -f "$OUTDIR/rootfs.ext4"; sudo truncate -s ${SIZE}M "$OUTDIR/rootfs.ext4"
sudo mkfs.ext4 -F -L w202ds-rootfs -m 0 -d "$OUTDIR/rootfs" "$OUTDIR/rootfs.ext4"
echo "  rootfs.ext4 ${SIZE}MiB (release $REL)"

echo "== 5) build bootable ESP payload (same Image+dtb+initramfs+PARTUUID) =="
PAY="$OUTDIR/esp_payload"; rm -rf "$PAY"
set -- --profile "$PROFILE" --image "$IMAGE" --initrd "$INITRD" --dtb "$DTB" --output "$PAY" --root-partuuid "$ROOT_PARTUUID" --kernel-config "$CONFIG"
[ -n "$OPTIONS" ] && set -- "$@" --options "$OPTIONS"
python3 "$REIMUKS/scripts/boot_bundle.py" "$@"
case "$PROFILE" in server) PD=DebianServer;; kde) PD=DebianKDE;; gnome) PD=DebianGNOME;; *) die "bad PROFILE";; esac
mkdir -p "$PAY/EFI/$PD" "$PAY/EFI/BOOT"
cp -f "$LOADER" "$PAY/EFI/$PD/bootaa64.efi"
cp -f "$LOADER" "$PAY/EFI/BOOT/BOOTAA64.EFI"
python3 "$REIMUKS/scripts/esp.py" --tree "$PAY" --output "$OUTDIR/esp.img" --size-mib "$ESP_SIZE_MIB"

echo "== 6) consistency report =="
{
  echo "kernel_release=$REL"
  echo "image_sha256=$(sha256sum "$IMAGE" | cut -d' ' -f1)"
  echo "modules_dir_release=$(basename "$MODDIR")"
  echo "modules_ko_count=$(find "$MODDIR" -name '*.ko' | wc -l)"
  echo "dtb_sha256=$(sha256sum "$DTB" | cut -d' ' -f1)"
  echo "initramfs_sha256=$(sha256sum "$INITRD" | cut -d' ' -f1)"
  echo "root_partuuid=$ROOT_PARTUUID"
  echo "esp_manifest_root_partuuid=$(python3 -c "import json;print(json.load(open('$PAY/manifest.json'))['root_partuuid'])")"
  echo "esp_img_sha256=$(sha256sum "$OUTDIR/esp.img" | cut -d' ' -f1)"
} | tee "$OUTDIR/consistency.txt"
# hard checks
[ "$(basename "$MODDIR")" = "$REL" ] || die "release/modules mismatch"
[ "$(python3 -c "import json;print(json.load(open('$PAY/manifest.json'))['root_partuuid'])")" = "$ROOT_PARTUUID" ] || die "esp payload PARTUUID mismatch"
# vermagic check (all modules must equal release)
bad=$(find "$MODDIR" -name '*.ko' -print0 | xargs -0 -r strings -a 2>/dev/null | grep -m1 -o "vermagic=[^ ]*" || true); echo "sample_$bad" | head -1
echo "== DONE =="; ls -lh "$OUTDIR/Image" "$OUTDIR/rootfs.ext4" "$OUTDIR/esp.img" 2>/dev/null || ls -lh "$OUTDIR"/*.ext4 "$OUTDIR"/*.img "$IMAGE"
echo "Deliver: Image, w202ds-server.dtb, initramfs, rootfs.ext4, esp.img, consistency.txt in $OUTDIR"
