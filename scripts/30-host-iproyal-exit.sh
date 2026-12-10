#!/usr/bin/env bash
# （可选/旧方案）让宿主机自己的 tailscaled 当“住宅 IP”出口节点。
# 这是最早的做法（旧节点 us-iproyal / exit-hk）。现在推荐用 20-iproyal-container-exit.sh，
# 一台服务器可以放多个住宅 IP 节点，互不干扰。
#
# 用法：PROXY=66.128.207.173:12324 NAME=us-iproyal bash 30-host-iproyal-exit.sh
set -euo pipefail

: "${PROXY:?请设置 PROXY=IP:端口}"
NAME=${NAME:-us-iproyal}
GOST_PORT=${GOST_PORT:-12345}

read -rsp "输入 IPRoyal 的 用户名:密码（不显示）: " AUTH; echo
got=$(curl -m 15 -sS -x "socks5h://${AUTH}@${PROXY}" https://api.ipify.org || true)
echo "代理出口：${got:-失败}"
[[ -n "$got" ]] || exit 1

install -d -m 700 /etc/gost
umask 077; printf 'IPR_AUTH=%s\n' "$AUTH" > /etc/gost/gost.env; umask 022

cat > /etc/systemd/system/gost.service <<EOF
[Unit]
Description=gost redirect to IPRoyal ${PROXY} (host tailscaled)
After=network-online.target

[Service]
EnvironmentFile=/etc/gost/gost.env
ExecStart=/usr/local/bin/gost -L red://:${GOST_PORT} -F socks5://\${IPR_AUTH}@${PROXY}
Restart=always

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now gost
systemctl restart gost

# tailscale0 进来、目的地不是 Tailscale 内网的 TCP → gost
iptables -t nat -C PREROUTING -i tailscale0 -p tcp ! -d 100.64.0.0/10 -j REDIRECT --to-ports "$GOST_PORT" 2>/dev/null || \
  iptables -t nat -A PREROUTING -i tailscale0 -p tcp ! -d 100.64.0.0/10 -j REDIRECT --to-ports "$GOST_PORT"
# UDP：放行 Tailscale 内网、DNS、NTP，其余丢弃（防 WebRTC 泄露服务器 IP）
iptables -t raw -C PREROUTING -i tailscale0 -p udp -d 100.64.0.0/10 -j ACCEPT 2>/dev/null || \
  iptables -t raw -A PREROUTING -i tailscale0 -p udp -d 100.64.0.0/10 -j ACCEPT
iptables -t raw -C PREROUTING -i tailscale0 -p udp -m multiport --dports 53,123 -j ACCEPT 2>/dev/null || \
  iptables -t raw -A PREROUTING -i tailscale0 -p udp -m multiport --dports 53,123 -j ACCEPT
iptables -t raw -C PREROUTING -i tailscale0 -p udp -j DROP 2>/dev/null || \
  iptables -t raw -A PREROUTING -i tailscale0 -p udp -j DROP
netfilter-persistent save

echo
echo "接下来执行（会打印授权链接，等十几秒，不要按 Ctrl+C）："
echo "  tailscale up --advertise-exit-node --hostname=${NAME}"
echo "如果直接结束没有链接：先 tailscale status 看是否已登录；设备在后台被删过就加 --force-reauth"
