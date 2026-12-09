# W202DS - fastboot flash bundle

`images/`:
- `uboot-b-uefi.img` - B-slot boot image (LK+UEFI). Flash to your boot B partition.
- `rootfs.ext4`      - ext4 root filesystem image. Flash to rootfs/userdata partition.
- (`w202ds.fd` / `ramboot.img` / `*.cpio.lz4` if present) - map per your device layout.
- `flash_w202ds.sh` (Linux/macOS) . `flash_w202ds.bat` (Windows) . `SHA256SUMS.txt`.

This bundle ships partition payloads, no GPT. Flash by your device by-name labels.

## Windows 10 (flash_w202ds.bat)
1. Install platform-tools (fastboot.exe). Put fastboot.exe/adb.exe in this folder or in PATH.
2. Open cmd, cd into the extracted `bundle` folder.
3. Preview only (no flash):
```
flash_w202ds.bat --dry-run
```
4. Confirm labels, then flash (type YES):
```
set BOOT_LABEL=boot_b
set ROOTFS_LABEL=userdata
flash_w202ds.bat
```
No prompt: `flash_w202ds.bat -y`. Extra mapping: `set EXTRA=rootfs_a:rootfs.ext4` then run.
The script prints the image->partition mapping, verifies SHA256 (PowerShell), checks fastboot device, requires YES, and prints rollback guidance on failure.

## Linux / macOS (flash_w202ds.sh)
```
sha256sum -c SHA256SUMS.txt
IMAGES=./images BOOT_LABEL=boot_b ROOTFS_LABEL=userdata sh flash_w202ds.sh --dry-run
BOOT_LABEL=boot_b ROOTFS_LABEL=userdata sh flash_w202ds.sh
```

## Finding labels
```
fastboot getvar all
adb shell ls -l /dev/block/by-name/
```

## Warnings
- Unlocked bootloader + backup first (boot_a/boot_b, userdata, modem/NV); keep EDL/stock recovery.
- A/B: flash boot_b only, do NOT flash boot_a.
- rootfs.ext4 target partition must be >= its size (~3.0 GiB).
- Not hardware-tested; verify contents before flashing.
