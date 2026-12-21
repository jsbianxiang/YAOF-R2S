# YAOF-R2S

基于 [QiuSimons/YAOF](https://github.com/QiuSimons/YAOF) 的个人定制版，**仅面向 NanoPi R2S**（`rockchip/armv8`，`friendlyarm_nanopi-r2s`），独立仓库、独立历史，用于精简维护自己的固件定制。

固件由 OpenWrt 官方 ImageBuilder 与 [QiuSimons/OpenWrt-Add](https://github.com/QiuSimons/OpenWrt-Add) 预编译 APK 签名源组装。

## 与上游的差异

### 预装包（`profiles/packages.common`）

- 取消上游预装（用上游同款 `-包名` 写法保留在原位并注释原因）：`daeuniverse`、`homeproxy`、`ap-modem`、`ecmp-optimizer`、`natmapt`、`vc100`、`3cat`、`airconnect`、`ddns` + `ddns-scripts-cloudflare`、`upnp` 及对应中文包。
- 用户自定义预装：`mihomo-meta`（锁定 mihomo 正式版内核）并 `-mihomo-alpha`（排除 alpha）、`openssh-sftp-server`（配合 Dropbear 提供 SFTP）。
- 保留：Nikki、FlowCone、SQM、Bandix、AppDPI、ARP 绑定、ZeroTier、WireGuard + qrencode、Filemanager、Partexp、ethtool、BBR、zram、`kmod-fs-f2fs`、PWM 风扇、USB 网络共享模块等。

### 开机默认脚本（`files/etc/uci-defaults/zzzz-yaof-lan-ip`）

- 修改 LAN 地址为 `192.168.2.1/24`（仅在为空或 OpenWrt 默认 `192.168.1.1` 时改写，保留用户自定义）。
- 将 WAN 改为静态地址 `192.168.1.2/24`、网关 `192.168.1.1`、DNS `223.5.5.5 223.6.6.6`（仅在 WAN 为默认 DHCP 或已是目标值时改写，其他协议/静态地址保留用户自定义）。
- 将 WAN6 的 DNS 设为阿里公共 IPv6 DNS `2400:3200::1 2400:3200:baba::1` 并关闭 `peerdns`（仅在 dns 为空或已是目标值时写入，其他自定义 DNS 保留）。
- 关闭防火墙软件/硬件流量卸载（`firewall.@defaults[0].flow_offloading=0`、`flow_offloading_hw=0`），避免 Nikki TUN/透明代理流量被卸载绕过。

### Nikki 仅内核 + TUN + fake-ip 参考配置

- 参考片段见 [`examples/nikki-tun-fakeip.yaml`](examples/nikki-tun-fakeip.yaml)（位于 `examples/`，**不会打包进固件，也不会自动启用**）。
- 完整配置模板见 [`examples/nikki-recommended-config.yaml`](examples/nikki-recommended-config.yaml)：基于实际配置脱敏整理，包含锚点、订阅 provider、核心配置、TUN、折衷 sniffer、DNS（fake-ip-filter + nameserver-policy）、proxy-groups、rules（DNS 服务、QUIC 拦截、业务分流、IP 规则与兜底）及 rule-providers；使用前替换 `proxy-providers` 的订阅链接占位与弱口令即可。按 DustinWin 建议，`fakeip-filter_domain` / `trackerslist_domain` 只放在 `dns.fake-ip-filter` 中强制返回真实 IP，并配 `nameserver-policy` 走直连 DNS，不在 `rules` 中引用（模板中保留了注释可选规则）。
- 也可以只把其中的 `dns` / `sniffer` / `tun` / `rules` 段合并进现有 mihomo `config.yaml`，保留原有的 `proxies`、`proxy-groups`、`rule-providers`。
- Nikki 仅内核模式不会改动 dnsmasq，需手动配置（LuCI：网络 → DHCP/DNS → 常规设置，DNS 转发填 `127.0.0.1#1053`，勾选“忽略解析文件”）：
```sh
uci set dhcp.@dnsmasq[0].noresolv='1'
uci -q delete dhcp.@dnsmasq[0].server
uci add_list dhcp.@dnsmasq[0].server='127.0.0.1#1053'
uci commit dhcp
/etc/init.d/dnsmasq restart
```
- 验证：`nslookup baidu.com 192.168.2.1` 返回 `198.18.x.x` 即 fake-ip 生效；保持防火墙软件/硬件流量卸载关闭。
- IPv6 fake-ip 使用 `fake-ip-range6: 2001:2::/48`（公网基准测试段），不要用 ULA（如 `fdfe:dcba:9876::/64`），否则浏览器会把 fake-ip 当作局域网地址并触发“访问本地网络”权限提示。
- `tun.route-exclude-address-set: [cn_ip]` 可让 `cn_ip` 规则集内的目标 IP 在 nftables 层绕过 TUN，减少 mihomo 连接数；它引用的是 `rule-providers` 中的规则集名（`behavior: ipcidr`），不是手动创建的 nft set，且需 `auto-route` + `auto-redirect` + nftables，不能同时配置 `routing-mark`。可直接使用 `MetaCubeX/meta-rules-dat` 的 `geo/geoip/cn.mrs`（`format: mrs`，同时包含国内 IPv4 与 IPv6 CIDR，单个规则集即可覆盖双栈）；GitHub 直连失败时给规则集配置 `proxy` 或改用 `gh-proxy` 镜像地址。
- `tun.strict-route` 在路由器 + LAN 场景建议保持 `false`：Linux 下 mihomo 的 `strict-route` 只对 TUN 未配置的地址族下发不可达/reject 规则。mihomo 启动时 `verifyIP6()` 若发现系统没有全局 IPv6 地址（常见于 Nikki 早于 WAN6 获取前缀启动），会清空 `inet6-address` 让 TUN 仅启用 IPv4；此时 `strict-route: true` 会在 nftables 的 `output` / `prerouting` 链 reject 所有 IPv6（DHCPv6-PD、RA、LAN 转发均被拦截），表现为 LAN 无法获取 IPv6 前缀/地址。关闭 `strict-route` 即可；若必须开启，需保证 Nikki 在 WAN6 拿到全局 IPv6 后再启动，或给 Nikki 核心设置环境变量 `SKIP_SYSTEM_IPV6_CHECK=1` 让 TUN 始终配置 `inet6-address`（Nikki 界面「环境变量」里的「跳过系统 IPv6 检查」复选框，对应 UCI `nikki.procd.env_skip_system_ipv6_check='1'`，由 Nikki 以 `SKIP_SYSTEM_IPV6_CHECK` 环境变量传给核心；它不是 mihomo 配置项，YAML 中无需也无法配置，不受启动时序影响；也可用 `uci set nikki.config.start_delay='60'` 在开机时延迟启动，仅开机生效且需大于 WAN6 就绪耗时，不如前两者可靠）。
- 示例中包含 `sniffer` 参考配置（**fake-ip 模式下可选，模板默认 `enable: false` 省 CPU**）：fake-ip 域名自带域名映射，无需嗅探；关闭后 fake-ip-filter 中 real-ip 的域名（如 `cn_domain`、`direct-domain`）只能按 IP/GEOIP 规则匹配。如需对 real-ip 域名/硬编码 IP 连接还原域名参与规则匹配，把 `enable` 改为 `true` 并采用折衷参数：`force-dns-mapping: false`、`parse-pure-ip: true`、`override-destination: false`，仅 `sniff.HTTP.override-destination: true`。这样纯 IP 连接可写入 `SniffHost` 参与规则匹配，但不替换目标/重新解析，避免掉速。`skip-domain` 只接受域名通配（如 `+.mijia.cloud`），不能写规则语法；若需代理端按域名远端解析，再考虑全局 `override-destination: true`。
- `skip-domain` 与 `fake-ip-filter` 是两层：前者决定嗅探结果是否采用（命中则丢弃嗅探出的域名、退回纯 IP 规则），后者决定 DNS 返回假 IP 还是真 IP。很多模板把 real-ip 域名同步抄进 `skip-domain`，适用于那些本来只按 IP/直连处理或 SNI 异常易误判的域名；但若想对 real-ip 域名按域名规则精准分流，就不应把它们放进 `skip-domain`。
- TCP Keep Alive 按 Nikki FAQ 建议：`keep-alive-interval: 15`、`keep-alive-idle: 600`、`disable-keep-alive: false`，可缓解 iPhone 等设备在透明代理下高耗电；若代理服务端会较早断开空闲连接，可把 `keep-alive-idle` 降到 `300` 左右。

### 构建流程

- 仅保留单个 R2S 构建工作流 `R2S-OpenWrt.yml`（已合并原矩阵工作流），移除 X86 / R2C / R3S / R4S 及缓存清理工作流。
- `scripts/build.sh` 仅支持 `rockchip` 目标。

## 构建

### GitHub Actions

Actions 页面手动运行 **R2S-OpenWrt**，可填 `version`（如 `25.12`、`25.12.7` 或 `latest`）。产物发布到本仓库 Releases，文件名形如：

```
YAOF-nanopi-r2s-<版本>-<日期>-ext4-sysupgrade.img.gz
YAOF-nanopi-r2s-<版本>-<日期>-squashfs-sysupgrade.img.gz
```

### 上游比对

- 工作流 `Compare-Upstream.yml`（手动运行或每周一北京时间 09:00 自动运行）会克隆 `QiuSimons/YAOF` 的 `25.12` 分支，与本仓库比对：
  - 上游最近提交；
  - `profiles/packages.common` / `packages.rockchip` 中上游新增、本地已排除、本地自定义的包，列出建议评估合入的包；
  - 文件差异概览（哪些文件与上游不同、哪些仅上游存在）。
- 报告输出在 Actions 运行摘要（Summary）和 Artifact `upstream-compare-report` 中；本地也可运行：
```sh
git clone --depth 50 --branch 25.12 https://github.com/QiuSimons/YAOF.git /tmp/upstream
python3 scripts/compare-upstream.py /tmp/upstream 20 "QiuSimons/YAOF@25.12"
```
- 该工作流只读比对，不会触发固件构建。

### 本地构建（Linux / WSL）

```sh
./scripts/build.sh rockchip armv8 friendlyarm_nanopi-r2s packages.rockchip latest
```

产物输出到 `artifact/`。

## 下载

- [Releases](https://github.com/jsbianxiang/YAOF-R2S/releases)

## 默认网络

- LAN：`192.168.2.1/24`（管理地址 `http://192.168.2.1`）
- WAN：静态 `192.168.1.2/24`，网关 `192.168.1.1`（光猫），DNS `223.5.5.5 223.6.6.6`
- WAN6：DNS `2400:3200::1 2400:3200:baba::1`（`peerdns=0`，保留原生 IPv6 直通）

## 许可

- 本项目基于 [QiuSimons/YAOF](https://github.com/QiuSimons/YAOF)，遵循 GPL-3.0，见 `LICENSE`；本仓库的修改部分同样以 GPL-3.0 发布。

## 致谢上游

- 感谢 [QiuSimons/YAOF](https://github.com/QiuSimons/YAOF)：本仓库的构建框架、`scripts/`、`profiles/` 与包列表均来自该项目，感谢 QiuSimons 及上游贡献者的持续维护。
- 感谢 [QiuSimons/OpenWrt-Add](https://github.com/QiuSimons/OpenWrt-Add)：提供预编译 APK 签名源及 Nikki、mihomo、FlowCone、SQM、Bandix、AppDPI 等插件包。
- 感谢 [OpenWrt](https://openwrt.org/)：提供官方 ImageBuilder 与开源固件基础。
- 同时感谢上游 README 致谢的 [ImmortalWrt](https://github.com/immortalwrt)、[coolsnowwolf](https://github.com/coolsnowwolf)、[Lienol](https://github.com/Lienol)、[NoTengoBattery](https://github.com/NoTengoBattery)、[tty228](https://github.com/tty228)、[destan19](https://github.com/destan19)、[jerrykuku](https://github.com/jerrykuku)、[lisaac](https://github.com/lisaac)、[rufengsuixing](https://github.com/rufengsuixing)、[ElonH](https://github.com/ElonH)、[NateLol](https://github.com/NateLol)、[kiddin9](https://github.com/kiddin9)、[AmadeusGhost](https://github.com/AmadeusGhost)、[1715173329](https://github.com/1715173329)、[vernesong](https://github.com/vernesong) 等开源项目与作者。
