# W202DS Linux — public build pipeline

Reproducible CI to build, for the ZTE W202DS (UMS9620-AB) tablet:

- **Linux kernel** (Image + modules + DTB) from `w202ds-linux`
- **Boot firmware** — UEFI FD, full B-slot firmware image, initramfs, EFI apps (via `reimuks`)
- **Debian trixie arm64 rootfs** — with matching kernel modules, board userspace and (optional) modem stack

This repository contains **only public build logic**. Device-specific private
blobs are **not** included; you supply them yourself (see `private_deps/README.md`
and `assets/README.md`).

## Quick start

1. Fork/clone this repo (private is fine).
2. (Optional) Provide private inputs:
   - `assets/uboot_a.bin` — supplied U-Boot/LK blob (needed for full firmware).
   - `private_deps/` — modem firmware/NV + audio DSP (see that folder's README).
3. Run a build:
   - Rootfs: push a commit with `[build-rootfs]`, or Actions → *Run workflow* → `build_rootfs`.
   - Boot firmware: `[build-boot]` / `build_boot`.
   - Plain push (no tag) builds the kernel.
4. Download artifacts from the run (rootfs tar.gz, kernel, boot/initramfs, `versions.txt`).

## 相关文档
- [W202DS 解 BL 步骤（Windows 10 手册）](docs/w202ds-bl-unlock-windows10.md) — 解bl步骤

## Design

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md). Highlights:
- Separate `kernel` / `boot` / `rootfs` jobs; a `smoke` job runs structural +
  QEMU userspace boot checks; a `gate` job aggregates results (no more "false
  green") and optionally notifies a webhook (`BUILD_FAILURE_WEBHOOK` secret).
- Kernel-runtime and Debian-base caches: cold ~40 min, warm ~7 min.
- Pinned upstream versions in [`versions.lock`](versions.lock) for traceability.

## Configuration

- Upstream pins: `versions.lock` + workflow `env` (`REIMUKS_REF`, `W202DS_LINUX_REF`, `W202DS_BOOT_REF`).
- Distribution: Debian `trixie` / arm64 (mmdebstrap include list in the `rootfs` job).

## Status & scope

- Builds produce component artifacts; **flashing on real hardware is not automated or tested** (`hardware_tested: false`).
- Wired into the rootfs by default: kernel modules + DTB, board daemons, SSH, **audio** (firmware+userspace+service), **ModemManager + w202ds plugin**, **WiFi** (WCN firmware + driver bring-up + NetworkManager/wpa_supplicant; per-device MAC read from the device `prodnv`).
- **Flashable output**: the `image` job assembles **`w202ds-flash-bundle`** — partition images (`rootfs.ext4`, `uboot-b-uefi.img`, `w202ds.fd`, `ramboot.img`, initramfs) + `flash_w202ds.sh` + `SHA256SUMS.txt`. It is **partition-payload based (no GPT shipped)**; flash by your device by-name labels — see `tools/README_flash.md`.
- Private inputs optional: WCN/modem *firmware* are public; private inputs (modem NV, audio ACF/XML + Android runtime) are used only if provided; steps skip when absent.
- Still pending: on-device validation (modem/NV, WiFi); graphical desktop; real-hardware flashing.

## License & attribution

GPL-2.0-only (see `LICENSE`). This pipeline builds/derives from `reimuks`,
`w202ds-linux`, EDK II, Debian and others — see `NOTICE`. Private/device blobs
are not included and are the user's responsibility.
