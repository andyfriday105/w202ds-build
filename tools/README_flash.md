# W202DS — fastboot flash bundle

`images/`:
- `uboot-b-uefi.img` — B 槽引导镜像(LK+UEFI)。刷到 boot B 分区。
- `rootfs.ext4`      — ext4 根文件系统镜像。刷到 rootfs/userdata 分区。
- (`w202ds.fd` / `ramboot.img` / `*.cpio.lz4` 若在包内) — 按设备布局映射。
- `flash_w202ds.sh`(Linux/macOS) · `flash_w202ds.bat`(Windows) · `SHA256SUMS.txt`.

本包是**分区内容镜像**，不含 GPT；按你设备的 **by-name 标签**刷入。

---
## Windows 10 (flash_w202ds.bat)
1. 装好 **platform-tools（含 fastboot.exe）**：把 `fastboot.exe`/`adb.exe` 放到本 bundle 目录，或加入 `PATH`。
2. 打开 cmd/PowerShell，`cd` 到解压后的 `bundle` 目录。
3. 先预览（不刷）：
```
flash_w202ds.bat --dry-run
```
4. 确认标签后刷写（输 YES）：
```
set BOOT_LABEL=boot_b
set ROOTFS_LABEL=userdata
flash_w202ds.bat
```
免交互：`flash_w202ds.bat -y`。额外分区：`set EXTRA=rootfs_a:rootfs.ext4` 再运行。
- 脚本会：打印 镜像→分区 映射、`certutil/PowerShell` 校验 SHA256、检查 fastboot 设备、**需输入 YES**、失败给**回滚指引**。

---
## Linux / macOS (flash_w202ds.sh)
```
sha256sum -c SHA256SUMS.txt
IMAGES=./images BOOT_LABEL=boot_b ROOTFS_LABEL=userdata sh flash_w202ds.sh --dry-run
BOOT_LABEL=boot_b ROOTFS_LABEL=userdata sh flash_w202ds.sh     # 输 YES
```

---
## 标签怎么找
```
fastboot getvar all
adb shell ls -l /dev/block/by-name/
```

## 警告
- 解锁 bootloader + 先备份(至少 boot_a/boot_b、userdata、modem/NV)；保留 EDL/原厂恢复手段。
- A/B：只刷 `boot_b`，勿刷 `boot_a`。
- `rootfs.ext4` 目标分区需 ≥ 其大小(约 3.0 GiB)。
- 未真机验证；先核对内容再刷。
