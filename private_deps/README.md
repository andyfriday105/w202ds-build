# private_deps/ — device inputs (git-ignored; CI skips when absent, validates when present)

> **WiFi (WCN) firmware is PUBLIC, no dump needed.** It lives in `w202ds-linux/Devices/wcn/firmware/` (wcnmodem.bin, gnssmodem.bin, wifi_board_config*.ini, bt_configure_*.ini; see its manifest.json). The per-device Wi-Fi MAC is read at boot from the device `prodnv` partition — you do not need to supply it.


This project builds everything public. A few inputs are **not** shipped here. Some
are actually **public** in `w202ds-linux` (take them from there); the rest you dump
from **your own device**. The CI strong-validates `private_deps/` when present.

## 1) Public — take from `Yeamika/w202ds-linux` (branch `6.18.35`), verify against its `manifest.json`
| what | path in w202ds-linux | bytes |
|---|---|---|
| modem fw A | `Devices/modem/firmware/stock-partitions/nr_modem_a.img` | 52,428,800 |
| modem fw A | `Devices/modem/firmware/stock-partitions/nr_phy_a.img` | 52,428,800 |
| pm_sys A | `Devices/modem/firmware/stock-partitions/pm_sys_a.img` | 1,048,576 |
| CH fw A | `Devices/sensorhub/firmware/stock-partitions/ch_sys_a.img` | 16,777,216 |
| AUDCP audio | `Devices/audio/firmware/stock-partitions/l_agdsp_a.img` | 6,291,456 |

**Convenience:** `python3 tools/fetch_public_firmware.py --write-sums` downloads and verifies these 5 public files into the layout automatically (needs python3 + network).

Verify each file's SHA-256/bytes against the sibling `manifest.json`. These are
**stock partition containers**; per upstream, use the project's prepare/loader
(`Devices/audio/firmware/prepare.py`, modem runtime) rather than assuming they are
ready `request_firmware` inputs.

## 2) Must dump from YOUR OWN device (not public)
- **Modem NV (full partition)**: `nr_fixnv1_a.img` 52,428,800 · `nr_fixnv2_a.img` 52,428,800 · `nr_runtimenv1.img` 57,671,680 · `nr_runtimenv2.img` 57,671,680
- **`nr_deltanv_a.img`** 1,048,576 (private input, not public)
- **Audio**: `aw883xx_acf.bin` (from `vendor_a:/firmware/aw883xx_acf.bin`), `dsp_vbc.xml` (from `odm_a:/etc/audio_params/sprd/dsp_vbc.xml`), `param_id=0x404b0000` (from `audio.primary.whale.so` HAL table)

Dump NV with [`../tools/redump_modem_nv.sh`](../tools/redump_modem_nv.sh) / `.bat` (spd_dump, EDL, full-partition sizes). Extract ACF/XML by unpacking the stock `super` image (vendor/odm) with `lpunpack`.

> Upstream references: `Devices/modem/userspace/RUNTIME.md`, `Devices/modem/firmware/README.md` + `manifest.json`, `Devices/sensorhub/firmware/manifest.json`, `Devices/audio/firmware/README.md` + `manifest.json`. Upstream documents the **contract** (names/sizes/permissions/SHA) and states the private ones "必须从目标设备的可信输入准备"; it does **not** ship a step-by-step dump tool.

## 3) Generate yourself
SSH keys, `passkey`, `rexed` server/client certs, desktop preferences.

## Layout
```
private_deps/
  SHA256SUMS.txt
  modem/firmware/{nr_modem_a,nr_phy_a,pm_sys_a,ch_sys_a,nr_deltanv_a}.img
  modem/nv/{nr_fixnv1_a,nr_fixnv2_a,nr_runtimenv1,nr_runtimenv2}.img
  audio/{l_agdsp_a.img, aw883xx_acf.bin, dsp_vbc.xml}   # optional
  android-cmdline-A.txt                                  # optional
```

## SHA256SUMS.txt format
`<sha256>   <size_bytes>   <relative/path>` (three columns; Windows backslashes accepted). CI checks sha+size and requires the 9 critical modem firmware/NV files.

## Legal
Only use firmware/NV from hardware you own. NV/IMEI are personal data — never commit or redistribute. `.gitignore` excludes `*.img` and `SHA256SUMS.txt`.
