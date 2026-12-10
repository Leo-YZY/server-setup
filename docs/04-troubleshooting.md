# 踩坑记录与排查

按“现象 → 原因 → 解决”整理，全部是实际遇到过的。

## 登录 / 操作类

| 现象 | 原因 | 解决 |
|---|---|---|
| `ssh: connect to host ... port 22: Connection refused / reset` | 服务器 SSH 不在 22 端口 | `ssh -p <端口> root@IP`（当前服务器 58251） |
| SSH 一直卡住 / `Connection timed out` / 登录中途 `closed by remote host` | 电脑开着出口节点，连服务器公网 IP 会绕进隧道 | 用服务器的 Tailscale IP 登录；或先把出口节点切 None |
| PowerShell 报 `iptables : 无法将“iptables”项识别为 cmdlet` | 服务器命令敲进了本地 PowerShell（SSH 已断） | 看提示符：`root@...#` 才是服务器 |
| 服务器报 `Test-NetConnection: command not found` | 反过来，Windows 命令敲进了服务器 | 在电脑 PowerShell 执行 |
| 把密码敲进了 PowerShell（报 not recognized） | ssh 没连上，没出现 `password:` 提示 | 先解决连接问题；**立刻改掉这个密码** |
| 粘贴的一大段脚本只执行了第一部分 | apt 装包时 needrestart 弹出交互，吃掉后续输入 | 脚本开头 `export NEEDRESTART_MODE=a DEBIAN_FRONTEND=noninteractive` |
| `read -rs PX` 后变量是空的 | 和后面的命令一起粘贴，回车被提前消耗 | `read` 单独一行执行；`echo ${#PX}` 核对长度 |
| 关掉 SSH 窗口担心服务停了 | — | 不会，服务都是 systemd / Docker 托管的，重新登录即可 |
| 屏幕上命令回显错位、重叠 | 多行粘贴的终端回显问题 | 一般不影响执行，以最终输出为准 |

## gost / IPRoyal

| 现象 | 原因 | 解决 |
|---|---|---|
| gost 官方 install.sh：`gzip: stdin: not in gzip format`，然后仍打印 installation completed | 脚本选了 nightly 版，下载失败 | 固定版本手动装 v3.0.0（见 `00-install-base.sh`） |
| gost 日志 `bad method` | 连 IPRoyal 时没带对凭据（多半变量为空） | 重新 `read`，核对长度，重写配置 |
| curl `Can't complete SOCKS5 connection ... (2)` | 登录成功但被代理规则拒绝，常见于来源 IP 未授权 | 确认 IPRoyal 后台的授权/终端设置；在旧服务器上用同凭据测试对比 |
| curl `User was rejected by the SOCKS5 server (1 1)` | 用户名或密码错（或变量为空，比如新开的 SSH 会话没重新 read） | 重新 `read -rs` |
| curl 测速只有几 bytes/s | 测速接口拒绝了请求，不是真慢 | 加 `-w "HTTP %{http_code} %{size_download}"` 看状态码和下载量 |
| IPRoyal 超过 100 GB/月 | 套餐软上限 | 超出后降速但能用。省流量：YouTube 走直连节点 |

## Tailscale

| 现象 | 原因 | 解决 |
|---|---|---|
| `tailscale up` 没打印授权链接就结束 | 已经是登录状态 | `tailscale status` 看看；确认是自己的账号 |
| 后台误删了设备，服务器显示 offline | 登录凭据失效 | `tailscale up --force-reauth --advertise-exit-node --hostname=新名字` |
| 节点名旁边 Exit Node 标签带 ⓘ | 出口节点未批准（重新登录后会重置） | 后台 ⋯ → Edit route settings → 勾选 Use as exit node |
| 授权链接 / console.tailscale.com 打不开 | Tailscale 网站在国内受限 | 先选一个能用的出口节点再打开，或用手机打开 |
| 新节点名变成 `xxx-1` | 同名旧设备还在 | 删掉离线的旧设备，再 Edit machine name 改回 |
| 设备名大写被转小写 | Tailscale 规则 | 正常，不影响 |
| `tailscale ping` 显示 `via DERP(lax)` | 没打通直连，走中继，会慢/不稳 | 放行入站 UDP 41641/41642/41643；断开重连 Tailscale；等几分钟线路波动过去 |
| `Warning: UDP GRO forwarding is suboptimally configured` | 性能提示 | 可忽略；或 `ethtool -K <网卡> rx-udp-gro-forwarding on rx-gro-list off`（重启失效） |

## Docker 容器节点

| 现象 | 原因 | 解决 |
|---|---|---|
| 选了容器节点后所有网站 `ERR_NAME_NOT_RESOLVED`；容器日志 `no upstream resolvers set, returning SERVFAIL` | 容器里 tailscaled 把 DNS 改成 100.100.100.100 且无上游 | `docker run` 加 `--dns 1.1.1.1 --dns 8.8.8.8` 和 `-e TS_ACCEPT_DNS=false`，重建容器 |
| 容器 `Up 几秒`、重启次数不断增加，日志 `tailscale up failed: context deadline exceeded`，后台显示离线，`tailscaled.state` 只有一百多字节 | 住宅代理容器里，tailscaled 自己的控制连接也被送进了住宅代理 | 用 SNAT 标记技巧（见 `01-architecture.md`），删除 state 目录后重建、尽快授权 |
| 容器日志 `ip6tables filtering is not supported` / `IP forwarding is disabled` | IPv6 相关提示 | 可忽略 |
| 重建容器后是否要重新授权 | 登录状态在 `/var/lib/<名字>` | 目录在就不用；删了就要 |

## 网速

| 现象 | 原因 | 解决 |
|---|---|---|
| YouTube 时不时转圈，Connection Speed 只有几百 Kbps | 国内到海外 UDP 丢包 10%+（`ping -n 50` 可测） | 换三网精品线路服务器（CN2 GIA 最明显）；开 BBR |
| 只有经过 IPRoyal 才慢，不经过很流畅 | gost 用服务器的 TCP 栈发数据，默认 cubic 怕丢包 | 开 BBR（`00-install-base.sh` 已含） |
| YouTube 自动降到 480p | 它估算带宽偏保守 | 手动选 1080p |
| 测速软件很快，但打开网页慢 | 测速走的是专门测速服务器 | 用 curl 分段计时：`curl.exe -o NUL -s -w "DNS:%{time_namelookup} 连接:%{time_connect} 握手:%{time_appconnect} 总计:%{time_total}\n" https://网址` |
| 开着出口节点，国内网站（抖音、小红书、微信发图）很慢 | 国内流量也绕到美国再回来 | 用国内时出口节点选 None；电脑用 Clash 分流 |
| 玩游戏丢包 | 住宅节点拦了 UDP + 绕路 + 跨境丢包 | 出口节点 None，用游戏加速器 |
| 晚上比白天慢 | 国际出口高峰 | 正常；精品线路影响较小 |

## Windows 电脑

| 现象 | 原因 | 解决 |
|---|---|---|
| 退出 Tailscale 后所有网站 `ERR_NAME_NOT_RESOLVED` | Tailscale 接管 DNS 后没还原 | 尽量不退出，只把 Exit node 切 None。修复（管理员 PowerShell）：`ipconfig /flushdns`；`Get-DnsClientNrptRule \| Remove-DnsClientNrptRule -Force`；`netsh interface ip set dns name="以太网" source=dhcp`；不行就重启 |
| Clash 日志一片 `i/o timeout` 到 100.x:1080 | 见 `03-clash-split.md` | — |
| 公司电脑国内网站慢 | 多半是开着出口节点；公司网关/DNS 也可能拖慢 | 先关出口节点对比 |

## 检测网站上的结果怎么看

- **WebRTC UDP 泄露显示服务器 IP**：说明 UDP 没被拦，检查 UDP DROP 规则。
- **ASN 是 Level 3 / Verizon Business 但标“家庭住宅”**：ISP 代理通常是运营商商业线路放在机房，检测站普遍当住宅看待，对 Claude 等够用。
- **几家数据库定位城市不一样**：正常。设备时区设成美国东部即可保持一致。
