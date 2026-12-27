# gx_nexttrace-3net

广西三网 IPv4 / IPv6 **双程路由检测脚本**。

## 检测方向

1. **去程：运营商探测点 -> VPS**
   - 电信 Globalping `AS4134` -> VPS
   - 移动 Globalping `AS9808` -> VPS
   - 联通 Globalping `AS4837` -> VPS
   - VPS 有公网 IPv6 时，另外检测三网 IPv6 去程。
2. **回程：VPS -> 广西南宁三网探针**
   - 电信、移动、联通分别测试 IPv4 和 IPv6，共 6 项。
   - 首选 FindPing 南宁三网探针域名，脚本运行时解析为数值 IP。
   - 如果对应域名解析失败，电信/联通/移动 IPv4 及电信/联通 IPv6 会回退到公开列出的广西运营商 DNS 地址；广西移动 IPv6 暂无已核实的静态 DNS 回退地址。

去程的 Globalping ASN 探测点不保证位于南宁或广西，也不代表用户家庭宽带的真实接入路径。报告会显示探测点信息（若 NextTrace 返回该信息）。

## 南宁回程探针

FindPing 三网探针目录列出广西南宁的电信、联通、移动测试节点，并提供 IPv4/IPv6 探针筛选；节点用于 NextTrace/MTR 等路由探测。脚本采用对应探针域名：

| 运营商 | IPv4 探针域名 | IPv6 探针域名 |
|---|---|---|
| 电信 | `cn-gx-ct-v4.ip.findping.net` | `cn-gx-ct-v6.ip.findping.net` |
| 联通 | `cn-gx-cu-v4.ip.findping.net` | `cn-gx-cu-v6.ip.findping.net` |
| 移动 | `cn-gx-cm-v4.ip.findping.net` | `cn-gx-cm-v6.ip.findping.net` |

若探针域名无法解析，已公开列出的广西 DNS 回退地址如下：

| 运营商 | IPv4 DNS | IPv6 DNS |
|---|---|---|
| 电信 | `202.103.224.68` | `240e:9:0:100:202:103:224:68` |
| 联通 | `221.7.136.68` | `2408:8001:4000:9000:221:7:128:68` |
| 移动 | `211.138.245.180` | 暂无已核实的公开广西 IPv6 DNS 地址 |

DNS 地址是备用目标，并不等同于宽带用户的默认网关或家用线路。运营商 DNS 可能限制 ICMP/Traceroute，无法响应终点探测不代表整条线路不通。

## 环境要求

- Linux VPS，使用 Bash。
- 安装 NextTrace Full 版本，并确保 `nexttrace --help` 中有 `--from` 参数。
- 去程 IPv4 需要 VPS 有可用公网 IPv4；去程 IPv6 需要 VPS 有可用公网 IPv6。
- 常见系统命令：`curl`、`getent`、`awk`、`grep`、`sed`、`tr`。

## 一键运行

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/qy3108/gx_nexttrace-3net/main/nexttrace-3net.sh)
```

也可保存到本地后运行：

```bash
curl -fsSL -o /root/nexttrace-3net.sh https://raw.githubusercontent.com/qy3108/gx_nexttrace-3net/main/nexttrace-3net.sh
chmod +x /root/nexttrace-3net.sh
bash /root/nexttrace-3net.sh
```

## 输出说明

- 开始前显示总测试项目数；每项开始和结束时显示实时进度。
- 先输出去程和回程线路汇总，再分别展示去程、回程详细路由。
- 若 NextTrace 原始输出不是脚本可识别的标准跳点格式，脚本会直接保留原始响应，避免把“解析失败”误报成“没有路由”。
- 路由详情按延迟、ASN、骨干网标签、地理位置和运营商格式化。
- 路由中的 `*` 表示该跳没有收到探测响应，不一定代表链路故障。
- 线路识别仅根据实际响应的 ASN / 路由标签作参考判断；出现某个中转 ASN 不等于整条端到端线路都属于该运营商。
- 不生成日志文件，结果直接显示在 SSH 终端；单项测试失败不会中断后续项目。

## 自定义

- 修改 `OUT_ASNS` 可更改 Globalping 去程使用的 ASN。
- 修改 `LABELS`、`TARGETS`、`FAMILIES` 和 `TARGET_FALLBACKS` 可更改回程目标。
- 目标域名由脚本通过 VPS 的 DNS 解析器动态解析，服务方调整探针 IP 后无需手动更新数字地址。

## License

MIT
