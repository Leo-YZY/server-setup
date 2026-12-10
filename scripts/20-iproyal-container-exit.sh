#!/usr/bin/env bash
# 建一个“住宅 IP”出口节点：Docker 里的 Tailscale，TCP 经宿主上的 gost 转给 IPRoyal（SOCKS5），UDP 拦截。
# 可以建多个（每个 IPRoyal IP 一个），只要下面这些变量互不冲突。
#
# 用法：
#   PROXY=63.88.220.93:12324 NAME=us-iproyal-va bash 20-iproyal-container-exit.sh
# 运行时会提示输入 IPRoyal 的 “用户名:密码”（不显示），不会出现在屏幕和命令历史里。
#
# 变量（括号里是当前服务器的值）：
#   PROXY      IPRoyal 的 IP:端口            （必填）
#   NAME       节点名/容器名                 (us-iproyal-va)
#   IDX        编号，用来区分多个节点         (2)  → 服务 gost$IDX、网络 ipr${IDX}net
#   SUBNET     容器专用网段                  (172.30.0.0/24)
#   CIP        容器地址（用户流量）           (172.30.0.2)
#   CIP_SELF   容器自身 tailscaled 流量地址    (172.30.0.3)
#   GOST_PORT  宿主 gost 监听端口             (12346)
#   TS_PORT    WireGuard UDP 端口            (41643)
set -euo pipefail

: "${PROXY:?请设置 PROXY=IP:端口}"
NAME=${NAME:-us-iproyal-va}
IDX=${IDX:-2}
SUBNET=${SUBNET:-172.30.0.0/24}
CIP=${CIP:-172.30.0.2}
CIP_SELF=${CIP_SELF:-172.30.0.3}
GOST_PORT=${GOST_PORT:-12346}
TS_PORT=${TS_PORT:-41643}
NET="ipr${IDX}net"
SVC="gost${IDX}"

read -rsp "输入 IPRoyal 的 用户名:密码（不显示，回车结束）: " AUTH; echo
[[ "$AUTH" == *:* ]] || { echo "格式应为 用户名:密码"; exit 1; }
echo "测试代理……"
got=$(curl -m 15 -sS -x "socks5h://${AUTH}@${PROXY}" https://api.ipify.org || true)
echo "代理出口：${got:-失败}"
[[ -n "$got" ]] || { echo "代理不通，先排查（docs/04-troubleshooting.md）"; exit 1; }

# 1) 凭据文件（只有 root 可读）
install -d -m 700 /etc/gost
umask 077
printf 'IPR_AUTH=%s\n' "$AUTH" > "/etc/gost/${SVC}.env"
umask 022
# 密码里如果有 @ : / # % 等字符，需要 URL 编码后再写进这个文件

# 2) 宿主规则脚本：容器用户流量 TCP → gost；UDP 只放行 DNS/NTP/WireGuard
cat > "/usr/local/bin/${SVC}-rules.sh" <<EOF
#!/bin/sh
C=${CIP}
iptables -t nat -C PREROUTING -s \$C -p tcp -j REDIRECT --to-ports ${GOST_PORT} 2>/dev/null || \\
  iptables -t nat -I PREROUTING -s \$C -p tcp -j REDIRECT --to-ports ${GOST_PORT}
if ! iptables -C DOCKER-USER -s \$C -p udp -j DROP 2>/dev/null; then
  iptables -I DOCKER-USER -s \$C -p udp -j DROP
  iptables -I DOCKER-USER -s \$C -p udp -m multiport --dports 53,123 -j RETURN
  iptables -I DOCKER-USER -s \$C -p udp --sport ${TS_PORT} -j RETURN
fi
EOF
chmod +x "/usr/local/bin/${SVC}-rules.sh"

# 3) gost 服务（启动前补规则，所以重启服务器也会恢复，不依赖 netfilter-persistent）
cat > "/etc/systemd/system/${SVC}.service" <<EOF
[Unit]
Description=gost redirect to IPRoyal ${PROXY} (${NAME})
After=network-online.target docker.service
Wants=docker.service

[Service]
EnvironmentFile=/etc/gost/${SVC}.env
ExecStartPre=-/usr/local/bin/${SVC}-rules.sh
ExecStart=/usr/local/bin/gost -L red://:${GOST_PORT} -F socks5://\${IPR_AUTH}@${PROXY}
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now "$SVC"
systemctl restart "$SVC"

# 4) 容器
docker network inspect "$NET" >/dev/null 2>&1 || docker network create --subnet "$SUBNET" "$NET"
docker rm -f "$NAME" >/dev/null 2>&1 || true
docker run -d --name "$NAME" --restart unless-stopped \
  --network "$NET" --ip "$CIP" \
  --cap-add NET_ADMIN --cap-add NET_RAW --device /dev/net/tun \
  --sysctl net.ipv4.ip_forward=1 \
  --dns 1.1.1.1 --dns 8.8.8.8 \
  -p "${TS_PORT}:${TS_PORT}/udp" \
  -v "/var/lib/${NAME}:/var/lib/tailscale" \
  -e TS_STATE_DIR=/var/lib/tailscale \
  -e TS_USERSPACE=false \
  -e TS_ACCEPT_DNS=false \
  -e TS_HOSTNAME="$NAME" \
  -e TS_EXTRA_ARGS=--advertise-exit-node \
  -e TS_TAILSCALED_EXTRA_ARGS="--port=${TS_PORT}" \
  -e CIP_SELF="$CIP_SELF" \
  --entrypoint sh tailscale/tailscale:latest -c '
    # tailscaled 自己的流量（带 0x80000 标记）改用另一个源地址，绕开宿主的“交给住宅代理”规则，
    # 否则控制连接被代理掐断，容器反复重启、显示离线（踩过的坑）。
    ip addr add "$CIP_SELF/24" dev eth0 2>/dev/null
    iptables -t nat -C POSTROUTING -o eth0 -m mark --mark 0x80000/0xff0000 -j SNAT --to-source "$CIP_SELF" 2>/dev/null || \
    iptables -t nat -I POSTROUTING 1 -o eth0 -m mark --mark 0x80000/0xff0000 -j SNAT --to-source "$CIP_SELF"
    exec /usr/local/bin/containerboot'

sleep 10
echo
echo "容器出口（应为住宅 IP）：$(docker exec "$NAME" wget -qO- https://api.ipify.org || echo 失败)"
if docker exec "$NAME" tailscale status >/dev/null 2>&1; then
  docker exec "$NAME" tailscale status | head -1
else
  echo "需要授权，尽快在浏览器打开（容器只等一分钟左右，过期就重新执行下面这条取新链接）："
  echo "  docker logs $NAME 2>&1 | grep -o 'https://login.tailscale.com/[^ ]*' | tail -1"
  docker logs "$NAME" 2>&1 | grep -o 'https://login.tailscale.com/[^ ]*' | tail -1
fi
echo
echo "然后：Tailscale 后台 → $NAME → Edit route settings → 勾选 Use as exit node"
echo "稳定性检查（授权后 2~3 分钟）："
echo "  docker inspect -f '重启次数: {{.RestartCount}}' $NAME   # 应为 0"
echo "  ls -la /var/lib/$NAME/tailscaled.state                  # 应为几 KB，只有一百多字节说明登录没保存住"
