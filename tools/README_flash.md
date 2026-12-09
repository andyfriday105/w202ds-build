# W202DS — fastboot flash bundle

Contents (`images/`):
- `uboot-b-uefi.img` — B-slot boot image (LK+UEFI). Flash to your boot B partition.
- `rootfs.ext4`      — ext4 root filesystem image. Flash to your rootfs/userdata partition.
- (`w202ds.fd`, `ramboot.img`, `*.cpio.lz4` if present) — map per your device layout.
- `flash.sh`         — helper (edit labels), `SHA256SUMS.txt` — integrity.

## No GPT is shipped / required
This bundle ships **partition payloads**, not a whole-disk image. You flash each image to a
partition by its **by-name label** on *your* device. Find labels with:
```
fastboot getvar all            # or
adb shell ls -l /dev/block/by-name/
sgdisk --print /dev/block/by-name/<super>   # if applicable
```

## Flash (example)
```
# 1) verify integrity
sha256sum -c SHA256SUMS.txt
# 2) confirm labels first!
fastboot devices
BOOT_LABEL=boot_b ROOTFS_LABEL=userdata sh flash.sh
```

## Warnings
- Bootloader must be unlocked; have a recovery path (EDL/stock images).
- A/B slot device: flashing `boot_b` keeps slot A as fallback — do not flash both.
- `rootfs.ext4` is sized with slack; ensure the target partition is at least that big.
- Not validated on real hardware in this build; verify the extracted contents first.
