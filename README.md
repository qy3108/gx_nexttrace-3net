# gx_nexttrace-3net

广西三网 IPv4 / IPv6 **双程路由检测脚本**。

## 检测方向

脚本分为两个方向，不再只有 VPS 到目标地址的回程：

1. **去程：运营商探测点 -> VPS**
   - 电信：Globalping `AS4134` -> VPS
   - 移动：Globalping `AS9808` -> VPS
   - 联通：Globalping `AS4837` -> VPS
   - 如果 VPS 检测到可用公网 IPv6，会额外执行三网 IPv6 去程；否则自动跳过。
2. **回程：VPS -> 广西目标地址**
   - 对下方列出的 3 个 IPv4 和 3 个 IPv6 地址分别执行 ICMP traceroute。

因此一次运行最多执行 **12 项测试**：6 项去程（IPv4 + IPv6）和 6 项回程；如果 VPS 没有公网 IPv6，则执行 9 项。

> 去程使用 NextTrace 的 Globalping `--from AS...` 功能。Globalping 会选择符合 ASN 条件的在线探测点，探测点城市不保证在广西，也不代表用户家庭宽带的实际接入路径。报告会尽量显示探测点信息，解读时请注意这一点。

## 回程测试目标

| 标签 | 地址 | IP 类型 |
|---|---|---|
| 广西南宁电信 | `124.226.211.129` | IPv4 |
| 广西南宁移动 | `111.12.17.93` | IPv4 |
| 广西梧州联通 | `182.90.12.1` | IPv4 |
| 广西梧州移动 | `2409:8a5c:5230:7eb4::1` | IPv6 |
| 广西梧州联通 | `2408:825c:5020:a535::1` | IPv6 |
| 广西南宁电信 | `240e:105:26:460:3000::2` | IPv6 |

## 环境要求

- Linux VPS，使用 Bash。
- 安装 NextTrace **Full 版本**，并确认 `nexttrace --help` 中有 `--from` 参数，以启用 Globalping 去程测试。
- VPS 需要有可用公网 IPv4，才能执行三网 IPv4 去程。
- VPS 具备可用公网 IPv6 时，脚本会自动增加三网 IPv6 去程；没有 IPv6 时只跳过这三项，仍继续 IPv4 去程和六项回程。
- 常见命令：`curl`、`awk`、`grep`、`sed`、`tr`。

## 一键运行

无需下载保存脚本，直接在 VPS 执行：

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/qy3108/gx_nexttrace-3net/main/nexttrace-3net.sh)
```

也可以下载到本地后运行：

```bash
curl -fsSL -o /root/nexttrace-3net.sh https://raw.githubusercontent.com/qy3108/gx_nexttrace-3net/main/nexttrace-3net.sh
chmod +x /root/nexttrace-3net.sh
bash /root/nexttrace-3net.sh
```

## 输出说明

- 测试前显示总测试项数；每项开始和完成时显示实时进度。
- 先显示去程与回程的线路识别汇总，再分别展示三网去程、三网回程的详细路由。
- 详细跳点按延迟、ASN、骨干网标签、地理位置及运营商格式化。
- 路由中的 `*` 表示对应跳点没有收到探测响应，不一定代表链路故障。
- 线路类型根据实际响应跳点的 ASN / 路由标签识别，仅作参考；不能只凭出现某个中转 ASN 就断言端到端线路等级。
- 脚本不生成日志文件，结果直接显示在 SSH 终端。
- 单项测试失败不会中断剩余测试。

## 自定义回程目标

编辑脚本中的以下三个数组，保持三个数组的顺序和数量一致：

- `LABELS`：终端显示名称
- `TARGETS`：回程目标 IPv4 / IPv6 地址
- `FAMILIES`：对应地址族，填写 `4` 或 `6`

去程 ASN 位于 `OUT_ASNS` 数组中，可按需修改。

## License

MIT
