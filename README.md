# YAOF-R2S

基于 [QiuSimons/YAOF](https://github.com/QiuSimons/YAOF) 的个人定制版，**仅面向 NanoPi R2S**（`rockchip/armv8`，`friendlyarm_nanopi-r2s`），独立仓库、独立历史，用于精简维护自己的固件定制。

固件由 OpenWrt 官方 ImageBuilder 与 [QiuSimons/OpenWrt-Add](https://github.com/QiuSimons/OpenWrt-Add) 预编译 APK 签名源组装。

## 与上游的差异

### 预装包（`profiles/packages.common`）

- 取消上游预装（用上游同款 `-包名` 写法保留在原位并注释原因）：`daeuniverse`、`homeproxy`、`ap-modem`、`ecmp-optimizer`、`natmapt`、`vc100`、`3cat`、`airconnect`、`ddns` + `ddns-scripts-cloudflare`、`upnp` 及对应中文包。
- 用户自定义预装：`mihomo-meta`（锁定 mihomo 正式版内核）并 `-mihomo-alpha`（排除 alpha）、`openssh-sftp-server`（配合 Dropbear 提供 SFTP）。
- 保留：Nikki、FlowCone、SQM、Bandix、AppDPI、ARP 绑定、ZeroTier、WireGuard + qrencode、Filemanager、Partexp、ethtool、BBR、zram、`kmod-fs-f2fs`、PWM 风扇、USB 网络共享模块等。

### 开机默认脚本（`files/etc/uci-defaults/zzzz-yaof-lan-ip`）

- 仅修改 LAN 地址为 `192.168.2.1/24`（仅在为空或 OpenWrt 默认 `192.168.1.1` 时改写，保留用户自定义）。

### 构建流程

- 仅保留 R2S 构建工作流（`R2S-OpenWrt.yml` + `OpenWrt-Matrix.yml`），移除 X86 / R2C / R3S / R4S 及缓存清理工作流。
- `scripts/build.sh` 仅支持 `rockchip` 目标。

## 构建

### GitHub Actions

Actions 页面手动运行 **R2S-OpenWrt**，可填 `version`（如 `25.12`、`25.12.7` 或 `latest`）。产物发布到本仓库 Releases，文件名形如：

```
YAOF-nanopi-r2s-<版本>-<日期>-ext4-sysupgrade.img.gz
YAOF-nanopi-r2s-<版本>-<日期>-squashfs-sysupgrade.img.gz
```

### 本地构建（Linux / WSL）

```sh
./scripts/build.sh rockchip armv8 friendlyarm_nanopi-r2s packages.rockchip latest
```

产物输出到 `artifact/`。

## 下载

- [Releases](https://github.com/jsbianxiang/YAOF-R2S/releases)

## 许可与鸣谢

- 基于 [QiuSimons/YAOF](https://github.com/QiuSimons/YAOF)，遵循 GPL-3.0，见 `LICENSE`。
- 预编译软件源：[QiuSimons/OpenWrt-Add](https://github.com/QiuSimons/OpenWrt-Add)。
