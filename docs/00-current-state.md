# 当前状态清单

> 最后核对：2026-11-30。有变动请更新这里并写日期。密码一律不写在这里。

## 服务器

| 项目 | 值 |
|---|---|
| 服务商 | 索隆云（ZoroCloud），产品名 US-CNC-Plus |
| 位置 | 美国洛杉矶（Tailscale 中继显示 `lax`） |
| 线路 | 三网精品：电信 CN2 GIA、联通 9929、移动 CMIN2（去程+回程） |
| 配置 | 1 核 / 1 GB / 20 GB 盘 / 100 Mbps |
| 流量 | 1000 GB/月，**进+出双向都算**（当出口节点时约等于实际可用 500 GB）；每月 14 日 02:10 重置；面板有「重置流量」按钮，规则待向客服确认 |
| 价格 | 约 69 元/月（面板标价 59 元/月或 708 元/年，待核对） |
| 系统 | Ubuntu 24.04 |
| 公网 IP | `38.246.247.11` |
| SSH | **端口 58251**，用户 root。`ssh -p 58251 root@38.246.247.11` |
| 主机名 | zoro8437468xshk |

## Tailscale 节点（都在用户自己的 Tailscale 账号下）

| 节点名 | Tailscale IP | 运行方式 | 出口 IP | 用途 | 状态 |
|---|---|---|---|---|---|
| `us-direct` | 100.120.37.126 | Docker 容器 `us-direct`，UDP 41642；容器内另跑 SOCKS5 `:1080` 给 Clash 用 | 38.246.247.11（服务器本机） | YouTube、日常国外网站 | 在用 |
| `us-iproyal-va` | 100.98.219.89 | Docker 容器 `us-iproyal-va`，网络 `ipr2net` 172.30.0.2（自身流量 SNAT 到 .3），UDP 41643；流量经宿主 `gost2`（:12346） | 63.88.220.93（IPRoyal #2） | Claude | 在用 |
| `us-iproyal` | 100.107.244.102 | 宿主机自己的 tailscaled；流量经宿主 `gost`（:12345） | 66.128.207.173（IPRoyal #1） | Claude（旧） | **用户已关闭**（不在节点列表里）。宿主的 gost 服务和 iptables 规则可能还在 |
| `tokyo-direct` / `exit-hk` | — | 旧服务器 LightNode 东京 130.94.67.87 | — | — | 已到期/弃用，可从 Tailscale 后台 Remove |

用户设备：`desktop-cc2okkr`（Windows 10）、`guapiyzy`（Windows 11）、`iphone-14-pro-max`。

## IPRoyal 住宅代理（ISP / 静态住宅，SOCKS5）

| # | IP:端口 | 位置 | ASN | 每月流量 | 备注 |
|---|---|---|---|---|---|
| 1 | 66.128.207.173:12324 | 纽约 | AS10753 Level 3（检测为住宅/Business） | 100 GB，超出后降速不断网 | 买的时候只选了 1 个终端；实测两台服务器同时连也能用 |
| 2 | 63.88.220.93:12324 | 弗吉尼亚（各库定位不一：Ashburn/Leesburg/Brooklyn） | AS701 Verizon Business | 同上 | 风控 5%、评分 100，原生 IP |

两个代理的用户名不同，都在 IPRoyal 后台「ISP 代理 → 代理详情」。格式 `HOST:PORT:USER:PASS`。

## 服务器上的服务和文件

| 名称 | 作用 |
|---|---|
| `gost.service` | `red://:12345` → IPRoyal #1。宿主 tailscale0 进来的 TCP 被 REDIRECT 到这里 |
| `gost2.service` | `red://:12346` → IPRoyal #2。来自 172.30.0.2 的 TCP 被 REDIRECT 到这里；启动前执行 `/usr/local/bin/ipr2-rules.sh` 补规则 |
| `gost-socks.service` | 旧的 Clash 代理端口（绑在 100.107.244.102:1080），**已停用**，被 us-direct 容器内的 1080 取代 |
| `/etc/sysctl.d/99-tailscale.conf` | 转发 + BBR |
| `/var/lib/us-direct`、`/var/lib/us-iproyal-va` | 两个容器的 Tailscale 登录状态，**不要删**，删了要重新授权 |
| `/usr/local/bin/gost` | gost v3.0.0 |

注意：当前服务器上的 gost 密码是直接写在 `.service` 文件里的（旧写法）。本仓库 `scripts/` 里的新写法改成了 `/etc/gost/*.env`（权限 600）。两种都能用。
