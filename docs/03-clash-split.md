# 电脑端 Clash Verge 分流

目的：国内网站直连，国外网站走服务器，不用来回切出口节点。只适用于电脑（iPhone 不能同时开 Tailscale 和代理 App）。

## 原理

```
浏览器 ─▶ Clash(127.0.0.1:7897) ─┬─ 国内 ──────────────────────────▶ 直连
                                 └─ 国外 ─▶ Tailscale 内网 ─▶ us-direct 容器 SOCKS5 :1080 ─▶ 出网
```
SOCKS5 只监听在容器里，公网访问不到，所以不需要密码。

## 配置步骤

1. 电脑装好 Tailscale，登录同一个账号，**Exit node 选 None**。
2. 测端口：PowerShell `Test-NetConnection <us-direct的Tailscale IP> -Port 1080`，`TcpTestSucceeded : True`。
3. Clash Verge →「订阅」→ 新建 → 类型「本地」→ 粘贴 [`clash/us-direct.yaml`](../clash/us-direct.yaml)，把 `server:` 改成 us-direct 的 Tailscale IP。
4. 选中该配置，打开**系统代理**。**不要开 TUN 模式**（会和 Tailscale 冲突）。
5. 验证：`api.ipify.org` 显示服务器 IP；百度/抖音和不开代理一样快；Clash「连接」页能看到走 DIRECT 还是 us-direct。

## 用 Claude 时

关掉 Clash 系统代理 → Tailscale Exit node 选 `us-iproyal-va`。

## 换电脑

服务器不用动。新电脑装 Tailscale（同账号）+ Clash Verge，导入同一份配置即可。

## 常见问题

- **日志大量 `dial tcp 100.x.x.x:1080: i/o timeout`**：Clash 连不上服务器的 SOCKS5。按顺序查：
  1. `tailscale status` 里目标节点在不在、是不是 offline（节点被关/被删过，地址就失效了）
  2. Exit node 是否误开着（要 None）
  3. `tailscale ping <节点名>` 是直连还是 DERP
  4. 服务器上 `docker exec us-direct netstat -tln | grep 1080` 是否在监听
- **规则里为什么有 tailscale.com 直连**：Tailscale 在 Windows 上会遵循系统代理。如果它连控制服务器也被交给 Clash，而 Clash 又要靠 Tailscale 才能到服务器，就会互相卡死。
