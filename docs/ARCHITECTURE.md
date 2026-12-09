# Architecture

## Pipeline (jobs)

| job | trigger | what it does |
|---|---|---|
| `kernel` | push (not build-rootfs/boot) or manual | Build Linux kernel + modules + DTB from `w202ds-linux` (debug profile). |
| `boot` | `[build-boot]` push or manual `build_boot` | Build UEFI FD + full firmware (needs supplied uboot blob) + initramfs + EFI apps via reimuks. |
| `rootfs` | `[build-rootfs]` push or manual `build_rootfs` | Build Debian trixie arm64 rootfs (mmdebstrap) + inject kernel runtime/modules + board userspace + optional private deps. |
| `smoke` | after builds | Structural checks (Image/DTB/FD/initramfs/EFI) + QEMU-user userspace boot smoke (proot+qemu-aarch64). |
| `gate` | always | Aggregates job results, writes Step Summary, fails run on any executed-job failure, optional webhook. |

## Private boundary

Public: workflow, scripts, docs, the build pipeline, Debian rootfs, kernel/boot
composition. Private (user-supplied, git-ignored): `private_deps/` (modem
firmware/NV, audio DSP) and `assets/` (supplied U-Boot blob). CI steps are gated
by `hashFiles(...)` and skip gracefully when absent; the private-deps step is a
strong validator when present.

## Caches / speed

- Kernel runtime cached by kernel-source commit (`actions/cache`).
- Debian base rootfs cached by suite key. Together: cold ~40 min, warm ~7 min.

## Traceability

`versions.lock` + workflow `env` pin upstream commits. The `rootfs` job writes
`versions.txt` (workflow SHA, reimuks/kernel commits) into the artifact, and the
manifest records kernel release + image SHA-256. Rebuilds are reproducible from
these pins.

## Obtain private deps

Dump from **your own** device's stock firmware with `spd_dump` (EDL): modem
firmware + full-partition NV (`tools/redump_modem_nv.sh`) and audio DSP. Only use
images for hardware you own; never commit NV/IMEI.
