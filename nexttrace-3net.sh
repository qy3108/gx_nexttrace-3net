#!/usr/bin/env bash
# gx_nexttrace-3net：广西三网 IPv4 / IPv6 双程路由检测
# 去程：Globalping 的三网 ASN 探测点 -> VPS（TCP SYN）
# 回程：VPS -> 广西 Zstatic 三网 IPv4 / IPv6 探针（TCP SYN/80）
# 不生成日志文件，检测过程显示实时进度。

export PATH="$HOME/.local/bin:$PATH"
export LC_ALL=C
set +e

# ---------- NextTrace 检查与自动安装 ----------
SCRIPT_VERSION="2026.12.27-r2"
printf '[INFO] gx_nexttrace-3net 脚本版本：%s\n' "$SCRIPT_VERSION"

ensure_nexttrace() {
    local help_text=""
    local need_install=0
    local sudo_cmd=()
    local apt_ok=0

    if ! command -v nexttrace >/dev/null 2>&1; then
        need_install=1
    else
        help_text=$(nexttrace --help 2>&1 || true)
        # 本脚本需要 Full 版的 Globalping、TCP SYN 与端口参数。
        if [[ "$help_text" != *"--from"* || "$help_text" != *"--tcp"* || "$help_text" != *"--port"* ]]; then
            echo "[INFO] 当前 nexttrace 缺少脚本所需参数，准备安装/更新 NextTrace Full 版。"
            need_install=1
        fi
    fi

    if [[ "$need_install" -eq 0 ]]; then
        echo "[INFO] NextTrace Full 已安装，继续检测。"
        return 0
    fi

    echo "[INFO] 未检测到可用的 NextTrace Full，开始自动安装。"
    if ! command -v curl >/dev/null 2>&1; then
        echo "[ERROR] 缺少 curl，无法自动下载 NextTrace 安装程序。"
        return 1
    fi

    if [[ "$(id -u)" -ne 0 ]]; then
        if command -v sudo >/dev/null 2>&1; then
            sudo_cmd=(sudo)
        else
            echo "[ERROR] 自动安装需要 root 权限；请使用 root 运行脚本，或安装 sudo 后重试。"
            return 1
        fi
    fi

    # Debian / Ubuntu 优先使用官方 APT 源。若 APT 源或软件包安装失败，
    # 自动回退到 NextTrace 官方 Full 一键安装器，避免只报错退出。
    if command -v apt-get >/dev/null 2>&1; then
        echo "[INFO] 检测到 APT 系统，尝试使用 NextTrace 官方 APT 源安装 Full 版。"
        if (set -o pipefail; curl -fsSL --retry 2 --retry-delay 2 https://apt.nxtrace.org/setup-apt.sh | "${sudo_cmd[@]}" bash); then
            if "${sudo_cmd[@]}" apt-get update && "${sudo_cmd[@]}" apt-get install -y nexttrace; then
                apt_ok=1
            else
                echo "[WARN] 官方 APT 安装未完成，改用官方 Full 一键安装器重试。"
            fi
        else
            echo "[WARN] 官方 APT 源配置失败，改用官方 Full 一键安装器重试。"
        fi
    fi

    if [[ "$apt_ok" -ne 1 ]]; then
        echo "[INFO] 正在调用 NextTrace 官方 Full 安装程序。"
        if ! (set -o pipefail; curl -fsSL --retry 2 --retry-delay 2 https://nxtrace.org/nt | "${sudo_cmd[@]}" bash); then
            echo "[ERROR] NextTrace 官方 Full 安装程序执行失败，请检查 VPS 网络/DNS。"
            return 1
        fi
    fi

    # 新安装的可执行文件可能刚加入 PATH；刷新 Bash 命令缓存。
    hash -r
    for candidate in /usr/local/bin/nexttrace /usr/bin/nexttrace /usr/local/sbin/nexttrace "$HOME/.local/bin/nexttrace"; do
        if [[ -x "$candidate" ]]; then
            export PATH="$(dirname "$candidate"):$PATH"
            break
        fi
    done

    if ! command -v nexttrace >/dev/null 2>&1; then
        echo "[ERROR] 安装流程结束，但仍未找到 nexttrace 命令。"
        echo "       请检查安装器输出以及 /usr/local/bin、/usr/bin 中是否存在 nexttrace。"
        return 1
    fi

    help_text=$(nexttrace --help 2>&1 || true)
    if [[ "$help_text" != *"--from"* || "$help_text" != *"--tcp"* || "$help_text" != *"--port"* ]]; then
        echo "[ERROR] 安装后检测到的 NextTrace 不包含脚本需要的 Full 版参数（--from/--tcp/--port）。"
        echo "       请检查安装器输出，确认安装的不是 nexttrace-tiny。"
        return 1
    fi

    echo "[INFO] NextTrace Full 安装/检查成功：$(command -v nexttrace)"
    nexttrace --version 2>&1 | head -n 1 || true
    return 0
}

if ! ensure_nexttrace; then
    exit 1
fi

HELP_TEXT=$(nexttrace --help 2>&1 || true)
HAS_GLOBALPING=0
if [[ "$HELP_TEXT" == *"--from"* ]]; then
    HAS_GLOBALPING=1
fi

# ---------- 自动获取 VPS 公网地址 ----------
VPS_IPV4=""
VPS_IPV6=""
if command -v curl >/dev/null 2>&1; then
    VPS_IPV4=$(curl -4fsS --connect-timeout 5 --max-time 8 https://api.ipify.org 2>/dev/null | tr -d '[:space:]')
    [[ -n "$VPS_IPV4" ]] || VPS_IPV4=$(curl -4fsS --connect-timeout 5 --max-time 8 https://ipv4.icanhazip.com 2>/dev/null | tr -d '[:space:]')
    VPS_IPV6=$(curl -6fsS --connect-timeout 5 --max-time 8 https://api64.ipify.org 2>/dev/null | tr -d '[:space:]')
    [[ "$VPS_IPV6" == *:* ]] || VPS_IPV6=""
fi

if [[ ! "$VPS_IPV4" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    VPS_IPV4=""
fi

# 去程 TCP SYN 目标端口：必须是本 VPS 对外可访问的 TCP 监听端口。
# 默认 443；可通过 VPS_TCP_PORT=实际端口 覆盖。
VPS_TCP_PORT="${VPS_TCP_PORT:-443}"
if ! [[ "$VPS_TCP_PORT" =~ ^[0-9]{1,5}$ ]] || (( VPS_TCP_PORT < 1 || VPS_TCP_PORT > 65535 )); then
    echo "[ERROR] VPS_TCP_PORT 必须是 1-65535 之间的端口号。"
    exit 1
fi

# ---------- 去程 ASN 探测点 ----------
OUT_NAMES=("电信" "移动" "联通")
OUT_ASNS=("AS4134" "AS9808" "AS4837")
OUT4_OUTPUTS=()
OUT4_CODES=()
OUT6_OUTPUTS=()
OUT6_CODES=()

# ---------- 回程目标：广西省级三网 Zstatic TCP-Ping 探针 ----------
# 地址来源：NodeSeek 收录的全国三网 TCP-Ping IPv4 / IPv6 地址。
# 这里是广西省级探针，不承诺精确到南宁市。
LABELS=(
    "广西电信v4"
    "广西移动v4"
    "广西联通v4"
    "广西电信v6"
    "广西移动v6"
    "广西联通v6"
)
TARGETS=(
    "gx-ct-v4.ip.zstaticcdn.com"
    "gx-cm-v4.ip.zstaticcdn.com"
    "gx-cu-v4.ip.zstaticcdn.com"
    "gx-ct-v6.ip.zstaticcdn.com"
    "gx-cm-v6.ip.zstaticcdn.com"
    "gx-cu-v6.ip.zstaticcdn.com"
)
FAMILIES=(4 4 4 6 6 6)
TARGET_PORT=80
RESOLVED_TARGETS=()
RETURN_OUTPUTS=()
RETURN_CODES=()

resolve_target() {
    local host="$1" family="$2" resolved=""
    if command -v getent >/dev/null 2>&1; then
        if [[ "$family" == "6" ]]; then
            resolved=$(getent ahostsv6 "$host" 2>/dev/null | awk 'NR==1 {print $1; exit}')
        else
            resolved=$(getent ahostsv4 "$host" 2>/dev/null | awk 'NR==1 {print $1; exit}')
        fi
    fi
    printf '%s' "$resolved"
}

print_raw_trace() {
    local raw="$1"
    printf '  [原始输出：当前格式未识别为标准跳点，以下保留 NextTrace 响应供排查]\n'
    printf '%s\n' "$raw" | sed -e '/MapTrace URL:/d' -e '/Trace Stopped:/d'
}

# 总次数：3/6 次去程（取决于 VPS 是否有 IPv6）+ 6 次回程
OUTBOUND4_COUNT=0
OUTBOUND6_COUNT=0
if [[ "$HAS_GLOBALPING" -eq 1 && -n "$VPS_IPV4" ]]; then
    OUTBOUND4_COUNT=3
fi
if [[ "$HAS_GLOBALPING" -eq 1 && -n "$VPS_IPV6" ]]; then
    OUTBOUND6_COUNT=3
fi
TOTAL=$((OUTBOUND4_COUNT + OUTBOUND6_COUNT + 6))
PROGRESS=0

printf '\n============================================================\n'
printf ' gx_nexttrace-3net：广西三网 IPv4 / IPv6 双程检测\n'
printf ' VPS IPv4：%s\n' "${VPS_IPV4:-获取失败}"
printf ' VPS IPv6：%s\n' "${VPS_IPV6:-未检测到}"
printf ' VPS 去程 TCP 端口：%s\n' "$VPS_TCP_PORT"
printf ' 回程探针 TCP 端口：%s\n' "$TARGET_PORT"
printf ' 测试时间：%s\n' "$(date '+%Y-%m-%d %H:%M:%S')"
printf ' 本次共执行 %s 项测试\n' "$TOTAL"
printf '============================================================\n'

# ---------- 去程：三网 Globalping 探测点 -> VPS IPv4 ----------
if [[ "$OUTBOUND4_COUNT" -eq 3 ]]; then
    for i in 0 1 2; do
        PROGRESS=$((PROGRESS + 1))
        printf '\n[%d/%d] 正在检测去程：%s %s -> VPS IPv4（TCP SYN/%s）\n' "$PROGRESS" "$TOTAL" "${OUT_NAMES[$i]}" "${OUT_ASNS[$i]}" "$VPS_TCP_PORT"
        printf '       目标地址：%s\n' "$VPS_IPV4"
        printf '       探测来源：Globalping %s\n' "${OUT_ASNS[$i]}"
        OUT4_OUTPUTS[$i]=$(NO_COLOR=1 TERM=dumb nexttrace --tcp --port "$VPS_TCP_PORT" --from "${OUT_ASNS[$i]}" "$VPS_IPV4" 2>&1)
        OUT4_CODES[$i]=$?
        if [[ "${OUT4_CODES[$i]}" -eq 0 ]]; then
            printf '[%d/%d] 完成：%s 去程 IPv4\n' "$PROGRESS" "$TOTAL" "${OUT_NAMES[$i]}"
        else
            printf '[%d/%d] 有异常（退出代码 %s）：%s 去程 IPv4，继续下一项。\n' "$PROGRESS" "$TOTAL" "${OUT4_CODES[$i]}" "${OUT_NAMES[$i]}"
        fi
    done
else
    printf '\n[INFO] 去程 IPv4 未执行：'
    if [[ "$HAS_GLOBALPING" -ne 1 ]]; then
        printf '当前 NextTrace 不支持 --from（Globalping）。\n'
    else
        printf '没有获取到 VPS 公网 IPv4。\n'
    fi
fi

# ---------- 去程：三网 Globalping 探测点 -> VPS IPv6（如 VPS 有 IPv6） ----------
if [[ "$OUTBOUND6_COUNT" -eq 3 ]]; then
    for i in 0 1 2; do
        PROGRESS=$((PROGRESS + 1))
        printf '\n[%d/%d] 正在检测去程：%s %s -> VPS IPv6（TCP SYN/%s）\n' "$PROGRESS" "$TOTAL" "${OUT_NAMES[$i]}" "${OUT_ASNS[$i]}" "$VPS_TCP_PORT"
        printf '       目标地址：%s\n' "$VPS_IPV6"
        printf '       探测来源：Globalping %s\n' "${OUT_ASNS[$i]}"
        OUT6_OUTPUTS[$i]=$(NO_COLOR=1 TERM=dumb nexttrace --tcp --port "$VPS_TCP_PORT" --from "${OUT_ASNS[$i]}" "$VPS_IPV6" 2>&1)
        OUT6_CODES[$i]=$?
        if [[ "${OUT6_CODES[$i]}" -eq 0 ]]; then
            printf '[%d/%d] 完成：%s 去程 IPv6\n' "$PROGRESS" "$TOTAL" "${OUT_NAMES[$i]}"
        else
            printf '[%d/%d] 有异常（退出代码 %s）：%s 去程 IPv6，继续下一项。\n' "$PROGRESS" "$TOTAL" "${OUT6_CODES[$i]}" "${OUT_NAMES[$i]}"
        fi
    done
else
    if [[ -n "$VPS_IPV6" && "$HAS_GLOBALPING" -eq 1 ]]; then
        printf '\n[INFO] 去程 IPv6 未执行：当前条件不满足。\n'
    else
        printf '\n[INFO] VPS 未检测到可用公网 IPv6，跳过去程 IPv6；六项回程 IPv4/IPv6 仍会继续测试。\n'
    fi
fi

# ---------- 回程：VPS -> 六个指定目标 ----------
for i in 0 1 2 3 4 5; do
    PROGRESS=$((PROGRESS + 1))
    fam="${FAMILIES[$i]}"
    printf '\n[%d/%d] 正在检测回程：%s（IPv%s）\n' "$PROGRESS" "$TOTAL" "${LABELS[$i]}" "$fam"
    resolved=$(resolve_target "${TARGETS[$i]}" "$fam")
    RESOLVED_TARGETS[$i]="$resolved"
    if [[ -z "$resolved" ]]; then
        printf '       探针域名：%s\n' "${TARGETS[$i]}"
        printf '       [ERROR] 域名解析失败，且没有已核实的备用 IP；跳过本项。\n'
        RETURN_OUTPUTS[$i]="目标解析失败：${TARGETS[$i]}"
        RETURN_CODES[$i]=2
        continue
    fi
    printf '       测试目标 IP：%s\n' "$resolved"
    printf '       探针域名：%s:%s\n' "${TARGETS[$i]}" "$TARGET_PORT"
    if [[ "$fam" == "6" ]]; then
        RETURN_OUTPUTS[$i]=$(NO_COLOR=1 TERM=dumb nexttrace -6 --tcp --port "$TARGET_PORT" "$resolved" 2>&1)
    else
        RETURN_OUTPUTS[$i]=$(NO_COLOR=1 TERM=dumb nexttrace -4 --tcp --port "$TARGET_PORT" "$resolved" 2>&1)
    fi
    RETURN_CODES[$i]=$?
    if [[ "${RETURN_CODES[$i]}" -eq 0 ]]; then
        printf '[%d/%d] 完成：%s 回程\n' "$PROGRESS" "$TOTAL" "${LABELS[$i]}"
    else
        printf '[%d/%d] 有异常（退出代码 %s）：%s，继续下一项。\n' "$PROGRESS" "$TOTAL" "${RETURN_CODES[$i]}" "${LABELS[$i]}"
    fi
done

printf '\n[INFO] 所有测试已结束，正在整理双程线路汇总和详细路由...\n'

# ---------- 识别线路标签 ----------
classify_route() {
    printf '%s\n' "$1" | awk '
        function add(label) {
            if (!seen[label]) {
                seen[label] = 1
                labels[++count] = label
            }
        }
        {
            gsub(/\033\[[0-9;]*[[:alpha:]]/, "")
            if ($1 !~ /^[0-9]+$/ || NF < 2) next
            line = $0

            if (line ~ /CN2-GIA/) add("电信CN2GIA [精品线路]")
            else if (line ~ /AS4809|CN2-BackBone|CN2-Global/) add("电信CN2GT [优质线路]")

            if (line ~ /AS9929|CNC-BACKBONE/) add("联通9929 [优质线路]")
            if (line ~ /AS4837|CU169-BACKBONE/) add("联通4837 [普通线路]")
            if (line ~ /AS58807|CMIN2-NET/) add("移动CMIN2 [精品线路]")
            if (line ~ /AS9808|AS560[0-9]+|AS24400|CMNET/) add("移动CMI [普通线路]")
            if (line ~ /AS4134/ && line !~ /CN2/) add("电信163 [普通线路]")
        }
        END {
            for (i = 1; i <= count; i++) print labels[i]
        }
    '
}

print_tags() {
    local tags="$1" tag
    if [[ -z "$tags" ]]; then
        printf '检测不到已知线路的 ASN'
        return
    fi
    while IFS= read -r tag; do
        [[ -z "$tag" ]] && continue
        case "$tag" in
            *'精品线路'*|*'优质线路'*) printf '\033[32m%s\033[0m  ' "$tag" ;;
            *) printf '%s  ' "$tag" ;;
        esac
    done <<< "$tags"
}

extract_probe() {
    printf '%s\n' "$1" | sed -n 's/^[[:space:]]*>[[:space:]]*//p' | head -n 1
}

# ---------- 将路由格式化为：延迟 | ASN | 骨干网 | 地理/运营商 ----------
format_hops() {
    printf '%s\n' "$1" | awk '
        function add_times(s, value) {
            while (match(s, /[0-9]+([.][0-9]+)?[[:space:]]*ms/)) {
                value = substr(s, RSTART, RLENGTH)
                sub(/[[:space:]]*ms$/, "", value)
                if ((value + 0) > 0) times[++time_count] = value + 0
                s = substr(s, RSTART + RLENGTH)
            }
        }

        function flush(i, j, x, rtt, meta, n, tok, idx, asn, network, info) {
            if (!active) return

            if (ip == "*" || time_count == 0) {
                print "*"
            } else {
                for (i = 1; i <= time_count; i++) sorted[i] = times[i]
                for (i = 2; i <= time_count; i++) {
                    x = sorted[i]
                    j = i - 1
                    while (j >= 1 && sorted[j] > x) {
                        sorted[j + 1] = sorted[j]
                        j--
                    }
                    sorted[j + 1] = x
                }

                if (time_count % 2)
                    rtt = sprintf("%.2f ms", sorted[(time_count + 1) / 2])
                else
                    rtt = sprintf("%.2f ms", (sorted[time_count / 2] + sorted[time_count / 2 + 1]) / 2)

                meta = hopline
                sub(/^[[:space:]]*[0-9]+[[:space:]]+[^[:space:]]+[[:space:]]*/, "", meta)
                n = split(meta, tok, /[[:space:]]+/)
                asn = "*"
                network = "*"
                info = "*"
                idx = 1

                if (tok[1] ~ /^AS[0-9]+$/) {
                    asn = tok[1]
                    idx = 2
                } else if (tok[1] == "*") {
                    idx = 2
                }

                if (tok[idx] ~ /^\[[^]]+\]$/) {
                    network = tok[idx]
                    idx++
                } else if (tok[idx] == "*") {
                    idx++
                }

                for (i = idx; i <= n; i++) {
                    if (tok[i] ~ /^(RFC1918|RFC6598|RFC4193)$/) continue
                    if (info == "*") info = tok[i]
                    else info = info " " tok[i]
                }
                if (info == "") info = "*"

                printf "\033[36m%-12s\033[0m \033[33m%-10s\033[0m \033[32m%-20s\033[0m %s\n", rtt, asn, network, info
            }

            active = 0
            time_count = 0
            for (i in times) delete times[i]
            for (i in sorted) delete sorted[i]
        }

        {
            gsub(/\033\[[0-9;]*[[:alpha:]]/, "")
            sub(/\r$/, "")

            if ($1 ~ /^[0-9]+$/ && NF >= 2) {
                flush()
                active = 1
                ip = $2
                hopline = $0
                add_times($0)
                next
            }

            if (active && /ms/) {
                add_times($0)
                next
            }
        }
        END { flush() }
    '
}

# ---------- 取 NextTrace API 行 ----------
API_LINE=""
for raw in "${OUT4_OUTPUTS[@]}" "${OUT6_OUTPUTS[@]}" "${RETURN_OUTPUTS[@]}"; do
    API_LINE=$(printf '%s\n' "$raw" | grep -m1 '\[NextTrace API\]' || true)
    [[ -n "$API_LINE" ]] && break
done

# ============================================================
# 第一部分：上游及双程线路汇总
# ============================================================
printf '\n'
printf '%s\n' '-------------------------------上游及回程线路检测-------------------------------'
printf 'VPS IPv4：%s    VPS IPv6：%s    去程 TCP SYN/%s\n\n' "${VPS_IPV4:-获取失败}" "${VPS_IPV6:-未检测到}" "$VPS_TCP_PORT"

for i in 0 1 2; do
    if [[ "$OUTBOUND4_COUNT" -eq 3 ]]; then
        tags=$(classify_route "${OUT4_OUTPUTS[$i]}")
        probe=$(extract_probe "${OUT4_OUTPUTS[$i]}")
        printf '去程%-4s %-7s -> VPS IPv4  ' "${OUT_NAMES[$i]}" "${OUT_ASNS[$i]}"
        [[ -n "$probe" ]] && printf '[探测点：%s]  ' "$probe"
        print_tags "$tags"
        printf '\n'
    else
        printf '去程%-4s -> VPS IPv4  未执行（Globalping 或 VPS IPv4 不可用）\n' "${OUT_NAMES[$i]}"
    fi
done

printf '\n%s\n' '------------------------------- 去程 IPv6 -------------------------------'
if [[ "$OUTBOUND6_COUNT" -eq 3 ]]; then
    for i in 0 1 2; do
        tags=$(classify_route "${OUT6_OUTPUTS[$i]}")
        probe=$(extract_probe "${OUT6_OUTPUTS[$i]}")
        printf '去程%-4s %-7s -> VPS IPv6  ' "${OUT_NAMES[$i]}" "${OUT_ASNS[$i]}"
        [[ -n "$probe" ]] && printf '[探测点：%s]  ' "$probe"
        print_tags "$tags"
        printf '\n'
    done
else
    printf '去程三网 IPv6 -> VPS IPv6  未执行（VPS 未检测到公网 IPv6，或 Globalping 不可用）\n'
fi

printf '\n'
for i in 0 1 2 3 4 5; do
    if [[ "$i" -eq 3 ]]; then
        printf '\n%s\n' '------------------------------- 回程 IPv6 -------------------------------'
    fi
    tags=$(classify_route "${RETURN_OUTPUTS[$i]}")
    printf '回程%-18s %-40s ' "${LABELS[$i]}" "${RESOLVED_TARGETS[$i]:-${TARGETS[$i]}}"
    print_tags "$tags"
    printf '\n'
done

printf '\n准确线路自行查看详细路由，本测试结果仅作参考。\n'
printf '去程使用 Globalping ASN 探测点，探测点城市不保证位于广西或代表本地家庭宽带。\n'
printf '回程目标为广西省级 Zstatic 探针，不代表南宁市某个具体机房或家庭宽带。\n'
printf '去程 TCP SYN 需要 VPS_TCP_PORT 对公网开放；默认 443，可用 VPS_TCP_PORT=实际端口 覆盖。\n'
printf '同一目标地址出现多个线路标签时，可能已越过汇聚层，后续标签不一定代表端到端承载线路。\n'

# ============================================================
# 第二部分：三网去程详细路由
# ============================================================
printf '\n%s\n' '--------------------------------三网去程路由检测--------------------------------'
[[ -n "$API_LINE" ]] && printf '%s\n' "$API_LINE"

if [[ "$OUTBOUND4_COUNT" -eq 3 ]]; then
    for i in 0 1 2; do
        printf '\n%s 去程 IPv4 - Globalping %s -> VPS %s\n' "${OUT_NAMES[$i]}" "${OUT_ASNS[$i]}" "$VPS_IPV4"
        probe=$(extract_probe "${OUT4_OUTPUTS[$i]}")
        [[ -n "$probe" ]] && printf '探测点：%s\n' "$probe"
        hops=$(format_hops "${OUT4_OUTPUTS[$i]}")
        if [[ -n "$hops" ]]; then printf '%s\n' "$hops"; else print_raw_trace "${OUT4_OUTPUTS[$i]}"; fi
        [[ "${OUT4_CODES[$i]}" -ne 0 ]] && printf '[NextTrace 退出代码：%s]\n' "${OUT4_CODES[$i]}"
    done
else
    printf '去程 IPv4 未执行：NextTrace 需支持 --from，且 VPS 必须有可用公网 IPv4。\n'
fi

if [[ "$OUTBOUND6_COUNT" -eq 3 ]]; then
    for i in 0 1 2; do
        printf '\n%s 去程 IPv6 - Globalping %s -> VPS %s\n' "${OUT_NAMES[$i]}" "${OUT_ASNS[$i]}" "$VPS_IPV6"
        probe=$(extract_probe "${OUT6_OUTPUTS[$i]}")
        [[ -n "$probe" ]] && printf '探测点：%s\n' "$probe"
        hops=$(format_hops "${OUT6_OUTPUTS[$i]}")
        if [[ -n "$hops" ]]; then printf '%s\n' "$hops"; else print_raw_trace "${OUT6_OUTPUTS[$i]}"; fi
        [[ "${OUT6_CODES[$i]}" -ne 0 ]] && printf '[NextTrace 退出代码：%s]\n' "${OUT6_CODES[$i]}"
    done
else
    printf '\n去程 IPv6 未执行：VPS 未检测到公网 IPv6，或 Globalping 不可用。\n'
fi

# ============================================================
# 第三部分：三网回程详细路由
# ============================================================
printf '\n%s\n' '--------------------------------三网回程路由检测--------------------------------'
[[ -n "$API_LINE" ]] && printf '%s\n' "$API_LINE"

for i in 0 1 2 3 4 5; do
    fam="${FAMILIES[$i]}"
    short_label="${LABELS[$i]%v[46]}"
    printf '\n%s - TCP SYN/%s IPv%s - traceroute to %s, 30 hops max\n' "$short_label" "$TARGET_PORT" "$fam" "${RESOLVED_TARGETS[$i]:-${TARGETS[$i]}}"
    hops=$(format_hops "${RETURN_OUTPUTS[$i]}")
    if [[ -n "$hops" ]]; then
        printf '%s\n' "$hops"
    else
        print_raw_trace "${RETURN_OUTPUTS[$i]}"
    fi
    [[ "${RETURN_CODES[$i]}" -ne 0 ]] && printf '[NextTrace 退出代码：%s]\n' "${RETURN_CODES[$i]}"
done

printf '\n%s\n' '-------------------------------------------------------------------------------'
printf '双程 TCP SYN 检测完成。没有生成日志文件。完成时间：%s\n' "$(date '+%Y-%m-%d %H:%M:%S')"
