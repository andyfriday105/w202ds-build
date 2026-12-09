# assets/ — provided bootloader blob (not included)

The full firmware build fuses a **provided U-Boot/LK image**. It is device/vendor
specific and is **NOT** distributed here.

Supply one of these files in this folder before running the `boot` job:

- `assets/uboot-mod.bin` (preferred), or
- `assets/uboot_a.bin`

The workflow verifies its SHA-256 (`a5686ba1…`) before use; if you supply a
different blob, update the expected hash in the "Install provided uboot-mod.bin
and verify SHA256" step of `.github/workflows/build-w202ds.yml`.

Without this blob the `boot` job still builds the public parts (initramfs + EFI
apps) but **skips** the UEFI-FD / full-firmware step.

> Extraction: from your own device's stock firmware / bootloader dump. Only use
> images for your own hardware. See `../docs/ARCHITECTURE.md`.
