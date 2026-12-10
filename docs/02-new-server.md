# 在一台新服务器上从零搭建

适用：换服务器、换服务商、服务器重装系统。全程约 30 分钟。
前提：新服务器是 Ubuntu 22.04/24.04、x86_64，有 root 权限。

## 0. 买服务器前

- 优先选**三网精品线路**（电信 CN2 GIA / 联通 9929 / 移动 CMIN2）。线路比配置、价格重要，见 `05-choosing-providers.md`。
- 先测线路：电脑 PowerShell 里 `ping -n 50 <新服务器IP>`，丢包最好接近 0%。

## 1. 登录并改密码

电脑 PowerShell（**先把 Tailscale 出口节点切到 None**）：
```
ssh -p <SSH端口> root@<新服务器公网IP>
```
- 端口不是 22 的话一定要带 `-p`，否则报 `Connection refused` / `Connection reset`。
- 密码输入时不显示字符。第一次连接问 yes/no，输入 `yes`。

登录后先 `passwd` 改 root 密码。

## 2. 把本仓库放到服务器上

仓库是私有的，最简单是在电脑上把 `scripts/` 里的内容复制粘贴到服务器。或者：
```bash
mkdir -p ~/server-setup/scripts && cd ~/server-setup/scripts
nano 00-install-base.sh   # 粘贴内容，Ctrl+O 保存，Ctrl+X 退出；其他脚本同理
```

## 3. 基础环境

```bash
bash 00-install-base.sh
```
成功标志：最后显示 gost 版本和 `BBR: bbr`。

## 4. 直连出口节点（看 YouTube 用）

```bash
bash 10-direct-exit.sh
```
- 打开打印出的授权链接。国内打不开 Tailscale 网站时，先在设备上选一个**还能用的**出口节点再打开（或用手机打开）。
- Tailscale 后台给该节点勾选 **Use as exit node**。
- 想换名字：`NAME=xx-direct bash 10-direct-exit.sh`。

## 5. 住宅 IP 出口节点（Claude 用）

**每个 IPRoyal IP 一个节点**。第一个：
```bash
PROXY=63.88.220.93:12324 NAME=us-iproyal-va bash 20-iproyal-container-exit.sh
```
第二个（如果有）要换掉所有编号：
```bash
PROXY=66.128.207.173:12324 NAME=us-iproyal-ny IDX=3 \
  SUBNET=172.31.0.0/24 CIP=172.31.0.2 CIP_SELF=172.31.0.3 \
  GOST_PORT=12347 TS_PORT=41644 bash 20-iproyal-container-exit.sh
```
- 脚本会先测代理，输出住宅 IP 才继续。
- 授权链接**要尽快打开**（容器只等约一分钟）。
- 授权后 2~3 分钟检查：重启次数 0、`tailscaled.state` 几 KB。

### IPRoyal 换绑
买的时候若只选了“1 个终端”，旧服务器还在用时新服务器可能被拒（SOCKS5 报错 `(2)`）。
实测这位用户的订单两台同时用也可以，但稳妥做法：新服务器测通后，停掉旧服务器上对应的 gost，或在 IPRoyal 后台/客服把授权 IP 改成新服务器。

## 6. 全部验证

服务器上：`bash check.sh`

设备上逐个节点：
1. 选该节点 → `https://api.ipify.org` 显示预期出口
2. PowerShell `tailscale ping <节点名>` → `via 公网IP:端口`（直连）。若一直 `via DERP`，到服务商安全组/防火墙放行入站 UDP 41642、41643……
3. Claude IP 检测页：住宅节点应显示住宅 IP、WebRTC 不泄露
4. YouTube 1080p 看 Buffer Health

最后服务器 `reboot` 一次，起来后再跑 `check.sh`，确认重启能自动恢复。

## 7. 电脑分流

按 `03-clash-split.md` 改 Clash 配置里的 `server:` 为新直连节点的 Tailscale IP。

## 8. 收尾

- 旧服务器确认不用后再删；Tailscale 后台 Remove 掉旧节点。
- 更新 `docs/00-current-state.md`。

## 可选：加固

gost 的 `red://` 监听在所有网卡上。正常情况公网访问这些端口也用不了，但可以只允许内部来源：
```bash
WAN=$(ip route show default | awk '{print $5; exit}')
iptables -I INPUT -i "$WAN" -p tcp -m multiport --dports 12345:12350 -j DROP
netfilter-persistent save
```
（当前服务器尚未加这条，加之前先确认 `$WAN` 是公网网卡名，例如 ens17 / eth0。）
