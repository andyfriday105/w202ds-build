# W202DS — fastboot flash bundle

`images/`：
- `uboot-b-uefi.img` — B 槽引导镜像(LK+UEFI)。刷到你的 boot B 分区。
- `rootfs.ext4`      — ext4 根文件系统镜像。刷到 rootfs/userdata 分区。
- `w202ds.fd` / `ramboot.img` / `*.cpio.lz4`（若在包内）— 按你设备布局映射到相应 by-name。
- `flash_w202ds.sh` — 安全刷写脚本；`SHA256SUMS.txt` — 完整性。

## 无 GPT
本包是**分区内容镜像**，不内置整盘分区表；按你设备的 **by-name 标签**刷入。

## 先预览、再确认（安全模式）
```
unzip w202ds-flash-bundle.zip -d w202ds && cd w202ds/bundle
sha256sum -c SHA256SUMS.txt
# 1) 只预览映射，不刷
IMAGES=./images BOOT_LABEL=boot_b ROOTFS_LABEL=userdata sh flash_w202ds.sh --dry-run
# 2) 确认标签后交互刷写（输 YES）
BOOT_LABEL=boot_b ROOTFS_LABEL=userdata sh flash_w202ds.sh
# 3) 额外分区映射：EXTRA="label:file ..."
EXTRA="rootfs_a:rootfs.ext4" sh flash_w202ds.sh --dry-run
```
- `--dry-run` 只打印映射/校验；`-y` 免交互；脚本在 SHA 校验失败、找不到设备、镜像缺失时**直接中止**。
- 失败会打印**回滚指引**（A 槽兜底 / 回刷原厂 / EDL 恢复）。

## 标签怎么找
```
fastboot getvar all
adb shell ls -l /dev/block/by-name/
```

## 警告
- 解锁 bootloader + 先备份（至少 boot_a/boot_b、userdata、modem/NV）；保留 EDL/原厂恢复手段。
- A/B：只刷 `boot_b`，勿刷 `boot_a`。
- `rootfs.ext4` 目标分区需 ≥ 其大小（约 3.0 GiB）。
- 未真机验证；内容先核对再刷。
