<div align="center">

# YAOF-R2S

**NanoPi R2S · OpenWrt 25.12 · Nikki（mihomo Meta）· TUN + fake-ip · 双栈 IPv6**

基于 [QiuSimons/YAOF](https://github.com/QiuSimons/YAOF) 的个人精简定制固件，**仅面向 NanoPi R2S**（`rockchip/armv8`，`friendlyarm_nanopi-r2s`），独立仓库、独立历史，用于精简维护自己的固件定制。

固件由 OpenWrt 官方 ImageBuilder 与 [QiuSimons/OpenWrt-Add](https://github.com/QiuSimons/OpenWrt-Add) 预编译 APK 签名源组装。

<p>
  <a href="https://github.com/jsbianxiang/YAOF-R2S/actions/workflows/R2S-OpenWrt.yml"><img src="https://img.shields.io/github/actions/workflow/status/jsbianxiang/YAOF-R2S/R2S-OpenWrt.yml?branch=main&style=for-the-badge&label=R2S%20Build&logo=githubactions&logoColor=white" alt="R2S Build"></a>
  <a href="https://github.com/jsbianxiang/YAOF-R2S/releases"><img src="https://img.shields.io/github/v/release/jsbianxiang/YAOF-R2S?style=for-the-badge&label=Release&logo=github&logoColor=white" alt="Release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-blue?style=for-the-badge" alt="License GPL-3.0"></a>
  <a href="https://github.com/jsbianxiang/YAOF-R2S/commits/main"><img src="https://img.shields.io/github/last-commit/jsbianxiang/YAOF-R2S?style=for-the-badge&logo=git&logoColor=white" alt="Last Commit"></a>
</p>
<p>
  <img src="https://img.shields.io/badge/Device-NanoPi%20R2S-ff6f00?style=for-the-badge" alt="NanoPi R2S">
  <img src="https://img.shields.io/badge/OpenWrt-25.12-00b5e2?style=for-the-badge&logo=openwrt&logoColor=white" alt="OpenWrt 25.12">
  <img src="https://img.shields.io/badge/Core-mihomo%20Meta-6f42c1?style=for-the-badge&logo=go&logoColor=white" alt="mihomo Meta">
  <img src="https://img.shields.io/badge/Mode-TUN%20%2B%20fake--ip-00a88f?style=for-the-badge" alt="TUN + fake-ip">
</p>

</div>

---

## 核心特性

| 维度 | 配置 |
| --- | --- |
| **目标设备** | NanoPi R2S（`rockchip/armv8`，`friendlyarm_nanopi-r2s`） |
| **系统基线** | OpenWrt 25.12 · 官方 ImageBuilder · APK 签名源 |
| **代理栈** | Nikki 仅内核 + mihomo Meta · TUN（`stack: mips`）+ fake-ip 双栈 |
| **网络基线** | LAN `192.168.2.1/24` · WAN 静态 `192.168.1.2/24` · WAN6 原生 IPv6 直通 |
| **关键约束** | 关闭防火墙流量卸载 · `strict-route: false` · 跳过系统 IPv6 检查 · dnsmasq 转发 `127.0.0.1#1053` + 忽略解析文件 |
| **队列管理** | SQM（`cake`，`eth0`）防 bufferbloat · 与 BBR、Nikki TUN 共存 |
| **配置模板** | [`examples/nikki-recommended-config.yaml`](examples/nikki-recommended-config.yaml) · [`examples/nikki-tun-fakeip.yaml`](examples/nikki-tun-fakeip.yaml) |

## 网络拓扑

```mermaid
flowchart LR
    MODEM["光猫<br/>PPPoE 拨号 · IPv6-PD"]
    LAN["LAN 客户端<br/>192.168.2.0/24 · RA / DHCPv6"]

    subgraph R2S["NanoPi R2S · OpenWrt 25.12"]
        DNS["dnsmasq :53<br/>forward → 127.0.0.1#1053"]
        MH["mihomo Meta（仅内核）<br/>DNS :1053 · fake-ip 双栈"]
        TUN["TUN utun0<br/>auto-route + auto-redirect"]
        RULES["rules / rule-providers<br/>cn_ip 绕过 · 业务分流"]
        DNS --> MH --> TUN --> RULES
    end

    PROXY["代理节点<br/>proxy-providers"]
    NET["Internet"]

    LAN -->|"DNS :53"| DNS
    LAN <-->|"IPv4 / IPv6"| TUN
    MODEM <-->|"WAN eth0 · 192.168.1.2/24<br/>WAN6 · DHCPv6 / RA"| R2S
    RULES -->|"DIRECT"| MODEM
    RULES -->|"PROXY"| PROXY --> NET
    RULES --> NET
```

### 默认网络

| 接口 | 配置 |
| --- | --- |
| LAN | `192.168.2.1/24`（管理地址 `http://192.168.2.1`） |
| WAN | 静态 `192.168.1.2/24`，网关 `192.168.1.1`（光猫），DNS `223.5.5.5 223.6.6.6` |
| WAN6 | DNS `2400:3200::1 2400:3200:baba::1`（`peerdns=0`，保留原生 IPv6 直通） |

## 与上游的差异

### 预装包（`profiles/packages.common`）

- 取消上游预装（用上游同款 `-包名` 写法保留在原位并注释原因，中文包同步排除）：
  - 代理/网络替代方案与冗余服务：`daeuniverse`、`flowcone`（eBPF 分流，与 Nikki 二选一）、`homeproxy`、`vmlinux-btf`（eBPF 专用 BTF，Nikki TUN 不需要）、`appdpi`（DPI 后台吃 CPU，分流已由 mihomo 规则完成）、`ap-modem`、`ecmp-optimizer`、`natmapt`、`vc100`、`3cat`、`airconnect`、`ddns` + `ddns-scripts-cloudflare`、`upnp`。
  - 高依赖/非刚需工具：`bandix`（带宽监控与 SQM 重叠，且依赖链会拉入 `zoneinfo-all` 数十 MB 全球时区库）、`partexp`（一次性扩容工具却依赖 `parted`/`btrfs-progs`/`e2fsprogs`/`f2fs-tools` 等；确需扩容可临时 `apk add luci-app-partexp` 用后 `apk del` 卸载）、USB 网络共享 4 件套（`kmod-usb-net-cdc-ether`、`kmod-usb-net-ipheth`、`kmod-usb-net-rndis`、`usbmuxd`）。
  - 以上均同步排除对应 `luci-i18n-*-zh-cn`。
- 用户自定义预装：`mihomo-meta`（锁定 mihomo 正式版内核）并 `-mihomo-alpha`（排除 alpha）、`openssh-sftp-server`（配合 Dropbear 提供 SFTP）。
- 保留：Nikki、SQM、ARP 绑定、ZeroTier、WireGuard + qrencode、Filemanager、ethtool、BBR、zram（1GB 内存防 OOM 保护项）、`kmod-fs-f2fs`、`system-addon`（网卡 GRO/缓冲与 zram 调优）、Vantage 界面与主题、PWM 风扇等。

### 开机默认脚本（`files/etc/uci-defaults/zzzz-yaof-lan-ip`）

- 修改 LAN 地址为 `192.168.2.1/24`（仅在为空或 OpenWrt 默认 `192.168.1.1` 时改写，保留用户自定义）。
- 将 WAN 改为静态地址 `192.168.1.2/24`、网关 `192.168.1.1`、DNS `223.5.5.5 223.6.6.6`（仅在 WAN 为默认 DHCP 或已是目标值时改写，其他协议/静态地址保留用户自定义）。
- 将 WAN6 的 DNS 设为阿里公共 IPv6 DNS `2400:3200::1 2400:3200:baba::1` 并关闭 `peerdns`（仅在 dns 为空或已是目标值时写入，其他自定义 DNS 保留）。
- 关闭防火墙软件/硬件流量卸载（`firewall.@defaults[0].flow_offloading=0`、`flow_offloading_hw=0`），避免 Nikki TUN/透明代理流量被卸载绕过。

### Nikki 仅内核 + TUN + fake-ip 参考配置

> [!IMPORTANT]
> 模板中的 `proxy-providers` 订阅链接为占位符，`authentication`、`secret`、`external-controller` 为弱口令，使用前务必替换；`examples/` 下的文件**不会打包进固件，也不会自动启用**。

- 参考片段见 [`examples/nikki-tun-fakeip.yaml`](examples/nikki-tun-fakeip.yaml)。
- 完整配置模板见 [`examples/nikki-recommended-config.yaml`](examples/nikki-recommended-config.yaml)：基于实际配置脱敏整理，包含锚点、订阅 provider、核心配置、TUN、折衷 sniffer、DNS（fake-ip-filter + nameserver-policy）、proxy-groups、rules（DNS 服务、QUIC 拦截、业务分流、IP 规则与兜底）及 rule-providers；使用前替换 `proxy-providers` 的订阅链接占位与弱口令即可。按 DustinWin 建议，`fakeip-filter_domain` / `trackerslist_domain` 只放在 `dns.fake-ip-filter` 中强制返回真实 IP，并配 `nameserver-policy` 走直连 DNS，不在 `rules` 中引用（模板中保留了注释可选规则）。
- 也可以只把其中的 `dns` / `sniffer` / `tun` / `rules` 段合并进现有 mihomo `config.yaml`，保留原有的 `proxies`、`proxy-groups`、`rule-providers`。
- 模板 `tun` 段已按官方源码 `RawTun` 补全全部参数及注释（含 Wiki 未列出的 `icmp-timeout` 默认 10s、`disable-icmp-forwarding`、源/目的端口排除、`auto-redirect` mark 与 iproute2 索引参数、`loopback-address` 等）。注意：`route-address-set` 与 `route-exclude-address-set` 任一非空即占用全局路由标记，不可再开顶层 `routing-mark`；`include-interface`/`exclude-interface` 互斥且切勿照抄示例写 `eth0`/`eth1`（会断 LAN 代理）；TUN 的 IPv4 地址由 `dns.fake-ip-range` 派生，不支持 `inet4-address`；旧写法 `inet4-route-address` 等已废弃，统一用 `route-address`/`route-exclude-address`。
- Nikki 仅内核模式**不会改动 dnsmasq**，必须手动配置（LuCI：网络 → DHCP/DNS → 常规设置，DNS 转发填 `127.0.0.1#1053`，勾选“忽略解析文件”）：

```sh
uci set dhcp.@dnsmasq[0].noresolv='1'
uci -q delete dhcp.@dnsmasq[0].server
uci add_list dhcp.@dnsmasq[0].server='127.0.0.1#1053'
uci commit dhcp
/etc/init.d/dnsmasq restart
```

- dnsmasq「限制」页（新版 DNS 页面的“限制”标签）建议：最大 EDNS0 数据包大小 `1232`、最大并发查询数 `150`、DNS 查询缓存大小 `1000`–`2000`、最小缓存 TTL `0`、最大缓存 TTL `3600`；单实例转发 mihomo 不需要“添加服务器实例”。其中**最小缓存 TTL 不要用 60**：mihomo fake-ip 的 A/AAAA 记录 TTL 仅 1 秒，dnsmasq 强制延长到 60 秒会把 fake-ip 及短 TTL 记录缓存过久，mihomo 重启/切换配置时可能留下失效 fake-ip 缓存；mihomo 自身已有 DNS 缓存，dnsmasq 只需透传 TTL。对应 UCI：

```sh
uci set dhcp.@dnsmasq[0].ednspacket_max='1232'
uci set dhcp.@dnsmasq[0].dnsforwardmax='150'
uci set dhcp.@dnsmasq[0].cachesize='2000'
uci -q delete dhcp.@dnsmasq[0].min_cache_ttl
uci set dhcp.@dnsmasq[0].max_cache_ttl='3600'
uci commit dhcp
/etc/init.d/dnsmasq restart
```

> [!TIP]
> 验证：`nslookup baidu.com 192.168.2.1` 返回 `198.18.x.x` 即 fake-ip 生效；保持防火墙软件/硬件流量卸载关闭。

- IPv6 fake-ip 使用 `fake-ip-range6: 2001:2::/48`（公网基准测试段），不要用 ULA（如 `fdfe:dcba:9876::/64`），否则浏览器会把 fake-ip 当作局域网地址并触发“访问本地网络”权限提示。
- `tun.route-exclude-address-set: [cn_ip]` 可让 `cn_ip` 规则集内的目标 IP 在 nftables 层绕过 TUN，减少 mihomo 连接数；它引用的是 `rule-providers` 中的规则集名（`behavior: ipcidr`），不是手动创建的 nft set，且需 `auto-route` + `auto-redirect` + nftables，不能同时配置 `routing-mark`。可直接使用 `MetaCubeX/meta-rules-dat` 的 `geo/geoip/cn.mrs`（`format: mrs`，同时包含国内 IPv4 与 IPv6 CIDR，单个规则集即可覆盖双栈）；GitHub 直连失败时给规则集配置 `proxy` 或改用 `gh-proxy` 镜像地址。

> [!WARNING]
> `tun.strict-route` 在路由器 + LAN 场景建议保持 `false`：Linux 下 mihomo 的 `strict-route` 只对 TUN 未配置的地址族下发不可达/reject 规则。mihomo 启动时 `verifyIP6()` 若发现系统没有全局 IPv6 地址（常见于 Nikki 早于 WAN6 获取前缀启动），会清空 `inet6-address` 让 TUN 仅启用 IPv4；此时 `strict-route: true` 会在 nftables 的 `output` / `prerouting` 链 reject 所有 IPv6（DHCPv6-PD、RA、LAN 转发均被拦截），表现为 LAN 无法获取 IPv6 前缀/地址。关闭 `strict-route` 即可；若必须开启，需保证 Nikki 在 WAN6 拿到全局 IPv6 后再启动，或给 Nikki 核心设置环境变量 `SKIP_SYSTEM_IPV6_CHECK=1` 让 TUN 始终配置 `inet6-address`（Nikki 界面「环境变量」里的「跳过系统 IPv6 检查」复选框，对应 UCI `nikki.procd.env_skip_system_ipv6_check='1'`，由 Nikki 以 `SKIP_SYSTEM_IPV6_CHECK` 环境变量传给核心；它不是 mihomo 配置项，YAML 中无需也无法配置，不受启动时序影响；也可用 `uci set nikki.config.start_delay='60'` 在开机时延迟启动，仅开机生效且需大于 WAN6 就绪耗时，不如前两者可靠）。

- 示例中包含 `sniffer` 参考配置（**fake-ip 模式下可选，模板默认 `enable: false` 省 CPU**）：fake-ip 域名自带域名映射，无需嗅探；real-ip 域名（如 `cn_domain`）经 mihomo DNS 应答时，`withMapping` 会按记录 TTL 缓存「真实 IP→域名」，TUN 进包时 `preHandleMetadata` 查完 fake-ip 池会再查这张表还原 `Host`（多数仍能命中域名直连规则）；仅当缓存 TTL 过期/LRU 淘汰、共享 CDN IP 被后查的其他域名覆盖或客户端自建 DoH 绕过 mihomo DNS 时 `Host` 才为空、退回 IP/GEOIP 规则（因此 `direct-domain` 刻意放在 `fake-ip` 而非 `real-ip`，靠一对一假 IP 映射保证直连规则稳定命中）。另注：`dns-hijack` 的 `any:53` 与 `tcp://any:53` 在源码中均解析为 `0.0.0.0:53` 且等效重复，单条即可同时劫持 IPv4/IPv6 的 UDP+TCP 53；`fake-ip` 域名的 HTTPS/SVCB(TYPE65) 查询在 mihomo 本地直接返回空应答、不发往上游（`disable-qtype-65` 只对 `real-ip` 上游查询有意义）。模板已预置参数（`force-dns-mapping: false`、`parse-pure-ip: true`、`override-destination: true`），如需对纯 IP/硬编码 IP/纯 IPv6 连接还原域名并交由代理端远端解析，**只需把 `enable` 改为 `true`**。机制说明：因 `force-dns-mapping: false`，已带 fake-ip 域名的连接不会被二次嗅探（不耗额外 CPU，也不会被重解析目标 IP）；只对纯 IP 连接嗅探，且因 `override-destination: true` 会把 `Host` 替换为嗅探域名并清空 `DstIP`（代理出站目标地址只取 `Host`/`DstIP`、不看 `SniffHost`），使代理服务器收到域名并远端解析；代价是这类纯 IP 连接若最终走 `DIRECT`，路由器需重新解析一次该域名。`skip-domain` 只接受域名通配（如 `+.mijia.cloud`），不能写规则语法。

- 模板 `dns` 段已按源码 `RawDNS` 补全全部参数注释（含 Wiki 未列出的 `cache-max-size` 默认 4096、`fake-ip-disable-mapping` 须保持 `false`、`listen-routing-mark`）。双栈参数已显式配置 **`ipv6-timeout: 300`**：注意单位为**毫秒 ms**（默认 100ms），仅在内部双栈并发解析域名目标时控制拿到 A 后最多等待 AAAA 的时间窗，**不影响 fake-ip 下 AAAA 查询即时返回 fake-ip6**；设为 300ms 可减少 AAAA 稍慢被提前放弃的情况。`prefer-h3` 与 `respect-rules: true` 按官方建议保持互斥（`prefer-h3: false`）；`proxy-server-nameserver-policy`（节点域名污染时定向走境外 DNS 的模板）已注释备好。

- 自举 DNS `default-nameserver` 已升级为纯 IP 加密组合（`https://223.5.5.5/dns-query` 阿里 DoH + `tls://1.12.12.12:853` 腾讯 DoT，均已实测证书 IP SAN 匹配与查询正常）：既满足官方「必须为纯 IP 地址」的硬性校验（无需域名二次自举），又用 TLS 加密防运营商劫持 UDP 53 篡改境外 DoH 服务器域名的解析结果；刻意不混入 UDP 明文 DNS（并发查询时污染应答先到先赢，会抵消加密防污染效果）。

- `rules` 段经源码级核查（对照 mihomo `Meta` 分支 `rule_set.go` / `ipcidr_strategy.go` / `tunnel.go`）：UDP 443 非中国 QUIC 拦截中的 `RULE-SET,cn_ip,no-resolve` **必须带 `no-resolve`**，否则 fake-ip 连接（进 TUN 时 `DstIP` 已被清空）会对每个境外域名先做一次本机真实 DNS 解析，既拖慢秒拒回退 TCP，又可能因解析污染出国内 IP 而漏拦；国内域名已被前一条 `NOT,cn_domain` 排除，纯 IP 连接自带真实 `DstIP` 不受影响。`fake-ip-filter` 中 `direct-domain` 设为 `fake-ip`，避免默认关闭 sniffer 时真实 IP 连接 `Host` 为空导致直连规则落空（境外 CDN IP 的直连条目掉进漏网之鱼）。注意：UDP 443 一刀切也会顺带拦截境外 WebRTC/语音视频在 443 端口的 UDP 流量（国内 `cn_ip` 不受影响），属于强制回退 TCP 的预期取舍；不要自行把规则追加到 `MATCH,漏网之鱼` 之后（永不命中）。

#### 混合订阅（部分节点仅 IPv4 落地 / 部分支持双栈）的兼容机制

订阅里的节点有的只能拨 IPv4 目标、有的支持 IPv6 双栈落地时，**常规 `generate_204` 测速测不出这个区别**（因为测速请求的是域名，服务端能代理解析）。要分清两条路径：

1. **走域名的连接（fake-ip 正常命中）：天然兼容，无需处理**。mihomo 把域名透传给代理服务端远端解析，IPv4-only 节点自动拨 IPv4 目标、双栈节点按服务端策略拨 IPv4/IPv6，IPv6 fake-ip（`2001:2::/48`）不会导致 IPv4-only 节点失败。
2. **纯 IPv6 字面量目标（无域名）：IPv4-only 节点的唯一雷区**。来源通常是客户端开启了浏览器“安全 DNS (DoH)”绕过路由器 dnsmasq 拿到真实海外 AAAA、或海外 real-ip 域名解析出了真实 IPv6。此时流量进 TUN 只有 IPv6 地址没有域名，匹配不上域名规则，会被硬塞给代理节点去连 IPv6 字面量。模板的处理组合：
   - **Provider 入口偏好**：`proxy-providers` 的 `override` 设了 `ip-version: ipv4-prefer`，节点 `server` 域名为双栈时优先走 IPv4 连节点入口（TCP 并发解析、IPv4 不可达自动回退 IPv6），规避国内 IPv6 国际链路绕路问题，与落地双栈能力互不冲突。
   - **`IPv6 出口` 策略组 + `IP-CIDR6` 兜底规则**：`rules` 在 `cn_ip`（国内 v4/v6 直连）之后、`MATCH` 之前加了 `IP-CIDR6,::/0,IPv6 出口,no-resolve`，把非国内且未还原出域名的纯 IPv6 连接单独交给 **`IPv6 出口`** 组（默认跟随 `默认代理`），避免它掉进 `漏网之鱼` 随机选中 IPv4-only 节点。遇到此类连接超时，可在面板把 `IPv6 出口` 手动选到确认支持 IPv6 落地的双栈节点上。
   - **推荐进阶解法——开启 Sniffer**：把 `sniffer.enable` 改为 `true`（已预置 `override-destination: true` + `force-dns-mapping: false`），通过 TLS/QUIC SNI 把纯 IPv6 连接还原出域名并替换目标为域名（清空原 IPv6 字面量 IP），使其命中域名规则且发给代理服务端的是域名而非纯 IPv6 地址，由服务端远端解析出 A 记录走 IPv4，IPv4-only 落地节点也能正常工作；`IP-CIDR6` 只兜住少数嗅探不出域名（如 ECH 加密 ClientHello）的连接。
3. **订阅显示名与专属组**：模板节点前缀为 `[主订阅] ` / `[备订阅] `（对应 `provider1` / `provider2`），顶层策略组也有同名的 **`主订阅`** / **`备订阅`** 专属自动测速组（只测速对应订阅），各地区「XX自动 / XX故转」子组默认双订阅混测自动择优。手动「XX策略」组经 `Anchor_HS` 带上了双订阅 `use` 与各组地区 `filter`：候选列表前两项仍是 `[XX自动, XX故转]` 子组，后面直接平铺该地区匹配 `filter` 的原始节点，方便在面板手动钉死具体节点（若只想保留两个子组，删掉 `Anchor_HS` 的 `use` 字段即可）。

#### 链式代理脱敏示例（`proxies` 的 `🇺🇸链式代理` + `链式前置` 组）

- 模板预置了一个可照抄的链式落地骨架：静态节点 `🇺🇸链式代理` 通过 `dialer-proxy: 链式前置` 先经 **`链式前置`** select 组（从 `provider1` 按 `Anchor_AL` 过滤挑选）中转，再连接落地出口；节点名已加入 `Anchor_PG`/`OP`/`LD` 三个候选列表末尾（不影响默认首选）。
- **示例值不可直接连接**：`server: 192.0.2.10`（RFC 5737 文档保留段）、`port: 12345` 与账号密码全是占位，使用前请替换成你自己的落地节点参数（`type` 也可换 `socks5`/`ss`/`vmess` 等），替换前不要在面板选中它；若不用链式代理，删除该节点与 `链式前置` 组并同步从三个候选列表中移除即可。

#### 防手机「私人 DNS」绕过（853 拦截 + 嗅探兜底两层配合）

- **主力：`rules` 默认启用 `- DST-PORT,853,REJECT`**（放在 DNS 服务规则之后、`MATCH` 之前）：`DST-PORT` 只比对端口、不区分协议，一条同时拦截 TCP 853（DoT）和 UDP 853（DoQ）。用 `REJECT` 立即拒绝而非 `DROP` 超时，让手机「自动」模式私人 DNS 快速回落到路由器 53 端口，经 TUN `dns-hijack` 进入 mihomo fake-ip。它不影响 mihomo 自身 `default-nameserver` 里的 `tls://1.12.12.12:853`（自举走直连拨号，不进 TUN 入站规则链）。如不希望禁止 DoT/DoQ，注释该行即可。
- **手机端必须配合设为「自动」或「关闭」**：若设为「指定私人 DNS 服务商主机名（严格模式）」，安卓在 853 被断后会判定无网络、**不会回落 53**（国产 ROM 无「自动」选项时选「关闭」）。
- **第二道防线（可选开启嗅探 `enable: true`，参数已预置方案 A）**：853 拦不住浏览器/App 在 443 上的自建 DoH（DoH3 也可能被 UDP 443 规则回退 TCP）；这类连接拿到真实 IP 进 TUN 后 `Host` 为空，开启 `sniffer` 后靠预置的 `parse-pure-ip: true` + `force-dns-mapping: false` + `override-destination: true` 嗅探 TLS/HTTP SNI 还原域名并交给代理远端解析（走 DIRECT 的纯 IP 嗅探域名会本地重解析一次）。**不要把 853 加进 `sniff.TLS.ports`**（只能嗅出 DoT 服务器自己的名字，解不开隧道）。已知边界：若浏览器经自建 DoH 拿到 **ECH 公钥**加密了 ClientHello 真实 SNI，嗅探无法还原——因此源头拦截 853 + 手机改回自动/关闭才是根本解法。

#### 嗅探与 STUN/Tracker 解析的实测取舍

- **嗅探默认 `enable: false`**：源码 `shouldOverride` 仅在「`parse-pure-ip: true` 遇纯 IP / `force-dns-mapping: true` 遇映射域名 / 命中 `force-domain`」三种条件下触发嗅探；若把 `enable` 改为 `true` 却把 `parse-pure-ip` 与 `force-dns-mapping` 都设为 `false` 且 `force-domain` 为空，嗅探一次也不会执行（等效关闭），所以无需开 `enable: true` 追求假安全感。
- **`nameserver-policy` 默认不指定 `fakeip-filter_domain` / `trackerslist_domain`**（已注释备好）：这样这两个集合中未与 `geolocation-!cn`/`cn_domain` 重叠的域名落到默认 `nameserver`（境外 DoH 代理解析），实测拿到干净无污染的真实 IP 对 BT tracker 与海外 STUN 更稳；国内 `cn_domain`（如 `stun.qq.com`）仍命中 `cn_domain → *Anchor_Direct_DNS` 走国内 DoH。若希望非重叠 STUN 也走国内 DoH 就近解析，取消那两行注释即可（位置保持在 `geolocation-!cn`/`cn_domain` 之前）。
- `skip-domain` 与 `fake-ip-filter` 是两层：前者决定嗅探结果是否采用（命中则丢弃嗅探出的域名、退回纯 IP 规则），后者决定 DNS 返回假 IP 还是真 IP。很多模板把 real-ip 域名同步抄进 `skip-domain`，适用于那些本来只按 IP/直连处理或 SNI 异常易误判的域名；但若想对 real-ip 域名按域名规则精准分流，就不应把它们放进 `skip-domain`。
- TCP Keep Alive 按 Nikki FAQ 建议：`keep-alive-interval: 15`、`keep-alive-idle: 600`、`disable-keep-alive: false`，可缓解 iPhone 等设备在透明代理下高耗电；若代理服务端会较早断开空闲连接，可把 `keep-alive-idle` 降到 `300` 左右。

#### 实验性配置（`experimental`）

```yaml
experimental:
  quic-go-disable-gso: false
  quic-go-disable-ecn: true
  dialer-ip4p-convert: false
```

| 配置项 | 作用 | R2S 建议 |
| --- | --- | --- |
| `quic-go-disable-gso` | 关闭 quic-go 的 UDP GSO（通用分段卸载），规避 Linux 6.6 上 Hysteria2 / TUIC 等 QUIC 节点断流 | **保持 `false`**：开启后改由 CPU 逐包发送，R2S 四核 A53 在高速下 CPU 占用上升且可能略降速；仅当 `uname -r` 为 6.6 且 QUIC 节点断流时改 `true`，内核 6.12 / 5.15 不需要。与 Nikki 环境变量 `QUIC_GO_DISABLE_GSO` 等效 |
| `quic-go-disable-ecn` | 关闭 QUIC 的 ECN（显式拥塞通知） | **保持 `true`**：家庭宽带路径对 ECN 支持参差不齐，ECN 收益有限、兼容性优先。与 Nikki 环境变量 `QUIC_GO_DISABLE_ECN` 等效（界面复选框可不勾，以 YAML 为准） |
| `dialer-ip4p-convert` | 允许 dialer 把 IPv4 目标转换为 IP4P（IPv4-in-IPv6）地址拨号，用于 464XLAT 类纯 IPv6 接入 | **保持 `false`**：仅纯 IPv6 接入（无原生 IPv4 出站）时用于连接 IPv4 节点；本机 WAN 有 IPv4（CGNAT）+ IPv6 原生直通，无需转换 |

#### TUN 拥塞控制（`tun.congestion-controller`）

mihomo 中多处出现 `congestion-controller`，含义不同，先分清位置：

| 位置 | 作用对象 | 可选值 | 与内核 BBR / SQM 的关系 |
| --- | --- | --- | --- |
| `tun:` 下的 `congestion-controller` | mihomo 用户态 **MIPS 协议栈**（仅 `stack: mips` 生效）作为 TCP 端点与 LAN 客户端之间的连接 | `cubic`（默认）/ `reno` / `bbr` / `bbr3` | 无关，不经过内核 TCP 栈 |
| 代理节点里的 `congestion-controller` | **QUIC 隧道**（TUIC、ShadowQUIC、MASQUE、TrustTunnel）；Hysteria2 固定 bbr，用 `bbr-profile` 调 | TUIC / ShadowQUIC：`cubic` / `new_reno` / `bbr` | 无关，是 QUIC 层拥塞控制 |
| WireGuard / MASQUE 的 `ip-stack.congestion-controller` | 代理内置用户态 IP 栈的 TCP | `cubic` / `reno` / `bbr` / `bbr3` | 无关 |

`tun` 下的写法是 `tun` 的平级字段（不是 `experimental` 里）：

```yaml
tun:
  enable: true
  stack: mips
  # congestion-controller: bbr   # 可选，不写默认 cubic
```

- **R2S 建议保持默认 `cubic`（不写）**：`stack: mips` 时 mihomo 用 `mipstack` 的 TCPForwarder 终结客户端连接，这项拥塞控制只管 **mihomo → LAN 客户端** 的回程（RTT < 1ms、几乎不丢包的本地链路）；客户端上传方向由客户端自己的 TCP 栈决定，mihomo → 代理节点的外层连接走内核 TCP（受 `kmod-tcp-bbr` / `sysctl tcp_congestion_control` 影响）或 QUIC（受节点里的 `congestion-controller` 影响）。普通家庭 LAN 上收益很小，BBR 反而多一点用户态 CPU 开销。
- **可试 `bbr` 的场景**：R2S 与客户端之间是 Wi-Fi 桥接/无线回程，或有明显丢包、高抖动时，回程方向可能更稳；`bbr3`（BBRv3）通常更稳、对竞争更友好，但需当前 mihomo 版本 `mipstack` 支持——若启动报 `invalid TCP congestion control`，退回 `bbr` 或 `cubic`。
- **想提升代理/跨境吞吐抗丢包**，优先级是：节点协议层（TUIC / ShadowQUIC 设 `congestion-controller: bbr`；注意 QUIC 由发送端控制，客户端这项只影响**上传**，下载取决于服务端；ShadowQUIC 可用 `up`/`down` 做 brutal 协商，Hysteria2 用 `bbr-profile: standard/conservative/aggressive`）→ 路由器内核 BBR（`/etc/sysctl.d/99-bbr.conf` 设 `net.ipv4.tcp_congestion_control=bbr`，作用于 mihomo 到代理节点的 TCP 连接）→ SQM（`cake` 按实际带宽限速防 bufferbloat）。三者互不冲突。

#### 仅内核模式运行清单（Nikki 设置 + mihomo 配置）

仅内核（`core_only=1`）时，Nikki 只作为 mihomo 的启动器和管理面板，不再生成 mixin、不配置防火墙/路由/DNS 劫持，也不改 dnsmasq；分流、DNS、TUN 行为全部由 mihomo 配置自身完成。

> [!CAUTION]
> **仅内核模式最容易遗漏的一步：手动配置 dnsmasq 转发到 mihomo 的 `127.0.0.1#1053` 并勾选“忽略解析文件”（`noresolv=1`）。** Nikki 仅内核模式不会替你改 dnsmasq；不改则 LAN 客户端的 DNS 查询不会进入 mihomo 的 fake-ip 与 `nameserver-policy`，表现为 fake-ip 不生效（`nslookup baidu.com 192.168.2.1` 不返回 `198.18.x.x`）、分流异常甚至 DNS 不可用。
>
> ```sh
> uci set dhcp.@dnsmasq[0].noresolv='1'
> uci -q delete dhcp.@dnsmasq[0].server
> uci add_list dhcp.@dnsmasq[0].server='127.0.0.1#1053'
> uci commit dhcp
> /etc/init.d/dnsmasq restart
> ```
>
> 验证：`uci show dhcp.@dnsmasq[0] | grep -E 'noresolv|server'` 应看到 `noresolv='1'` 与 `server='127.0.0.1#1053'`；`nslookup baidu.com 192.168.2.1` 返回 `198.18.x.x` 即生效。另需关闭 OpenWrt 防火墙“DNS 重定向”，避免绕过 dnsmasq。

- **Nikki 仍负责**：拉起 `/usr/libexec/mihomo -d /etc/nikki/run`（日志 `/var/log/nikki/core.log`）；把所选配置文件/订阅复制为 `/etc/nikki/run/config.yaml`（每次启动覆盖，改配置请改 `/etc/nikki/profiles/` 下的源文件或订阅）；`test_profile=1` 时用同一套环境变量执行 `mihomo -t` 校验；`start_delay` 开机延迟、定时重启/清日志、procd rlimit 与 respawn；`fast_reload=1` 时“保存并应用”用 HUP 重载。
- **Nikki 不再负责**：LuCI“混入配置”和“代理配置”页全部不生效（`ipv4_proxy/ipv6_proxy/lan_proxy/router_proxy`、DNS 劫持、访问控制、保留 IP、绕过中国大陆 IP、TUN 等待超时等均为插件透明代理模式功能）；不会把 `tun.auto-route` / `auto-redirect` / `auto-detect-interface` 强制改 `false`；不配置 nftables/路由/DNS 劫持，**也不改 dnsmasq**（必须按上文手动把 dnsmasq 转发到 `127.0.0.1#1053` 并勾选“忽略解析文件”，同时关闭 OpenWrt 防火墙“DNS 重定向”）。
- **环境变量**：`nikki.init` 通过 `procd_append_param env` 传给核心，不受 `core_only` 限制，修改后重启 Nikki 生效：

| 环境变量（Nikki 界面项） | 作用 | 仅内核 + R2S 建议 |
| --- | --- | --- |
| `GOMAXPROCS` | Go 运行时并行线程数，默认 CPU 核数（R2S 4 核） | 留空 |
| `GOMEMLIMIT` | Go 软内存上限（如 `512MiB`），接近时更积极 GC，非硬限制 | 留空；内存吃紧再试 `512MiB` 或 `300MiB` 并观察 CPU |
| `SAFE_PATHS`（安全路径） | 允许配置引用 `/etc/nikki/run` 之外的文件目录（`:` 分隔） | 留空；引用外部规则/UI 文件时再加目录 |
| `DISABLE_LOOPBACK_DETECTOR`（禁用回环检测） | 关闭“出站本地地址:端口 = 新入站源地址:端口”的回环拒绝 | 不勾；仅日志出现 `reject loopback connection` 且部分服务误判（如 B 站直播 UDP）时再开 |
| `QUIC_GO_DISABLE_GSO`（禁用 quic-go 通用分段卸载） | 关闭 quic-go UDP GSO，规避 Linux 6.6 上 Hysteria2 等断流 | 默认不勾；`uname -r` 为 6.6 且 QUIC 节点断流时勾（可能略减速） |
| `QUIC_GO_DISABLE_ECN`（禁用 quic-go 显式拥塞通知） | 关闭 QUIC ECN，规避部分线路 ECN 处理异常 | 可不勾；模板已设 `experimental.quic-go-disable-ecn: true` 等效 |
| `SKIP_SYSTEM_IPV6_CHECK`（跳过系统 IPv6 检查） | 跳过启动时全局 IPv6 检查，始终保留 `inet6-address` 与 `fake-ip-range6` | **勾选**，避免 Nikki 早于 WAN6 启动导致 TUN 退化为仅 IPv4 |

- **Nikki 其他设置建议**：仅核心开启；启动延迟 `0`（配合 `strict-route: false` 或勾选“跳过系统 IPv6 检查”；坚持 `strict-route: true` 且不勾该项时才需要 45–60 秒，且防不了光猫重拨）；检查配置文件开启（启动前 `-t` 校验）；快速重载默认关闭更稳；资源限制保持 `nofile=65536`，地址空间/堆等不要设太低；代理配置页在仅内核下无效，无需配置。
- **mihomo 配置必须自包含**（对照 `examples/nikki-recommended-config.yaml`）：
  - 顶层：`mixed-port: 7890`、`allow-lan: true`、`lan-allowed-ips`、`authentication` + `skip-auth-prefixes`、`external-controller: 0.0.0.0:9090`、`secret`、`external-ui: ui`、`ipv6: true`、`interface-name: eth0`、`geodata-loader: memconservative`、`etag-support: true`、`profile.store-selected/store-fake-ip`、`keep-alive-interval: 15` / `keep-alive-idle: 600` / `disable-keep-alive: false`、`experimental: quic-go-disable-gso: false, quic-go-disable-ecn: true, dialer-ip4p-convert: false`（见上文实验性配置说明）。
  - DNS：`enable: true`、`listen: 0.0.0.0:1053`、`ipv6: true`、`enhanced-mode: fake-ip`、`fake-ip-range: 198.18.0.0/15`、`fake-ip-range6: 2001:2::/48`、`fake-ip-filter-mode: rule`；`fake-ip-filter` 与 `nameserver-policy`（键写 `rule-set:xxx`）按模板配置，`respect-rules: true`。
  - TUN：`enable: true`、`stack: mips`、`auto-route: true`、`auto-redirect: true`、`auto-detect-interface: true`、`dns-mode: hijack`、`dns-hijack: [any:53, tcp://any:53]`、`device: utun0`、`mtu: 9000`、`strict-route: false`、`gso: true`、`inet6-address: [fdfe:dcba:9876::1/126]`、`congestion-controller` 默认不写（`cubic`，见上文 TUN 拥塞控制说明）、`route-exclude-address`（私网/ULA/链路本地）、`route-exclude-address-set: [cn_ip]`（需 `rule-providers` 中 `behavior: ipcidr` 的 `cn_ip`，且不能配 `routing-mark`）；`sniffer` 默认 `enable: false`。
  - `proxy-providers`、`proxy-groups`、`rule-providers`、`rules` 全部自带（最后 `MATCH,<策略组>`），规则集名和策略组名与 YAML 内一致。
- **系统侧与验证**：保持防火墙软件/硬件流量卸载关闭；`nslookup baidu.com 192.168.2.1` 返回 `198.18.x.x` 说明 fake-ip 生效（模板已配 `fake-ip-filter-mode: rule` 与 `cn_domain` real-ip，部分国内域名返回真实 IP 属正常现象）；`ip -6 addr show dev utun0` 应能看到 `fdfe:` 地址（未启用 IPv6 时检查 `SKIP_SYSTEM_IPV6_CHECK` 与 WAN6 前缀）。模板中的 `lan-allowed-ips` 默认收紧为 `127.0.0.0/8`、`192.168.2.0/24` 与 `::1/128`。

#### 刷机后一键配置 / 回滚脚本（`yaof-nikki-setup`）

固件已内置命令行工具 `/usr/sbin/yaof-nikki-setup`。它**不会在首次开机自动执行**（在你还没放订阅配置时强切 dnsmasq 会导致断网），刷完机放好配置后手动运行即可：

1. 先把你的完整 YAML 放进 `/etc/nikki/profiles/`（如 `my-config.yaml`），确保里面已填好订阅链接并改成强口令（模板路径：`/etc/nikki/profiles/my-config.yaml`，权限建议 `chmod 600`）。
2. SSH 登录路由器执行：

```sh
# 启用 Nikki 仅内核模式并接通 dnsmasq（参数也可省略，则用当前已选 profile）
yaof-nikki-setup --enable my-config.yaml

# 查看当前状态
yaof-nikki-setup --status

# 一键回滚：关闭并禁用 Nikki，恢复 dnsmasq 默认直连 DNS（DNS 异常救急用）
yaof-nikki-setup --disable
```

- **安全顺序**：脚本会先写好 Nikki UCI（`core_only=1`、`test_profile=1`、`env_skip_system_ipv6_check=1`、`rlimit_nofile=65536`、`start_delay=0`）并启动 Nikki；**只有确认 mihomo 的 UDP `:1053` 已监听后**，才会把 dnsmasq 切到 `127.0.0.1#1053` 并应用缓存调优参数。
- 若 mihomo 启动失败或配置校验未通过（30 秒内 1053 未监听），脚本**不会切换 dnsmasq**（若此前已切则会自动恢复），打印 `core.log` 末尾日志并以非零码退出，保证 LAN 上网不断；支持 `file:<文件名>`（或纯文件名）以及已下载到本地的 `subscription:<id>`。

### SQM（cake）配置建议

SQM 解决 **bufferbloat（缓冲膨胀）**：下载/上传跑满时延迟飙升、视频通话/游戏卡顿。固件已预装 `luci-app-sqm`（及其 `sqm-scripts`、`tc`、`cake` 等依赖，可用下方命令确认）与中文包；接口选物理 WAN **`eth0`**（不是 `utun0`），路径为 LAN → TUN/Nikki → `eth0` 出口排队。防火墙软件/硬件流量卸载必须保持关闭（`zzzz-yaof-lan-ip` 已设置），否则 qdisc 会被绕过。

以 **签约 100M 下行 / 25M 上行** 电信宽带为例（实测峰值 125M / 27M，先按签约速率留 5% 余量；持续测速确认能稳定跑满峰值时再上调）：

| 项目 | 建议值 |
| --- | --- |
| Interface | `eth0`（R2S WAN 口） |
| Download speed | `95000` kbit/s（签约 100M 的 95%；若持续下载稳定在 125M，可上调到 `118000`） |
| Upload speed | `24000` kbit/s（签约 25M 的 96%；若持续上传稳定在 27M，可填 `25000`） |
| Queue Discipline | `cake` |
| Script | `piece_of_cake.qos`（轻量省心；多设备每台公平可用 `layer_cake.qos`，R2S 上略吃 CPU） |
| Link Layer Adaptation | `Ethernet`（R2S 到光猫是普通以太网；若改为 R2S 自己 PPPoE 拨号则选 `PPPoE`） |
| Per Packet Overhead | `18`（普通以太网；PPPoE 拨号时 `34`） |

LuCI：**网络 → SQM QoS** 勾选 Enable SQM，按上表填写后 Save & Apply。等价 UCI（`sqm.@queue[0]` 不存在时先 `uci set sqm.@queue[0]=queue`）：

```sh
uci set sqm.@queue[0].enabled='1'
uci set sqm.@queue[0].interface='eth0'
uci set sqm.@queue[0].download='95000'
uci set sqm.@queue[0].upload='24000'
uci set sqm.@queue[0].qdisc='cake'
uci set sqm.@queue[0].script='piece_of_cake.qos'
uci set sqm.@queue[0].linklayer='ethernet'
uci set sqm.@queue[0].overhead='18'
uci commit sqm
/etc/init.d/sqm restart
```

- **按“持续速率”而不是峰值填写**：先用本省电信官方测速页（`189.cn` → 宽带测速，或 `speedtest.10000.cn`）或 `speedtest.cn` 选同省电信节点、网线直连 LAN 实测，并以持续下载 30 秒以上的稳定速率为准；`download`/`upload` 取该值的 90%–95%，宁略低不填满。SQM 必须设在真正的瓶颈之下：签约 100M 但测速峰值 125M 多为短时突发/运营商余量，若 ISP 实际按 100M 限速而 SQM 填 `118000`，队列会堆积在光猫/运营商侧，`cake` 就失效了。上传更容易 bufferbloat，`24000`~`25000` 均可，观察满载 `ping` 再微调。
- **验证**：`tc -s qdisc show dev eth0` 与 `tc -s qdisc show dev ifb4eth0` 应看到 `cake`；跑测速/下载占满带宽时 `ping 223.5.5.5` 延迟应基本稳定（不飙到数百毫秒），也可用 Waveform Bufferbloat 测试对比。
- **与 BBR / Nikki 的关系**：SQM 在 `eth0` 队列层整形，内核 BBR（`sysctl net.ipv4.tcp_congestion_control=bbr`）在路由器自身 TCP 端点生效，两者互补不冲突；SQM 与 Nikki TUN 共存，但若开 SQM 后 R2S CPU 偏高或速度上不去，可改 `fq_codel`、降低限速值或关闭 SQM。
- **前置检查**：`apk list --installed | grep -E 'sqm|sched'`、`lsmod | grep -E 'sch_cake|ifb'`；缺少 `cake` 时 `apk add kmod-sched-cake kmod-ifb`。

### 构建流程

- 仅保留单个 R2S 构建工作流 `R2S-OpenWrt.yml`（已合并原矩阵工作流），移除 X86 / R2C / R3S / R4S 及缓存清理工作流；开启 `concurrency` 防止并发触发互相覆盖构建产物。
- `scripts/build.sh` 仅支持 `rockchip` 目标；版本解析抽取到 `scripts/resolve-version.sh` 供本地脚本与 CI 共用（网络全断且无法确认系列最新版本时直接报错退出，不再回退硬编码旧版本号）。
- **供应链与完整性加固**：
  - ImageBuilder 压缩包下载后（含命中 Actions/本地缓存时）强制与 OpenWrt 官方 `sha256sums` 比对，校验不过自动重下或中止构建。
  - APK 源签名公钥直接内置在本仓库 `keys/custom-feed.rsa.pub`（信任锚来自本仓库 commit，不再每次构建时联网拉取覆盖；上游换密钥时需同步更新该文件）。
  - `/usr/bin/fuck`（`clean-overlay.sh`）默认固定到已审核的上游 commit SHA（`7ae3c6b9...`），可用环境变量 `CLEAN_OVERLAY_REF` 覆盖，避免上游 `master` 变动直接污染固件。
- **缺包保护与产物核验**：
  - 关键包（默认 `luci-app-nikki`、`mihomo-meta`、`dnsmasq-full`，可用环境变量 `REQUIRED_PACKAGES` 覆盖）缺失时**直接中止构建**，绝不发布缺核心的“绿勾”固件。
  - 普通可选包缺失仍可容错跳过（最多 5 轮），但会写入 `artifact/skipped-packages.txt`、打印 Actions `::warning::` 并**公开列在对应 Release 说明**中。
  - 负向排除项（如 `-mihomo-alpha`）在源中已不存在时会自动移除该冗余排除并重试，修复了过去因 `missing` 包名不带 `-` 前缀而匹配失败、空转 5 轮退出的 bug。
  - 构建后检查 ImageBuilder 生成的 `.manifest` 文件，确认关键包确实打入固件且 `mihomo-alpha` 未被依赖偷偷拉回，并为产物生成 `sha256sums.txt`。

## 构建

### GitHub Actions

Actions 页面手动运行 **R2S-OpenWrt**，可填 `version`（如 `25.12`、`25.12.7` 或 `latest`）。产物发布到本仓库 Releases，文件名形如：

```text
YAOF-nanopi-r2s-<版本>-<日期>-ext4-sysupgrade.img.gz
YAOF-nanopi-r2s-<版本>-<日期>-squashfs-sysupgrade.img.gz
sha256sums.txt
```

- **每次构建使用独立 tag**：`<OpenWrt版本>-<日期>`（如 `25.12.7-20261226`），tag 指向当次构建的 commit，左侧 `Source code` 与该次固件严格对应，不再出现多个日期文件堆在同一 tag 下或 Source code 偏旧的问题。同一天手动重跑会覆盖当天同名 Release 与旧 assets，并始终标记为 Latest。
- Release 说明里包含 sha256 清单、缺包跳过情况；一般刷机选 `squashfs-sysupgrade`（支持恢复出厂与 failsafe）。

> 历史遗留：旧的 `25.12.7` tag 下仍保留着早期多日期镜像，其 `Source code` 对应初始提交而非最新代码；请使用按日期新建的 Release，或仅取其中最新日期的镜像。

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

## 许可

- 本项目基于 [QiuSimons/YAOF](https://github.com/QiuSimons/YAOF)，遵循 GPL-3.0，见 `LICENSE`；本仓库的修改部分同样以 GPL-3.0 发布。

## 致谢上游

- 感谢 [QiuSimons/YAOF](https://github.com/QiuSimons/YAOF)：本仓库的构建框架、`scripts/`、`profiles/` 与包列表均来自该项目，感谢 QiuSimons 及上游贡献者的持续维护。
- 感谢 [QiuSimons/OpenWrt-Add](https://github.com/QiuSimons/OpenWrt-Add)：提供预编译 APK 签名源及 Nikki、mihomo、FlowCone、SQM、Bandix、AppDPI 等插件包。
- 感谢 [OpenWrt](https://openwrt.org/)：提供官方 ImageBuilder 与开源固件基础。
- 同时感谢上游 README 致谢的 [ImmortalWrt](https://github.com/immortalwrt)、[coolsnowwolf](https://github.com/coolsnowwolf)、[Lienol](https://github.com/Lienol)、[NoTengoBattery](https://github.com/NoTengoBattery)、[tty228](https://github.com/tty228)、[destan19](https://github.com/destan19)、[jerrykuku](https://github.com/jerrykuku)、[lisaac](https://github.com/lisaac)、[rufengsuixing](https://github.com/rufengsuixing)、[ElonH](https://github.com/ElonH)、[NateLol](https://github.com/NateLol)、[kiddin9](https://github.com/kiddin9)、[AmadeusGhost](https://github.com/AmadeusGhost)、[1715173329](https://github.com/1715173329)、[vernesong](https://github.com/vernesong) 等开源项目与作者。
