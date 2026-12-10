# W202DS - build & use the fastboot-bootable PARTITION RAMDISK (no TWRP)

This document explains how to build `w202ds-partition-boot.img` (a RAM-only recovery
image with partitioning tools) and how to use it from a Windows 10 host to repartition
the eMMC (e.g. carve ESP + Linux rootfs out of `userdata`), BEFORE installing the
custom UEFI bootloader.

> All scripts here are ASCII-only. Do NOT add non-ASCII text to .bat/.sh.

## 1. What it is
- `w202ds-partition-boot.img` = an Android-style boot image = a kernel `Image` + a small
  ARM64 initramfs that contains: busybox sh, `sgdisk`, `parted`, `mkfs.fat`, `mkfs.ext4`,
  `blkid`, `kmod`.
- Booted via `fastboot boot` (RAM only, does NOT write eMMC; power cycle reverts).
- Console: a USB CDC-ACM serial gadget (Windows sees a COM port) plus tty0.
- Used only to REPARTITION; it does not install the OS.

## 2. How the image is built (CI)
Workflow: `.github/workflows/build-partition-boot.yml` (workflow_dispatch).
- Input `kernel_run_id`: a run that has the `w202ds-kernel-image-dtb` artifact
  (default points to a recent run). It downloads the kernel `Image` from that run,
  then runs `tools/mkrecovery/build-partition-ramdisk.sh` to make `boot.img`.
- It builds ONLY this boot image (no rootfs/boot/ESP pipeline).
- Output artifact: `w202ds-partition-boot` (contains `w202ds-partition-boot.img`).

Build locally instead (Linux / WSL2):
```
KERNEL=/path/to/Image OUT=w202ds-partition-boot.img \
  bash tools/mkrecovery/build-partition-ramdisk.sh
```
Host needs: mmdebstrap, qemu-user-static (binfmt), debian-archive-keyring, cpio, gzip,
and mkbootimg OR abootimg.

## 3. Use on Windows 10
1. Download artifact `w202ds-partition-boot` (Actions run -> Artifacts) and unzip.
2. Put `platform-tools` (fastboot.exe/adb.exe) in PATH or same folder.
3. PRECONDITIONS:
   - bootloader unlocked;
   - still using the ORIGINAL Android fastboot (do this BEFORE flashing custom uboot_b);
   - back up `uboot_a`, `uboot_b`, `splloader`, `userdata`, modem/NV first (EDL/spd_dump).
4. Flash to RAM:
```
fastboot devices
fastboot boot w202ds-partition-boot.img
```
5. Console: Windows Device Manager shows a new COM port (USB CDC-ACM). Open it with
   PuTTY/serial at 115200 8N1. (tty0 also prints.)

## 4. Repartition inside the ramdisk
```
ls -l /dev/block/by-name/            # verify device names
# Example: 128G eMMC -> keep ANDROID_GIB for userdata, add ESP 512M + Linux 64G
DISK=/dev/block/sda ANDROID_GIB=40 LINUX_GIB=64 ESP_MIB=512 \
  sh /partition_w202ds.sh --dry-run
DISK=/dev/block/sda ANDROID_GIB=40 LINUX_GIB=64 ESP_MIB=512 \
  sh /partition_w202ds.sh            # type YES
```
`partition_w202ds.sh`:
- backs up GPT, deletes+recreates `userdata` (size = ANDROID_GIB),
- adds `esp` (FAT32, type ef00) and `linux` (ext4, type 8300),
- prints the new rootfs PARTUUID.
DATA LOSS: userdata (shared by A/B) is recreated.

## 5. After repartition (install pieces)
- `uboot_b`  <- `uboot-b-uefi.img`   (EDL/BROM + spd_dump write_part uboot_b)
- ESP(FAT32)<- `esp.img` or copy `ESP/EFI/`
- linux part<- `w202ds-rootfs.ext4`  (fastboot/dd)
- Put the new rootfs PARTUUID into DT `/chosen/pj4edk2,root-partuuid` or cmdline `root=PARTUUID=...`.
- Do NOT touch `boot_b` / `init_boot_b` / `vbmeta_b` / `super` / `misc`. Keep slot A stock as fallback.

## 6. Cautions
- Active slot is B on the tested device. Only `uboot_b` is used; keep A intact for recovery.
- `uboot_a` and `uboot_b` are NOT assumed identical: dump both and compare SHA before any A-slot work.
- `fastboot boot` requires bootloader support. The image uses an abootimg v0 header; if the
  device rejects it, rebuild with `mkbootimg --header_version 4` and/or adjust pagesize.
- The kernel Image comes from another run's artifact (14-day retention). Before rebuilding,
  pass a fresh `kernel_run_id` that still has `w202ds-kernel-image-dtb`.
- Console is USB CDC-ACM serial (no adbd). If you prefer `adb shell`, the ramdisk would need adbd added.
- Not hardware-tested; verify everything on your own unit; keep EDL recovery ready.

## 7. Generate a BOOTABLE esp.img on arm64 Linux (script)
`tools/mk-esp.sh` wraps the original-project steps (boot_bundle -> add loader -> esp.py) and works on any
Linux (arm64 or x86_64; tools are userspace-only, no device needed).

Requirements: `python3 dosfstools mtools` (provides mkfs.fat/mcopy/mtype/fsck.fat).

```
REIMUKS=/path/to/reimuks \
IMAGE=Image INITRD=initramfs-arm64.cpio.lz4 DTB=w202ds-server.dtb \
LOADER=ESP/EFI/DebianServer/bootaa64.efi \
ROOT_PARTUUID=$(blkid -s PARTUUID -o value /dev/block/by-name/rootfs) \
PROFILE=server ESP_SIZE_MIB=512 OUT=esp.img \
sh tools/mk-esp.sh
```
What it does:
1. `scripts/boot_bundle.py --root-partuuid <UUID> ...` -> `EFI/<Profile>/{Image,initramfs.cpio.lz4,board.dtb,payload.bin,linuxboot.conf}` (linuxboot.conf has `root-partuuid=<UUID>`).
2. copies the matching LinuxBoot `bootaa64.efi` into `EFI/<Profile>/bootaa64.efi` (and `EFI/BOOT/BOOTAA64.EFI`).
3. `scripts/esp.py` -> FAT32 `esp.img` (mkfs.fat + mcopy + fsck.fat + readback SHA verify).

Then flash: `fastboot flash <esp_label> esp.img` (or dd) to your ESP(FAT32) partition.
After repartition the PARTUUID changes -> re-run this script with the NEW UUID (or pass `root=PARTUUID=` on cmdline instead).
