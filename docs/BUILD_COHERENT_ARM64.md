# Build a SELF-CONSISTENT W202DS Linux set on native arm64 Linux

## Why
CI produced **three different kernels** and mixed them:
- kernel job (w202ds-linux, profile=debug) -> w202ds-kernel-image-dtb
- boot job (reimuks `--target kernel initramfs efi`, default profile) -> initramfs/EFI (manifest)
- rootfs job (reimuks `--target kernel --kernel-profile desktop`) -> Image+modules in rootfs
and esp.img was loaders-only. A mix can boot but modules' vermagic won't match -> drivers fail.
This script builds **ONE** kernel and derives Image + modules + initramfs + dtb + rootfs + ESP from it.

## Run on a native arm64 Linux (no cross/qemu)
Deps:
```
sudo apt-get install -y build-essential git python3 bc bison flex libssl-dev libelf-dev \
  device-tree-compiler kmod cpio gzip xz-utils lz4 zstd dosfstools mtools e2fsprogs
```
Required env: `REIMUKS` (checkout w/ kernel+boot submodules), `ROOTFS_TAR` (existing Debian arm64 rootfs),
`LOADER` (matching bootaa64.efi from your EFI build), `ROOT_PARTUUID` (target rootfs partition PARTUUID).
One of `DTB` (prebuilt w202ds-server.dtb) or `DT_SRC` (path to .dts).

Example:
```
REIMUKS=./reimuks ROOTFS_TAR=./rootfs.tar.gz \
LOADER=./ESP/EFI/DebianServer/bootaa64.efi \
ROOT_PARTUUID=$(blkid -s PARTUUID -o value /dev/block/by-name/rootfs) \
DT_SRC=./w202ds-linux/devicetree/w202ds-server.dts \
PROFILE=server ESP_SIZE_MIB=512 OUTDIR=./coherent \
bash tools/build-coherent-arm64.sh
```

## What it does
1. `reimuks.py --target kernel initramfs --kernel-profile desktop` -> Image + modules + initramfs from ONE build.
2. dtb via dtc (or use prebuilt DTB).
3. Rebuilds `rootfs.ext4`: removes old `lib/modules/*` + `boot/Image-*`, installs the NEW `modules/<release>` and `Image-<release>`.
4. `boot_bundle.py` (same Image+dtb+initramfs+root-partuuid) -> ESP payload; add matching loader; `esp.py` -> FAT32 `esp.img`.
5. Writes `consistency.txt` (release, Image sha, modules dir, dtb sha, initramfs sha, PARTUUID, esp.img sha) and hard-fails on release/modules or PARTUUID mismatch.

## Outputs (in OUTDIR)
`Image`, `w202ds-server.dtb`, `initramfs-arm64.cpio.lz4`, `rootfs.ext4`, `esp.img`, `consistency.txt`.

## Notes
- Must run on **arm64** (native). On x86 CI you need cross toolchain + qemu; or use an arm64 runner.
- `reimuks/scripts/pack.py` enforces Image sha / modules release name / vermagic==release / CONFIG_RD_LZ4 during kernel+initramfs import - mismatches abort.
- PARTUUID is only known after partitioning your device; pass the real one.
- After building, flash: `boot_b/uboot` per your bootloader, `esp.img`->ESP(FAT32), `rootfs.ext4`->linux partition.
## Option A: compile on the PUBLIC repo (GPL kernel-side), assemble locally
Public repo has workflow `build-kernel-side` (`.github/workflows/build-kernel-side.yml`):
compiles ONE kernel (Image + modules + initramfs + dtb) on a native arm64 runner
(`ubuntu-24.04-arm`) or x64 cross (`ubuntu-24.04`). It publishes GPL-only outputs, NO vendor firmware.
Then assemble locally with your rootfs + loader + real PARTUUID (no kernel compile):
```
PREBUILT_DIR=./kernel-side   # unzip artifact 'w202ds-kernel-side' (Image, config, modules-*.tar.gz, initramfs, dtb)
REIMUKS=./reimuks ROOTFS_TAR=./rootfs.tar.gz \
LOADER=./ESP/EFI/DebianServer/bootaa64.efi \
ROOT_PARTUUID=$(blkid -s PARTUUID -o value /dev/block/by-name/rootfs) \
bash tools/assemble-from-prebuilt.sh
```
Outputs: `rootfs.ext4`, `esp.img`, `consistency.txt`. The rootfs (with vendor firmware) stays private/never published.
