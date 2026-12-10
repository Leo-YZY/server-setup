# 架构说明

## 数据路径

```
                      ┌────────────────────── 海外服务器（Ubuntu） ──────────────────────┐
                      │                                                                   │
手机/电脑 ─Tailscale─▶ │ 容器 us-direct ───────────────────────────────▶ 直接出网          │──▶ YouTube 等
  (UDP 41642)         │   └ 容器内 SOCKS5 :1080 ◀── Clash（电脑分流用）                     │
                      │                                                                   │
手机/电脑 ─Tailscale─▶ │ 容器 us-iproyal-va (172.30.0.2)                                    │
  (UDP 41643)         │   ── TCP ──▶ 宿主 iptables REDIRECT ─▶ gost2 :12346 ─▶ IPRoyal #2 │──▶ Claude
                      │   ── UDP ──▶ DROP（只放行 DNS 53 / NTP 123）                         │
                      └───────────────────────────────────────────────────────────────────┘
```

（可选的第三种：宿主机自己的 tailscaled 当出口节点，经 gost :12345 → IPRoyal #1，即旧的 `us-iproyal`。）

## 为什么这样设计

### 为什么用 Tailscale
- 手机、电脑都有官方客户端，选一下 Exit Node 就能切线路，不需要额外的代理 App。
- 服务器不用对公网开放代理端口，只有自己 Tailscale 网络里的设备能用。
- 缺点：底层是 UDP（WireGuard）。国内到海外 UDP 容易丢包，所以**服务器线路质量（CN2 GIA 等）比价格重要得多**。

### 为什么要 gost + iptables，而不是直接把 IPRoyal 填到手机上
- 手机同一时间只能开一个 VPN，Tailscale 和代理 App 冲突。
- 从国内直连海外 SOCKS5 会被阻断（实测 Clash 直连 Oxylabs 全部超时）。
- 所以让 IPRoyal 只和服务器通信：设备 → Tailscale → 服务器 → gost → IPRoyal。
- `gost -L red://:PORT` 是“透明代理”监听：iptables 把 TCP 连接 REDIRECT 过来，gost 读出原始目标地址，再通过 `-F socks5://用户:密码@IP:端口` 转发。

### 为什么拦 UDP
- SOCKS5 住宅代理一般不转 UDP。不拦的话，UDP（WebRTC、QUIC）会直接从服务器本机 IP 出去，检测网站会报“WebRTC UDP 泄露”，出口不一致。
- 拦掉 UDP 443 后，YouTube 自动回落到 TCP。
- 代价：走 IPRoyal 节点时，视频通话、游戏这类依赖 UDP 的应用不可用。
- `us-direct` 不拦 UDP（它本来就是服务器 IP 出口，没有“不一致”的问题），所以 YouTube 能用 QUIC，更快。

### 为什么用 Docker 跑第二、第三个出口节点
- 一台机器上一个 tailscaled 只能当一个出口节点。
- 每个容器是独立的 tailscaled，有独立的网络命名空间，可以有各自的出口规则，互不影响。
- 每个容器用不同的 WireGuard 端口（41642、41643），并在宿主上 `-p` 映射，才能直连而不是走 DERP 中继。

### us-iproyal-va 里的 SNAT 小技巧（关键）
宿主规则是“来自 172.30.0.2 的 TCP 全部交给 gost2”。但容器里 tailscaled **自己**连 Tailscale 控制服务器的连接也来自 172.30.0.2，也会被送进住宅代理，结果长连接被断、容器反复重启、显示离线、登录状态存不住。

解决：tailscaled 自己发的包带有防火墙标记 `0x80000/0xff0000`。容器启动时：
```sh
ip addr add 172.30.0.3/24 dev eth0
iptables -t nat -I POSTROUTING 1 -o eth0 -m mark --mark 0x80000/0xff0000 -j SNAT --to-source 172.30.0.3
```
于是 tailscaled 自己的流量源地址变成 .3，不匹配宿主规则，直接出网；用户经过它转发的流量仍是 .2，走住宅 IP。

### 为什么开 BBR
gost 在服务器上“截住”了 TCP 连接，发往用户的数据由服务器的 TCP 栈发送。Ubuntu 默认 cubic 遇到丢包就大幅降速；BBR 对随机丢包不敏感。开启后 YouTube 速度从约 0.5 Mbps 提升到数 Mbps 以上。

### 为什么电脑上还要 Clash
Tailscale 出口节点只能“全部走”或“全部不走”。开着出口节点时国内网站也绕到美国再回来，延迟高达几百毫秒。Clash 按规则分流：国内直连，国外经 Tailscale 内网连到 `us-direct` 容器的 SOCKS5 :1080。
iPhone 不能同时开 Tailscale 和代理 App，所以手机只能手动切出口节点。
