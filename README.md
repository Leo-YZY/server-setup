# 服务器搭建（server-setup）

用一台海外 VPS + Tailscale，让手机和电脑翻墙看 YouTube、用 Claude 的完整搭建手册。
写给**人**看，也写给**AI 助手**看：换账号、换服务器、换电脑时，把这个仓库交给任何 AI，它都能照着帮你恢复。

> AI 助手请先读 [`AGENTS.md`](AGENTS.md)（怎么帮这位用户）和 [`docs/00-current-state.md`](docs/00-current-state.md)（现在到底在跑什么）。

## 一句话原理

```
手机/电脑 ──Tailscale(WireGuard/UDP)──▶ 海外服务器 ──┬─▶ 直接出网 ……………… 看 YouTube（快、省住宅IP流量）
                                                   └─▶ gost ─▶ IPRoyal 住宅代理(SOCKS5) ─▶ 网站
                                                                 （出口是干净的美国住宅 IP，给 Claude 用）
```

- **Tailscale 出口节点（Exit Node）**：在设备上选哪个节点，全部流量就从哪个节点出去。
- **gost**：服务器上的转发程序，把进来的流量透明地交给 IPRoyal 的 SOCKS5 代理。
- **iptables**：决定哪些流量交给 gost，以及拦掉 UDP（防 WebRTC 泄露真实出口）。
- **Clash Verge（电脑可选）**：国内网站直连、国外网站走服务器，解决“开了出口节点国内网站慢”。

## 日常怎么用

| 想做什么 | Tailscale Exit node 选 | Clash 系统代理 |
|---|---|---|
| Claude 等需要美国住宅 IP 的 | `us-iproyal-va` | **关** |
| YouTube / 其他国外网站（电脑） | None | **开**（走 us-direct 分流） |
| YouTube / 其他国外网站（手机） | `us-direct` | 手机没有 |
| 国内网站、微信、抖音 | None | 关或开都行（分流会直连） |
| 打游戏 | None | 关，用游戏加速器 |

**铁律：出口节点和 Clash 系统代理，同一时间只开一个。**

## 目录

| 文件 | 内容 |
|---|---|
| [`AGENTS.md`](AGENTS.md) | 给 AI 的协作说明：用户情况、沟通方式、安全规则 |
| [`docs/00-current-state.md`](docs/00-current-state.md) | 当前在用的服务器、节点、IP、端口清单 |
| [`docs/01-architecture.md`](docs/01-architecture.md) | 架构和每个组件为什么这么设计 |
| [`docs/02-new-server.md`](docs/02-new-server.md) | **从零在一台新服务器上搭好全部**（按顺序执行） |
| [`docs/03-clash-split.md`](docs/03-clash-split.md) | 电脑端 Clash 分流 |
| [`docs/04-troubleshooting.md`](docs/04-troubleshooting.md) | 踩过的所有坑和解决办法 |
| [`docs/05-choosing-providers.md`](docs/05-choosing-providers.md) | 服务器、住宅 IP 怎么选，价格参考 |
| [`scripts/`](scripts/) | 可直接在服务器上运行的安装脚本 |
| [`clash/us-direct.yaml`](clash/us-direct.yaml) | Clash Verge 本地配置 |

## 不在仓库里的东西（必须自己保管）

本仓库**不存任何密码**。以下信息请存在密码管理器里：

- 服务器 root 密码（服务商面板可重置）
- IPRoyal 每个代理的 `用户名:密码`（IPRoyal 后台「ISP 代理 → 代理详情」可查看/重置）
- Tailscale 登录用的账号（用户用的是自己的 Google 账号）
