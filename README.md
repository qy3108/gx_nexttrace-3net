# gx_nexttrace-3net

广西三网 IPv4 / IPv6 **双程 TCP SYN 路由检测脚本**。

## 检测方向

1. **去程：Globalping 三网 ASN 探测点 -> VPS**
   - 电信 Globalping `AS4134` -> VPS
   - 移动 Globalping `AS9808` -> VPS
   - 联通 Globalping `AS4837` -> VPS
   - VPS 有公网 IPv6 时，另外检测三网 IPv6 去程。
   - 使用 NextTrace TCP SYN 模式，目标端口默认为 VPS 的 TCP 443。
2. **回程：VPS -> 广西 Zstatic 三网探针**
   - 电信、移动、联通分别测试 IPv4 和 IPv6，共 6 项。
   - 所有探针均使用 TCP SYN，目标端口为 TCP 80。
   - 目标是广西省级探针，不保证精确到南宁市。

去程的 Globalping ASN 探测点不保证位于南宁或广西，也不代表用户家庭宽带的真实接入路径。

## 广西回程探针

地址来自 NodeSeek 收录的全国三网 TCP-Ping IPv4 / IPv6 地址列表，并可在 Zstatic 节点目录中查询。

| 运营商 | IPv4 探针 | IPv6 探针 |
|---|---|---|
| 电信 | `gx-ct-v4.ip.zstaticcdn.com:80` | `gx-ct-v6.ip.zstaticcdn.com:80` |
| 移动 | `gx-cm-v4.ip.zstaticcdn.com:80` | `gx-cm-v6.ip.zstaticcdn.com:80` |
| 联通 | `gx-cu-v4.ip.zstaticcdn.com:80` | `gx-cu-v6.ip.zstaticcdn.com:80` |

脚本运行时按地址族解析域名，解析失败时该项标记为失败并继续后续测试；不会用未经核实的 DNS IP 替代目标。

## 环境要求与自动安装

- Linux VPS，使用 Bash。
- 首次运行时，如果没有安装 NextTrace Full，脚本会自动安装；如果检测到版本缺少 `--from`、`--tcp` 或 `--port`，也会尝试安装/更新 Full 版。
- Debian / Ubuntu 等 APT 系统使用 NextTrace 官方 APT 源安装 `nexttrace`；其他 Linux 系统尝试使用 NextTrace 官方 Full 一键安装程序。
- 自动安装需要 `root` 权限；非 root 用户需要配置 `sudo`。
- 去程 IPv4 需要 VPS 有可用公网 IPv4；去程 IPv6 需要 VPS 有可用公网 IPv6。
- 去程 TCP 目标端口必须是 VPS 对公网开放、能对 TCP SYN 作出响应的监听端口。
- 常见系统命令：`curl`、`getent`、`awk`、`grep`、`sed`、`tr`。

自动安装使用 NextTrace 官方提供的安装渠道：APT 系统使用 `apt.nxtrace.org`，其他 Linux 系统使用 `https://nxtrace.org/nt`。安装的是 Full 版本，不是缺少 Globalping 功能的 Tiny 版本。

## 一键运行

默认使用 VPS TCP 443 作为去程目标端口：

```bash
curl -fL --retry 3 --retry-delay 2 -o /tmp/nexttrace-3net.sh 'https://raw.githubusercontent.com/qy3108/gx_nexttrace-3net/main/nexttrace-3net.sh?v=20261227r2' && bash /tmp/nexttrace-3net.sh
```

若 VPS 实际对公网开放的不是 443，例如开放的是 10085，可这样运行：

```bash
VPS_TCP_PORT=10085 curl -fL --retry 3 --retry-delay 2 -o /tmp/nexttrace-3net.sh 'https://raw.githubusercontent.com/qy3108/gx_nexttrace-3net/main/nexttrace-3net.sh?v=20261227r2' && bash /tmp/nexttrace-3net.sh
```

也可保存到本地后运行：

```bash
curl -fL --retry 3 --retry-delay 2 -o /root/nexttrace-3net.sh 'https://raw.githubusercontent.com/qy3108/gx_nexttrace-3net/main/nexttrace-3net.sh?v=20261227r2'
chmod +x /root/nexttrace-3net.sh
VPS_TCP_PORT=10085 bash /root/nexttrace-3net.sh
```

请将示例中的 `10085` 替换成当前这台 VPS 实际对公网开放的 TCP 端口。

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
- 修改 `LABELS`、`TARGETS`、`FAMILIES` 可更改回程目标。
- 修改环境变量 `VPS_TCP_PORT` 可更改去程测试 VPS 的 TCP 端口；回程探针端口按来源固定为 TCP 80。

## License

MIT
