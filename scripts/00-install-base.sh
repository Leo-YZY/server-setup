#!/usr/bin/env bash
# 新服务器的基础环境：iptables 持久化、Tailscale、转发+BBR、gost v3.0.0、Docker。
# 用法（服务器上，root）：bash 00-install-base.sh
# 可重复执行。
set -euo pipefail

# 防止 needrestart 弹窗吃掉后续输入（踩过的坑）
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a

apt-get update
# 注意：装 iptables-persistent 会卸载 ufw，正常现象
apt-get install -y iptables-persistent curl ca-certificates

# Tailscale
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
fi

# 转发 + BBR
cat > /etc/sysctl.d/99-tailscale.conf <<'EOF'
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
EOF
sysctl -p /etc/sysctl.d/99-tailscale.conf

# gost：固定 v3.0.0。不要用官方 install.sh，它会装 nightly 版，下载到的不是有效压缩包。
GOST_VER=3.0.0
if ! /usr/local/bin/gost -V 2>/dev/null | grep -q "v${GOST_VER} "; then
  tmp=$(mktemp -d)
  curl -fL -o "$tmp/gost.tgz" \
    "https://github.com/go-gost/gost/releases/download/v${GOST_VER}/gost_${GOST_VER}_linux_amd64.tar.gz"
  tar -xzf "$tmp/gost.tgz" -C "$tmp" gost
  install -m 755 "$tmp/gost" /usr/local/bin/gost
  rm -rf "$tmp"
fi
/usr/local/bin/gost -V

# Docker（第二、第三个出口节点要用）
apt-get install -y docker.io
systemctl enable --now docker

echo
echo "== 完成 =="
echo "BBR: $(sysctl -n net.ipv4.tcp_congestion_control)"
echo "下一步：scripts/10-direct-exit.sh（直连节点）和/或 scripts/20-iproyal-container-exit.sh（住宅IP节点）"
