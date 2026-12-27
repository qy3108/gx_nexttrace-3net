#!/usr/bin/env bash
# 广西三网 IPv4 / IPv6 回程检测，输出格式仿照用户示例

export PATH="$HOME/.local/bin:$PATH"

# NextTrace 检查
if ! command -v nexttrace >/dev/null 2>&1; then
    echo "[ERROR] 没有找到 nexttrace，请先安装 NextTrace。"
    exit 1
fi

# 自动获取 VPS IPv4（仅用于页首显示）
VPS_IP=""
if command -v curl >/dev/null 2>&1; then
    VPS_IP=$(curl -4fsS --connect-timeout 5 --max-time 8 https://api.ipify.org 2>/dev/null | tr -d '[:space:]')
    if [[ -z "$VPS_IP" ]]; then
        VPS_IP=$(curl -4fsS --connect-timeout 5 --max-time 8 https://ipv4.icanhazip.com 2>/dev/null | tr -d '[:space:]')
    fi
fi
[[ -n "$VPS_IP" ]] || VPS_IP="未知"

LABELS=(
    "广西南宁电信v4"
    "广西南宁移动v4"
    "广西梧州联通v4"
    "广西梧州移动v6"
    "广西梧州联通v6"
    "广西南宁电信v6"
)
TARGETS=(
    "124.226.211.129"
    "111.12.17.93"
    "182.90.12.1"
    "2409:8a5c:5230:7eb4::1"
    "2408:825c:5020:a535::1"
    "240e:105:26:460:3000::2"
)
FAMILIES=(4 4 4 6 6 6)
TRACE_OUTPUTS=()
TRACE_CODES=()

# 逐项执行探测：进度实时显示，原始结果暂存后统一排版；不写日志文件
for i in "${!TARGETS[@]}"; do
    progress=$((i + 1))
    total="${#TARGETS[@]}"
    fam="${FAMILIES[$i]}"

    printf '\n[%d/%d] 正在检测：%s（IPv%s）\n' \
        "$progress" "$total" "${LABELS[$i]}" "$fam"
    printf '       目标地址：%s\n' "${TARGETS[$i]}"
    printf '       请稍候，NextTrace 正在探测路由...\n'
    
    if [[ "$fam" == "6" ]]; then
        TRACE_OUTPUTS[$i]=$(NO_COLOR=1 TERM=dumb nexttrace -6 "${TARGETS[$i]}" 2>&1)
    else
        TRACE_OUTPUTS[$i]=$(NO_COLOR=1 TERM=dumb nexttrace -4 "${TARGETS[$i]}" 2>&1)
    fi
    TRACE_CODES[$i]=$?

    if [[ "${TRACE_CODES[$i]}" -eq 0 ]]; then
        printf '[%d/%d] 完成：%s\n' "$progress" "$total" "${LABELS[$i]}"
    else
        printf '[%d/%d] 结束但有异常（退出代码 %s）：%s，继续下一项。\n' \
            "$progress" "$total" "${TRACE_CODES[$i]}" "${LABELS[$i]}"
    fi
done

printf '\n[INFO] 六项探测已全部结束，正在整理线路汇总和详细路由...\n'

# 从真实响应的路由跳点识别线路类型，保持首次出现顺序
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

# 线路标签着色，优质/精品线路用绿色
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

# 将 NextTrace 原始输出转换为截图风格：延迟 | ASN | 骨干网 | 地理/运营商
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

            # 无响应的跳点只显示一个星号，与示例一致
            if (ip == "*") {
                print "*"
            } else if (time_count == 0) {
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

                # 多次探测取中位数，过滤 * ms 和 0.00 ms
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
                hop = $1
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

# 取第一条 NextTrace API 信息
API_LINE=""
for raw in "${TRACE_OUTPUTS[@]}"; do
    API_LINE=$(printf '%s\n' "$raw" | grep -m1 '\[NextTrace API\]' || true)
    [[ -n "$API_LINE" ]] && break
done

printf '\n'
printf '%s\n' '-------------------------------上游及回程线路检测-------------------------------'
printf 'VPS：%s    测试时间：%s\n\n' "$VPS_IP" "$(date '+%Y-%m-%d %H:%M:%S')"

for i in "${!TARGETS[@]}"; do
    tags=$(classify_route "${TRACE_OUTPUTS[$i]}")
    printf '%s  %s  ' "${LABELS[$i]}" "${TARGETS[$i]}"
    print_tags "$tags"
    printf '\n'
done

printf '\033[33m准确线路自行查看详细路由，本测试结果仅作参考\033[0m\n'
printf '\033[33m同一目标地址多个线路时，检测可能已越过汇聚层，除第一个线路外，后续信息可能无效\033[0m\n'
printf '%s\n' '--------------------------------三网回程路由检测--------------------------------'
[[ -n "$API_LINE" ]] && printf '%s\n' "$API_LINE"

for i in "${!TARGETS[@]}"; do
    fam="${FAMILIES[$i]}"
    short_label="${LABELS[$i]%v[46]}"
    printf '\n\033[33m%s\033[0m - ICMP v%s - traceroute to %s, 30 hops max\n' \
        "$short_label" "$fam" "${TARGETS[$i]}"

    hops=$(format_hops "${TRACE_OUTPUTS[$i]}")
    if [[ -n "$hops" ]]; then
        printf '%s\n' "$hops"
    else
        printf '[没有获取到路由跳点]\n'
    fi

    if [[ "${TRACE_CODES[$i]}" -ne 0 ]]; then
        printf '[NextTrace 退出代码：%s]\n' "${TRACE_CODES[$i]}"
    fi
done

printf '\n%s\n' '-------------------------------------------------------------------------------'
printf '全部完成。没有生成日志文件。\n'