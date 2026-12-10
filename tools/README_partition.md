# W202DS repartitioning (deployment aid, NOT part of upstream project)

Goal example: eMMC 128G -> keep some for Android userdata, add ESP 512M + Linux rootfs 64G.

## You need an arm64 Linux environment WITH partitioning tools (no TWRP)
Options:
1. `fastboot boot` a temporary recovery ramdisk (no install):
   `KERNEL=Image OUT=boot.img bash tools/mkrecovery/build-partition-ramdisk.sh`
   then from host: `fastboot boot boot.img` (needs unlocked bootloader + `fastboot boot` support).
2. Boot your own minimal arm64 Linux (e.g. from a working rootfs) that has sgdisk/parted.
3. Port/install TWRP and use its shell.

## Then run (inside that environment)
```
# 1) inspect + dry-run (no change)
DISK=/dev/block/sda ANDROID_GIB=40 LINUX_GIB=64 ESP_MIB=512 sh tools/partition_w202ds.sh --dry-run
# 2) apply after confirming (type YES)
DISK=/dev/block/sda ANDROID_GIB=40 LINUX_GIB=64 ESP_MIB=512 sh tools/partition_w202ds.sh
```
- The script: backs up GPT, deletes+recreates `userdata` (size=ANDROID_GIB), adds `esp`(FAT32,ef00) + `linux`(ext4,8300), then prints rootfs PARTUUID.
- DATA LOSS: userdata (shared by A/B) is recreated.
- Keep `super`/`boot`/`vbmeta`/`misc` untouched; keep A-slot/uboot/splloader stock + EDL backups.

## After repartition
- ESP(FAT32) <- `ESP/EFI/` (or flash `esp.img`).
- linux partition <- `w202ds-rootfs.ext4` (dd or fastboot).
- `uboot_b` <- `uboot-b-uefi.img` (EDL/spd_dump).
- Put the new rootfs PARTUUID into DT `/chosen/pj4edk2,root-partuuid` or kernel cmdline `root=PARTUUID=...`.

## Fastboot-bootable partition ramdisk (no TWRP)
See `docs/PARTITION_BOOT.md` for building `w202ds-partition-boot.img` and using it from Windows 10 to repartition the eMMC.
