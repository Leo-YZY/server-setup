#!/usr/bin/env bash
# 服务器体检：服务、容器、规则、出口 IP。不会打印任何密码。
# 用法：bash check.sh
section() { printf '\n== %s ==\n' "$1"; }

section "系统"
echo "BBR: $(sysctl -n net.ipv4.tcp_congestion_control)   ip_forward: $(sysctl -n net.ipv4.ip_forward)"
[ -f /var/run/reboot-required ] && echo "提示：系统要求重启（新内核），空闲时执行 reboot"

section "gost 服务"
for s in $(systemctl list-unit-files 'gost*.service' --no-legend 2>/dev/null | awk '{print $1}'); do
  printf '%-22s %-10s %s\n' "$s" "$(systemctl is-active "$s")" "$(systemctl is-enabled "$s" 2>/dev/null)"
done

section "宿主 Tailscale"
if command -v tailscale >/dev/null; then tailscale status 2>&1 | head -1; fi

section "Docker 容器"
docker ps -a --format '{{.Names}}\t{{.Status}}' 2>/dev/null
for c in $(docker ps --format '{{.Names}}' 2>/dev/null); do
  printf '%-16s 重启次数=%s  节点=%s  出口=%s\n' "$c" \
    "$(docker inspect -f '{{.RestartCount}}' "$c")" \
    "$(docker exec "$c" tailscale status 2>/dev/null | head -1 | awk '{print $2" "$1}')" \
    "$(docker exec "$c" wget -T 8 -qO- https://api.ipify.org 2>/dev/null || echo '?')"
done

section "iptables（转发相关）"
iptables -t nat -S PREROUTING | grep -E 'REDIRECT' || echo "(nat 无 REDIRECT 规则)"
iptables -t raw -S PREROUTING | grep -v '^-P' || true
iptables -S DOCKER-USER 2>/dev/null | grep -v -- '-j RETURN$' | grep -v '^-N' || true

section "服务器本机出口"
curl -m 8 -s https://api.ipify.org; echo
