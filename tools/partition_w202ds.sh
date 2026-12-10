#!/usr/bin/env sh
# W202DS eMMC repartition helper.
# Run INSIDE an arm64 Linux/recovery that has: sgdisk, blkid, mkfs.fat, mkfs.ext4, partprobe.
# It shrinks 'userdata', then adds ESP (FAT32, ef00) and Linux rootfs (8300) in the freed tail.
# DATA LOSS: recreates userdata (wipe). Back up first. Verify disk name via /dev/block/by-name.
#
# Usage (dry-run first):
#   DISK=/dev/block/sda ANDROID_GIB=40 LINUX_GIB=64 ESP_MIB=512 sh partition_w202ds.sh --dry-run
#   DISK=/dev/block/sda ANDROID_GIB=40 LINUX_GIB=64 ESP_MIB=512 sh partition_w202ds.sh   # type YES
set -eu
DISK=${DISK:-/dev/block/sda}
LINUX_GIB=${LINUX_GIB:-64}
ESP_MIB=${ESP_MIB:-512}
ANDROID_GIB=${ANDROID_GIB:-}
DRY=0; YES=0
for a in "$@"; do case "$a" in
  --dry-run) DRY=1;; -y|--yes) YES=1;; *) echo "Unknown arg: $a"; exit 2;; esac; done
command -v sgdisk >/dev/null 2>&1 || { echo "ERROR: sgdisk not found"; exit 1; }
command -v blkid  >/dev/null 2>&1 || { echo "ERROR: blkid not found"; exit 1; }
[ -b "$DISK" ] || { echo "ERROR: not a block device: $DISK"; exit 1; }

UD=$(blkid -t PARTLABEL=userdata -o device 2>/dev/null | head -1 || true)
[ -n "$UD" ] || { echo "ERROR: userdata partition not found on $DISK"; exit 1; }
NUM=${UD##*[!0-9]}
INFO=$(sgdisk -i "$NUM" "$DISK")
START=$(printf '%s\n' "$INFO" | awk -F': *' '/First sector/{print $2}')
TYPE=$(printf '%s\n' "$INFO" | awk -F': *' '/Partition GUID code/{print $2}' | awk '{print $1}')
[ -n "$START" ] && [ -n "$TYPE" ] || { echo "ERROR: cannot parse sgdisk -i $NUM"; exit 1; }

echo "== current GPT =="; sgdisk -p "$DISK"
echo "userdata: dev=$UD num=$NUM start=$START type=$TYPE"
if [ -z "$ANDROID_GIB" ]; then
  echo "Need ANDROID_GIB (size to keep for Android userdata). Disk range: first=$(sgdisk -F "$DISK") last=$(sgdisk -E "$DISK")"; exit 1
fi
echo "plan: userdata -> ${ANDROID_GIB}G ; + ESP ${ESP_MIB}M (ef00) ; + linux ${LINUX_GIB}G (8300)"
if [ "$DRY" = 1 ]; then echo "-- dry-run: nothing changed."; exit 0; fi
if [ "$YES" != 1 ]; then printf 'Type YES to REPARTITION %s (DATA LOSS): ' "$DISK"; read ans; [ "$ans" = YES ] || { echo aborted; exit 1; }; fi

BK=/tmp/gpt-backup-$(date +%s).bin; sgdisk --backup="$BK" "$DISK"; echo "GPT backup: $BK"
sgdisk -d "$NUM" "$DISK"
sgdisk -n "${NUM}:${START}:+${ANDROID_GIB}G" -t "${NUM}:${TYPE}" -c "${NUM}:userdata" "$DISK"
sgdisk -n 0:0:+${ESP_MIB}M -t 0:ef00 -c 0:esp "$DISK"
sgdisk -n 0:0:+${LINUX_GIB}G -t 0:8300 -c 0:linux "$DISK"
partprobe "$DISK" 2>/dev/null || blockdev --rereadpt "$DISK" 2>/dev/null || true
sleep 1
ESPD=$(blkid -t PARTLABEL=esp   -o device 2>/dev/null | head -1 || true)
ROOTD=$(blkid -t PARTLABEL=linux -o device 2>/dev/null | head -1 || true)
[ -n "$ESPD" ]  || { echo "ERROR: esp partition node not found"; exit 1; }
[ -n "$ROOTD" ] || { echo "ERROR: linux partition node not found"; exit 1; }
mkfs.fat -F32 -n ESP "$ESPD"
mkfs.ext4 -F -L w202ds-rootfs "$ROOTD"
echo "== done =="
echo "ESP   : $ESPD"
echo "ROOTFS: $ROOTD"
echo "rootfs PARTUUID: $(blkid -s PARTUUID -o value "$ROOTD")"
echo "Set this PARTUUID as root= (DT /chosen/pj4edk2,root-partuuid or kernel cmdline)."
