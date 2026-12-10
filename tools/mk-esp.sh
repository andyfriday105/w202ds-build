#!/usr/bin/env sh
# Build a BOOTABLE ESP image (FAT32 esp.img) for W202DS.
# Runs on Linux (arm64 or x86_64) - architecture independent; needs only userspace tools.
#
# It does the ORIGINAL-PROJECT steps:
#   1) scripts/boot_bundle.py  -> ESP payload with real root PARTUUID (Image+initramfs+dtb+linuxboot.conf)
#   2) add the matching LinuxBoot EFI loader (bootaa64.efi) into EFI/<Profile>/
#   3) scripts/esp.py          -> FAT32 esp.img (mkfs.fat + mcopy + fsck.fat + readback verify)
#
# Requirements: python3, dosfstools (mkfs.fat/fsck.fat), mtools (mcopy/mtype)
#
# Inputs (environment variables):
#   REIMUKS        path to a reimuks checkout (must contain scripts/boot_bundle.py and scripts/esp.py) [required]
#   IMAGE          kernel Image file                                   [required]
#   INITRD         initramfs .cpio.lz4 file                           [required]
#   DTB            w202ds-server.dtb file                             [required]
#   LOADER         bootaa64.efi built for the SAME build             [required]
#   ROOT_PARTUUID  GPT PARTUUID of the target rootfs partition        [required]
#   PROFILE        server|kde|gnome (default server)
#   ESP_SIZE_MIB   FAT32 image capacity in MiB (default 512)
#   OUT            output esp.img path (default ./esp.img)
#   OPTIONS        extra kernel boot options (optional)
#   LEGACY         1 => emit legacy combined boot.img format (optional)
#   HOST_ESP_TOOLS optional dir with host mkfs.fat/mcopy/mtype/fsck.fat (prepended to PATH)
#   KEEP           1 => keep the temporary ESP payload dir for inspection
#
# Example:
#   REIMUKS=./reimuks IMAGE=Image INITRD=initramfs-arm64.cpio.lz4 \
#   DTB=w202ds-server.dtb LOADER=ESP/EFI/DebianServer/bootaa64.efi \
#   ROOT_PARTUUID=12345678-1234-1234-1234-123456789abc sh tools/mk-esp.sh
set -eu

REIMUKS=${REIMUKS:-}; IMAGE=${IMAGE:-}; INITRD=${INITRD:-}; DTB=${DTB:-}; LOADER=${LOADER:-}
ROOT_PARTUUID=${ROOT_PARTUUID:-}; PROFILE=${PROFILE:-server}; ESP_SIZE_MIB=${ESP_SIZE_MIB:-512}
OUT=${OUT:-./esp.img}; OPTIONS=${OPTIONS:-}; LEGACY=${LEGACY:-}; HOST_ESP_TOOLS=${HOST_ESP_TOOLS:-}; KEEP=${KEEP:-}

die(){ echo "ERROR: $*" >&2; exit 1; }
for v in REIMUKS IMAGE INITRD DTB LOADER ROOT_PARTUUID; do
  eval "val=\$$v"; [ -n "$val" ] || die "missing env $v"
done
[ -f "$IMAGE" ]  || die "IMAGE not found: $IMAGE"
[ -f "$INITRD" ] || die "INITRD not found: $INITRD"
[ -f "$DTB" ]    || die "DTB not found: $DTB"
[ -f "$LOADER" ] || die "LOADER not found: $LOADER"
[ -f "$REIMUKS/scripts/boot_bundle.py" ] || die "boot_bundle.py not found under REIMUKS"
[ -f "$REIMUKS/scripts/esp.py" ] || die "esp.py not found under REIMUKS"
echo "$ROOT_PARTUUID" | grep -Eiq '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' || die "ROOT_PARTUUID not a canonical GPT UUID: $ROOT_PARTUUID"
for t in python3 mkfs.fat mcopy mtype fsck.fat; do command -v "$t" >/dev/null 2>&1 || die "missing tool: $t"; done

case "$PROFILE" in
  server) PD=DebianServer;; kde) PD=DebianKDE;; gnome) PD=DebianGNOME;;
  *) die "PROFILE must be server|kde|gnome";;
esac

WORK=$(mktemp -d "${TMPDIR:-/tmp}/mk-esp.XXXXXX")
PAYLOAD="$WORK/esp_payload"
trap '[ "${KEEP:-0}" = 1 ] || rm -rf "$WORK"' EXIT

echo "== 1) boot_bundle: profile=$PROFILE root_partuuid=$ROOT_PARTUUID =="
set -- --profile "$PROFILE" --image "$IMAGE" --initrd "$INITRD" --dtb "$DTB" \
       --output "$PAYLOAD" --root-partuuid "$ROOT_PARTUUID"
[ -n "$OPTIONS" ] && set -- "$@" --options "$OPTIONS"
[ "$LEGACY" = "1" ] && set -- "$@" --legacy
python3 "$REIMUKS/scripts/boot_bundle.py" "$@"

echo "== 2) add LinuxBoot EFI loader -> EFI/$PD/bootaa64.efi =="
mkdir -p "$PAYLOAD/EFI/$PD"
cp -f "$LOADER" "$PAYLOAD/EFI/$PD/bootaa64.efi"
# also provide default fallback path
mkdir -p "$PAYLOAD/EFI/BOOT"
cp -f "$LOADER" "$PAYLOAD/EFI/BOOT/BOOTAA64.EFI"

echo "== 2b) payload tree =="
find "$PAYLOAD" -type f | sort

echo "== 3) esp.py: FAT32 esp.img (${ESP_SIZE_MIB} MiB) =="
rm -f "$OUT"
if [ -n "$HOST_ESP_TOOLS" ]; then
  python3 "$REIMUKS/scripts/esp.py" --tree "$PAYLOAD" --output "$OUT" --size-mib "$ESP_SIZE_MIB" --tools "$HOST_ESP_TOOLS"
else
  python3 "$REIMUKS/scripts/esp.py" --tree "$PAYLOAD" --output "$OUT" --size-mib "$ESP_SIZE_MIB"
fi

echo "== done =="
ls -lh "$OUT"
sha256sum "$OUT" || true
echo "Flash to your ESP(FAT32) partition, e.g.: fastboot flash <esp_label> $OUT   (or dd)"
