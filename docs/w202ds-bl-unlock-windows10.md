# ZTE W202DS 持久解锁 BL —— Windows 10 手工操作手册

> 基于 zcop/zte-w202ds-bootloader-unlock（2026-10-21 实机验证）。
> 仅适用于：ZTE W202DS `P720P01`/`CN_P720P01`，UMS9620-AB，Android 13，
> 指纹 `zte/CN_P720P01/P720P01:13/TP1A.220624.014/20260709.232156:user/release-keys`，
> 且 `ro.boot.slot_suffix=_b`。**其它机型/固件/slot A 禁止使用本文地址与镜像。**
> 后果自负：刷错 bootloader 会变砖。刷前必须备份。

---

## 0. 本质：到底"刷"了什么

不是往设备里塞一段裸代码，而是向两个分区写入**已构造好的完整镜像**：

| 分区 | 写入文件 | 大小 | SHA-256 |
|---|---|---:|---|
| `uboot_b` | `work\w202ds\persistent-magic-b500\uboot_b-magic64-b500.bin` | 1,130,520 | `c37d0a4c63ff5d1f9ce1782838435c2c0437224ec4731deb3e5a3242909174b0` |
| `splloader` | `tools\spreadtrum_flash\backups\2026-10-17-full\splloader.bin` | 262,144 | `77a4fa3d739dfd6b333ed3c81301d59397445c246cd6def8ec9d4151c217a47d` |

`magic64` 那段"改锁判定的代码"已经嵌进 `uboot_b` 镜像里了，所以刷写只涉及上面两个 `w`(write) 命令，加上刷完后的 `read_part` 读回校验。
Windows 10 用上游的 Windows 版 `spd_dump.exe` **完全可以做到**；原仓库的 `.sh` 只是把"校验/读回/两次重启验证/自动进 BROM"包装成了自动化。

---

## 1. 准备工作（Windows 10）

必需：
- **spd_dump.exe（Windows 版）**：<https://nightly.link/TomKing062/action_spd_dump_it/workflows/build/main>
  （或 Releases 页 <https://github.com/TomKing062/spreadtrum_flash/releases>）
- **adb**：Google `platform-tools`（Windows 版），解压后把目录加进 PATH
- **USB 驱动**（二选一）：
  - 官方 **SPRD U2S Diag Driver**，或
  - **libusb/WinUSB**：用 [Zadig](https://zadig.akeo.ie/)，在设备处于 BROM（`1782:4d00`）时给它装 WinUSB
- **7-Zip / Windows 自带解压**；可选 **Python 3**（跑离线 verifier 用）
- 一根可靠数据线（优先 USB 2.0 口），平板电量 **≥50%**

目录准备（本手册以解压后的仓库根目录为当前目录）：

```cmd
cd /d <仓库路径>\zte-w202ds-bootloader-unlock
cd work\w202ds\stage2b-run
mkdir magic-b500-out
mkdir logs
```

确认 `stage2b-run` 目录下有这些文件：`fdl1-dl.bin`、`fdl2-dl.bin`、`spl-unlock.bin`、`custom_exec_no_verify_65012f48.bin`、`magic-b500-cmd.txt`、`b2p14b-cmd.txt`、`magic-b500-recover-cmd.txt`。
其中 `custom_exec_no_verify_65012f48.bin` 必须和 `spd_dump.exe` 在同一工作目录（`exec_addr 0x65012f48` 会自动找这个名字）。

---

## 2. 校验镜像（在 Windows 上做，别跳过）

关键成品 hash（PowerShell）：

```powershell
Get-FileHash -Algorithm SHA256 .\work\w202ds\persistent-magic-b500\uboot_b-magic64-b500.bin
# 必须 = c37d0a4c63ff5d1f9ce1782838435c2c0437224ec4731deb3e5a3242909174b0

Get-FileHash -Algorithm SHA256 .\tools\spreadtrum_flash\backups\2026-10-17-full\splloader.bin
# 必须 = 77a4fa3d739dfd6b333ed3c81301d59397445c246cd6def8ec9d4151c217a47d
```

（可选）一次性校验全部文件：

```powershell
$script:bad = 0
Get-Content .\SHA256SUMS | ForEach-Object {
  if ($_ -match '^([0-9A-Fa-f]{64})\s+(.+?)\s*$') {
    $h = $matches[1].ToLower(); $f = $matches[2]
    if (-not (Test-Path -LiteralPath $f)) { Write-Host "MISS $f"; $script:bad++; return }
    $a = (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.ToLower()
    if ($a -eq $h) { Write-Host "OK   $f" } else { Write-Host "FAIL $f"; $script:bad++ }
  }
}
"问题数: $script:bad"
```

（可选）离线 verifier（需 Python 3，从仓库根目录运行）：

```cmd
py -3 work\w202ds\persistent-magic-b500\verify-magic64-b500.py
```
最后一行必须是 `ALL 28 CHECKS PASS`。

> 以上任一不符 → 停，不要刷。

---

## 3. 检查平板状态

```cmd
adb devices
adb -s <序列号> shell getprop ro.build.fingerprint
adb -s <序列号> shell getprop ro.boot.slot_suffix
adb -s <序列号> shell getprop ro.boot.flash.locked
adb -s <序列号> shell getprop ro.boot.verifiedbootstate
```

- 指纹不符 / slot 是 `_a` → **停**。
- 已经是 `flash.locked=0` 且 `orange`，重启后仍是 → 已持久解锁，**不要再刷**。
- `flash.locked=1`/`green`，或只有跑 `spl-unlock` 才解锁 → 继续。

---

## 4. 进入 BROM（下载模式）

```cmd
adb -s <序列号> reboot autodloader
```
> ZTE 用的是 **`autodloader`（带 d）**；写错只重启不枚举。

进不去就按住 **POWER + VOL_DOWN 7–10 秒**；设备管理器应出现 `1782:4d00`（Gadget Serial / SPRD 设备）。
确认驱动已绑定到 `1782:4d00`（Zadig 里能看到或已装 SPRD 官方驱动）。

---

## 5. 备份原厂分区（务必，先做）

在 `work\w202ds\stage2b-run` 目录下，把平板置入 BROM 后执行：

```cmd
spd_dump.exe --wait 300 read_part splloader 0 0x40000 splloader.bin read_part uboot_b 0 0x500000 uboot_b.bin reset
```

若上面这条报错/连不上，用带 FDL 前缀的稳妥写法：

```cmd
spd_dump.exe --wait 300 exec_addr 0x65012f48 fdl fdl1-dl.bin 0x65000800 fdl fdl2-dl.bin 0xb4fffe00 exec read_part splloader 0 0x40000 splloader.bin read_part uboot_b 0 0x500000 uboot_b.bin reset
```

校验备份（原厂值）：

```powershell
Get-FileHash -Algorithm SHA256 .\splloader.bin   # 77a4fa3d739dfd6b333ed3c81301d59397445c246cd6def8ec9d4151c217a47d
Get-FileHash -Algorithm SHA256 .\uboot_b.bin      # 0ae123503d1fedb4d9cdf7b6bdab1ad9f5f9cf1aa5077605c4bf79a26050ad70
```

不符或为空 → 用仓库内置原厂镜像 `tools\spreadtrum_flash\backups\2026-10-17-full\` 里的同名文件。
**把这两个备份复制到 U 盘/网盘，别只留一份。**

---

## 6. 刷入解锁镜像（核心）

先再确认：carrier hash = `c37d0a4c…74b0`、电量 ≥50%、平板已在 BROM（或可 adb 重启进入）。

```cmd
cd /d <仓库路径>\zte-w202ds-bootloader-unlock\work\w202ds\stage2b-run

spd_dump.exe --wait 300 exec_addr 0x65012f48 fdl fdl1-dl.bin 0x65000800 fdl fdl2-dl.bin 0xb4fffe00 exec read_part uboot_log 0 0x1000000 magic-b500-out\uboot_log-pre.bin w uboot_b ..\persistent-magic-b500\uboot_b-magic64-b500.bin w splloader ..\..\..\tools\spreadtrum_flash\backups\2026-10-17-full\splloader.bin read_part uboot_b 0 0x114018 magic-b500-out\uboot_b-readback.bin read_part splloader 0 0x40000 magic-b500-out\splloader-readback.bin reset
```

执行顺序含义：
1. `exec_addr 0x65012f48` + `fdl fdl1/fdl2` + `exec`：进入 FDL2（BROM 引导）
2. `read_part uboot_log ...`：只读，先存旧日志
3. `w uboot_b <carrier>`：写入解锁 carrier
4. `w splloader <stock>`：写入原厂 SPL
5. 两条 `read_part`：读回校验
6. `reset`：重启

> **`reset` 之后绝对不要执行 `spl-unlock`。** 原厂 SPL 会自己从 flash 加载 carrier。

---

## 7. 验证是否持久解锁

等 Android 起来（`sys.boot_completed=1`）：

```cmd
adb -s <序列号> shell getprop sys.boot_completed        :: 期望 1
adb -s <序列号> shell getprop ro.boot.flash.locked       :: 期望 0
adb -s <序列号> shell getprop ro.boot.verifiedbootstate  :: 期望 orange
adb -s <序列号> shell getprop ro.boot.veritymode         :: 期望 disabled
adb -s <序列号> shell getprop ro.boot.slot_suffix        :: 期望 _b
adb -s <序列号> shell getprop ro.boot.vbmeta.device_state :: 期望 unlocked
```

读回文件 hash 校验：

```powershell
Get-FileHash -Algorithm SHA256 .\magic-b500-out\uboot_b-readback.bin    # = c37d0a4c…74b0
Get-FileHash -Algorithm SHA256 .\magic-b500-out\splloader-readback.bin  # = 77a4fa3d…a47d
```

真正的"持久"证明：再重启一次（不跑任何 spl-unlock），Android 仍能起来，且 `boot_id` 变化、`flash.locked=0`/`orange` 不变。

```cmd
adb -s <序列号> shell cat /proc/sys/kernel/random/boot_id
adb -s <序列号> reboot
:: 等系统起来后再读一次，必须不同
```

---

## 8. 恢复（Windows 同样可做）

### 8.1 回 tethered（失败时 / 想放弃持久解锁）

平板进 BROM（POWER+VOL_DOWN 7–10s）后，**分两步**：

```cmd
cd /d <仓库路径>\zte-w202ds-bootloader-unlock\work\w202ds\stage2b-run

:: 第一步：写回 B2 LK(uboot_b-unlock.bin)，读回校验，擦除 splloader，reset
spd_dump.exe --wait 300 exec_addr 0x65012f48 fdl fdl1-dl.bin 0x65000800 fdl fdl2-dl.bin 0xb4fffe00 exec read_part uboot_log 0 0x1000000 magic-b500-out\uboot_log-post.bin w uboot_b ..\persistent\uboot_b-unlock.bin read_part uboot_b 0 0x500000 magic-b500-out\uboot_b-restored-readback.bin e splloader reset
```
读回 `uboot_b-restored-readback.bin` 应为 `d221042556e13fe52d6093036c14ab8bac4fe9de40ba89cc4da516de9efac37e`。

```cmd
:: 第二步：reset 后会自动回到 BROM；用主机 spl-unlock 引导 patched SPL，恢复临时解锁态
spd_dump.exe --wait 300 exec_addr 0x65012f48 fdl spl-unlock.bin 0x65000800
```

### 8.2 回全原厂

进 BROM 后：

```cmd
spd_dump.exe --wait 300 exec_addr 0x65012f48 fdl fdl1-dl.bin 0x65000800 fdl fdl2-dl.bin 0xb4fffe00 exec w uboot_b ..\..\..\tools\spreadtrum_flash\backups\2026-10-17-full\uboot_b.bin w splloader ..\..\..\tools\spreadtrum_flash\backups\2026-10-17-full\splloader.bin read_part uboot_b 0 0x500000 stock-uboot_b-readback.bin read_part splloader 0 0x40000 stock-splloader-readback.bin reset
```
读回应为 `0ae12350…ad70` / `77a4fa3d…a47d`。

---

## 9. Windows 相比脚本，你少了什么（要自己顶上）

| 原脚本自动做 | Windows 手工要自己确认 |
|---|---|
| 校验 carrier/SPL 的 hash 与大小 | 用 `Get-FileHash` 逐个核对 |
| 检查 `fix-node.sh` watcher 在跑 | Windows 不需要；靠驱动直接访问 `1782:4d00` |
| 检查电量 ≥50% | 自己看 |
| 输入 `GO` 才写 | 自己确认命令再回车 |
| 读回 gate + 两次启动验证 | 自己 `Get-FileHash` + 重启核对 props |
| 自动重试/重连 | 可能需要加 `--stage 1`（或重进 BROM 再跑） |

原脚本的安全闸门是有意义的，手工版务必**逐步核对 hash 和读回**，不要跳。

---

## 10. 踩坑清单

- 驱动：Zadig 装 WinUSB 时设备必须在 BROM(1782:4d00) 状态；Win10 对未签名驱动可能拦截。
- 建议 USB 2.0 口；部分 USB3/集线器对 BROM 不稳。
- 若 `Connection failed`：spd_dump 已在等，但设备枚举晚于工具打开——先开 `--wait` 命令再进 BROM，或用 `--stage`/重连。
- `exec_addr` 依赖 `custom_exec_no_verify_65012f48.bin` 在 CWD；缺了会失败。
- 路径别用中文/空格；建议整个仓库放在 `C:\w202ds\`。
- 杀毒/安全软件可能拦 `spd_dump.exe`，临时放行。
- `spd_dump.exe` 若依赖 `libusb-1.0.dll`，要放同目录（nightly 版一般静态）。
- OTA 会覆盖 `uboot_b` 重新上锁；升级后重新核对 hash/props。

---

## 11. 关键文件位置

| 用途 | 路径 |
|---|---|
| 成品 carrier | `work\w202ds\persistent-magic-b500\uboot_b-magic64-b500.bin` |
| B2 LK（恢复用） | `work\w202ds\persistent\uboot_b-unlock.bin` |
| 原厂备份 | `tools\spreadtrum_flash\backups\2026-10-17-full\{uboot_b.bin,splloader.bin}` |
| 刷写命令 | `work\w202ds\stage2b-run\magic-b500-cmd.txt` |
| 恢复命令 | `work\w202ds\stage2b-run\magic-b500-recover-cmd.txt`、`b2p14b-cmd.txt` |
| 上游 Windows 工具 | https://nightly.link/TomKing062/action_spd_dump_it/workflows/build/main |
