# gx_nexttrace-3net

广西三网 IPv4 / IPv6 回程路由检测脚本。输出分为两部分：

1. **上游及回程线路检测**：根据实际响应的路由节点 ASN 和 NextTrace 线路标签，汇总识别经过的运营商线路。
2. **三网回程路由检测**：按照延迟、ASN、骨干网标签、地理位置及运营商信息展示详细跳点。

## 当前检测目标

| 标签 | 地址 | IP 类型 |
|---|---|---|
| 广西南宁电信 | `124.226.211.129` | IPv4 |
| 广西南宁移动 | `111.12.17.93` | IPv4 |
| 广西梧州联通 | `182.90.12.1` | IPv4 |
| 广西梧州移动 | `2409:8a5c:5230:7eb4::1` | IPv6 |
| 广西梧州联通 | `2408:825c:5020:a535::1` | IPv6 |
| 广西南宁电信 | `240e:105:26:460:3000::2` | IPv6 |

## 环境要求

- Linux VPS
- 已安装 NextTrace，且支持 IPv4、IPv6 ICMP traceroute
- IPv4 测试需要 VPS 有可用的 IPv4 出站连接；IPv6 测试需要 VPS 有可用的 IPv6 出站连接
- 脚本使用 Bash、awk、grep、curl 等常见命令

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

## 说明

- 自动获取 VPS 公网 IPv4，仅用于在报告顶部显示。
- 对六个目标逐一执行 traceroute；单个目标失败不会阻止其他目标继续测试。
- 测试时实时显示 `[1/6]` 至 `[6/6]` 进度、当前目标和单项完成/异常状态；全部探测结束后统一输出汇总及详细路由。
- 不生成日志文件，检测结果直接显示在 SSH 终端。
- 汇总线路类型是根据沿途可识别的 ASN / 路由标签作出的参考判断，不代表对端用户实际接入线路，也不能仅凭单个中转 ASN 断定端到端线路等级。
- traceroute 中的 `*` 表示该跳没有收到探测响应，不一定意味着链路故障；部分路由器会限制或丢弃 TTL 超时报文。
- IPv6 目标能否测试取决于 VPS 是否具备正常 IPv6 路由。

## 自定义目标

编辑脚本中的以下三个数组，保持三个数组的顺序和数量一致：

- `LABELS`：终端显示名称
- `TARGETS`：要检测的 IPv4 / IPv6 地址
- `FAMILIES`：对应地址族，填写 `4` 或 `6`

修改后保存即可运行。

## License

MIT
