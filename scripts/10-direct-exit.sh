#!/usr/bin/env bash
# 建一个“直连”出口节点（Docker 里的 Tailscale），出口 = 服务器本机 IP。
# 容器里同时跑一个 SOCKS5 :1080，给电脑上的 Clash 分流用（只能通过 Tailscale 访问，公网访问不到）。
#
# 用法：bash 10-direct-exit.sh
# 可改的环境变量：NAME（节点名，默认 us-direct）、TS_PORT（WireGuard UDP 端口，默认 41642）
# 重跑本脚本会重建容器，但登录状态保存在 /var/lib/$NAME，不需要重新授权。
set -euo pipefail

NAME=${NAME:-us-direct}
TS_PORT=${TS_PORT:-41642}

docker rm -f "$NAME" >/dev/null 2>&1 || true

docker run -d --name "$NAME" --restart unless-stopped \
  --cap-add NET_ADMIN --cap-add NET_RAW --device /dev/net/tun \
  --sysctl net.ipv4.ip_forward=1 \
  --dns 1.1.1.1 --dns 8.8.8.8 \
  -p "${TS_PORT}:${TS_PORT}/udp" \
  -v "/var/lib/${NAME}:/var/lib/tailscale" \
  -v /usr/local/bin/gost:/usr/local/bin/gost:ro \
  -e TS_STATE_DIR=/var/lib/tailscale \
  -e TS_USERSPACE=false \
  -e TS_ACCEPT_DNS=false \
  -e TS_HOSTNAME="$NAME" \
  -e TS_EXTRA_ARGS=--advertise-exit-node \
  -e TS_TAILSCALED_EXTRA_ARGS="--port=${TS_PORT}" \
  --entrypoint sh tailscale/tailscale:latest -c '
    (while true; do /usr/local/bin/gost -L socks5://:1080; sleep 3; done) &
    exec /usr/local/bin/containerboot'

# --dns + TS_ACCEPT_DNS=false：否则容器 DNS 被改成 100.100.100.100 且没有上游，
# 选了这个出口节点后所有网站都报 ERR_NAME_NOT_RESOLVED（踩过的坑）。

sleep 10
echo
if docker exec "$NAME" tailscale status >/dev/null 2>&1; then
  echo "已登录："
  docker exec "$NAME" tailscale status | head -1
else
  echo "需要授权，在浏览器打开下面的链接（国内打不开就先切到别的出口节点再打开）："
  docker logs "$NAME" 2>&1 | grep -o 'https://login.tailscale.com/[^ ]*' | tail -1
fi
echo
echo "然后：Tailscale 后台 → $NAME → ⋯ → Edit route settings → 勾选 Use as exit node"
echo "验证：设备选 $NAME 为出口节点，打开 https://api.ipify.org 应显示服务器公网 IP"
