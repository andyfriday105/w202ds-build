# private_deps/ — you supply these (excluded from git)

This project builds everything that is public. A few **per-device private
artifacts** cannot be redistributed; you must dump them from **your own device**
and drop them here. The CI strongly validates them when present, and safely
skips the private-dependent steps when absent.

## Required layout

```
private_deps/
  SHA256SUMS.txt
  modem/firmware/
    nr_modem_a.img        # 52,428,800
    nr_phy_a.img          # 52,428,800
    pm_sys_a.img          #  1,048,576
    ch_sys_a.img          # 16,777,216
    nr_deltanv_a.img      #  1,048,576
  modem/nv/
    nr_fixnv1_a.img       # 52,428,800  (full partition)
    nr_fixnv2_a.img       # 52,428,800
    nr_runtimenv1.img     # 57,671,680
    nr_runtimenv2.img     # 57,671,680
  audio/
    l_agdsp_a.img         #  6,291,456  (optional; may be rejected if SHA not whitelisted)
  android-cmdline-A.txt   # optional
```

## SHA256SUMS.txt format

Three columns, relative paths (Windows backslashes are accepted):

```
<sha256>       <size_bytes>  modem\firmware\nr_modem_a.img
<sha256>       <size_bytes>  modem\nv\nr_fixnv1_a.img
```

The workflow's **"Validate private deps (SHA256 + sizes, strong)"** step parses
this file, checks every file's SHA-256 **and** size, and requires the 9 critical
modem firmware/NV files. Any mismatch fails the build.

## How to obtain

- These are **per-device** modem firmware + NV (IMEI/EFS/calibration) and audio
  DSP firmware. Dump them from your own W202DS stock firmware / partitions with
  `spd_dump` (EDL). See `../docs/ARCHITECTURE.md`.
- NV must be **full partition** images. Re-dump with
  [`../tools/redump_modem_nv.sh`](../tools/redump_modem_nv.sh) (or `.bat`).
- Regenerate `SHA256SUMS.txt` after dumping (sha256 + size + relative path).

## Legal / safety

Only use firmware/NV from hardware you own. NV/IMEI are personal data; do not
commit or redistribute them. `.gitignore` already excludes them.
