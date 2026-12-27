#!/bin/bash
input=$(cat)

# ── Color helpers ──────────────────────────────────────────────────────────
GREEN='\e[38;2;151;201;195m'
YELLOW='\e[38;2;229;192;123m'
RED='\e[38;2;224;108;117m'
GRAY='\e[38;2;74;88;92m'
RESET='\e[0m'
DIM='\e[2m'

color_for_pct() {
    local pct=$1
    if [ "$pct" -ge 80 ]; then echo -n "$RED"
    elif [ "$pct" -ge 50 ]; then echo -n "$YELLOW"
    else echo -n "$GREEN"
    fi
}

format_tokens() {
    local tokens=$1
    if [ "$tokens" -ge 1000000 ] 2>/dev/null; then
        awk "BEGIN{printf \"%.0fM\", $tokens / 1000000}"
    elif [ "$tokens" -ge 1000 ] 2>/dev/null; then
        awk "BEGIN{printf \"%.0fK\", $tokens / 1000}"
    else
        echo -n "$tokens"
    fi
}

progress_bar() {
    local pct=$1
    local filled=$((pct / 10))
    local bar=""
    for i in $(seq 1 10); do
        if [ "$i" -le "$filled" ]; then bar="${bar}▰"
        else bar="${bar}▱"
        fi
    done
    echo -n "$bar"
}

# ── Parse stdin ────────────────────────────────────────────────────────────
MODEL=$(echo "$input" | jq -r '.model.display_name // "-"')
CONTEXT_SIZE=$(echo "$input" | jq -r '.context_window.context_window_size // 0')
CWD=$(echo "$input" | jq -r '.cwd // "."')
CTX_PCT=$(echo "$input" | jq -r '.context_window.used_percentage // 0' | awk '{printf "%d", $1}')
CURRENT=$(echo "$input" | jq -r 'if .context_window.current_usage then .context_window.current_usage | .input_tokens + .cache_creation_input_tokens + .cache_read_input_tokens else 0 end')

# Git diff stats (session-only)
ADDED=$(echo "$input" | jq -r '.cost.total_lines_added // 0' 2>/dev/null)
REMOVED=$(echo "$input" | jq -r '.cost.total_lines_removed // 0' 2>/dev/null)
[ -z "$ADDED" ] && ADDED=0
[ -z "$REMOVED" ] && REMOVED=0

# Branch
BRANCH=$(echo "$input" | jq -r '.git.branch // empty' 2>/dev/null)
if [ -z "$BRANCH" ]; then
    BRANCH=$(git -C "$CWD" branch --show-current 2>/dev/null || echo "-")
    [ -z "$BRANCH" ] && BRANCH="-"
fi

TOTAL_COST=$(echo "$input" | jq -r '.cost.total_cost_usd // empty' 2>/dev/null)
RL5H=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
RL7D=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

# ── 使用額の台帳 ────────────────────────────────────────────────────────────
# cost.total_cost_usd（API 料金換算の推計）の増分を、日別の台帳に追記する。
# 今日・今月の累計と月末見込みは台帳から出す。
#   CLAUDE_MONTHLY_LIMIT_USD  月の上限（USD）。空なら上限は表示しない
#   CLAUDE_COST_SCALE         推計を実績へ寄せる倍率（既定 1）
#   CLAUDE_SPEND_DIR          台帳の置き場（既定 ~/.claude/spend）
# 台帳に入るのは、この PC でこのスクリプトが描画された間の消費だけ。
# 初めて見たセッションの既存コストは計上しない（再開したセッションの二重計上を避ける）。
# cost が前回より小さくなったとき（/clear）は、前回までの値を繰り越して続ける。
SPEND_DIR="${CLAUDE_SPEND_DIR:-$HOME/.claude/spend}"
SPEND_LIMIT="${CLAUDE_MONTHLY_LIMIT_USD:-}"
SPEND_SCALE="${CLAUDE_COST_SCALE:-1}"
SPEND_DAY=""; SPEND_MON=""; SPEND_PROJ=""

is_num() { [[ "$1" =~ ^[0-9]+(\.[0-9]+)?$ ]]; }

record_spend() {
    # 台帳まわりの失敗でステータスライン全体を落とさない。失敗したら何も出さない。
    command -v jq >/dev/null 2>&1 || return 0
    is_num "$SPEND_SCALE" || SPEND_SCALE=1
    local today="${CLAUDE_SPEND_TODAY:-$(date +%F)}"
    local month="${today%-*}"
    local sid cost s last carry prev total
    mkdir -p "$SPEND_DIR/state" 2>/dev/null || return 0

    sid=$(echo "$input" | jq -r '.session_id // empty' 2>/dev/null | tr -cd 'A-Za-z0-9_-')
    cost="${TOTAL_COST:-0}"
    if [ -n "$sid" ] && is_num "$cost"; then
        s="$SPEND_DIR/state/$sid"
        last=""; carry=""; prev=""
        [ -f "$s" ] && read -r last carry prev < "$s"
        if ! { is_num "$last" && is_num "$carry" && is_num "$prev"; }; then
            last="$cost"; carry=0; prev="$cost"
        fi
        carry=$(awk -v c="$cost" -v l="$last" -v k="$carry" 'BEGIN{print (c<l)?k+l:k}')
        total=$(awk -v c="$cost" -v k="$carry" 'BEGIN{print c+k}')
        awk -v t="$total" -v p="$prev" 'BEGIN{x=t-p; if(x>0.0001) printf "%.4f\n", x}' \
            >> "$SPEND_DIR/$today.log" 2>/dev/null
        echo "$cost $carry $total" > "$s" 2>/dev/null
    fi

    SPEND_DAY=$(cat "$SPEND_DIR/$today.log" 2>/dev/null | awk -v k="$SPEND_SCALE" '{s+=$1} END{printf "%.2f", s*k}')
    SPEND_MON=$(cat "$SPEND_DIR/$month"-??.log 2>/dev/null | awk -v k="$SPEND_SCALE" '{s+=$1} END{printf "%.2f", s*k}')
    SPEND_PROJ=$(awk -v m="$SPEND_MON" -v d="$((10#${today##*-}))" -v y="${month%-*}" -v mo="${month#*-}" 'BEGIN{
        mo+=0; y+=0; dim=31
        if (mo==4||mo==6||mo==9||mo==11) dim=30
        else if (mo==2) dim=((y%4==0&&y%100!=0)||y%400==0)?29:28
        printf "%.0f", m/d*dim }')
}
record_spend 2>/dev/null || true

# ── Line 1 ─────────────────────────────────────────────────────────────────
CTX_COLOR=$(color_for_pct "$CTX_PCT")
printf "🤖 ${CTX_COLOR}%s${RESET} ${GRAY}│${RESET} 📊 ${CTX_COLOR}%s%%${RESET} ${GRAY}│${RESET} ✏️ ${CTX_COLOR}+%s/-%s${RESET} ${GRAY}│${RESET} 🔀 ${CTX_COLOR}%s${RESET}\n" \
    "$MODEL" "$CTX_PCT" "$ADDED" "$REMOVED" "$BRANCH"

# ── Line 2 ─────────────────────────────────────────────────────────────────
CTX_BAR=$(progress_bar "$CTX_PCT")
CTX_SIZE_DISPLAY=$(format_tokens "$CONTEXT_SIZE")
USED_DISPLAY=$(format_tokens "${CURRENT:-0}")
printf "${CTX_COLOR}📐 CTX  %s  %s%%${RESET}" "$CTX_BAR" "$CTX_PCT"
if [ "$CONTEXT_SIZE" != "0" ] && [ "$CONTEXT_SIZE" != "null" ]; then
    printf "  ${DIM}%s / %s tokens${RESET}" "$USED_DISPLAY" "$CTX_SIZE_DISPLAY"
fi
printf "\n"

# ── Line 3 ─────────────────────────────────────────────────────────────────
if [ -n "$TOTAL_COST" ] && [ "$TOTAL_COST" != "0" ]; then
    COST_DISPLAY=$(awk "BEGIN{printf \"\$%.2f\", $TOTAL_COST}" 2>/dev/null)
    printf "${GREEN}💰 %s${RESET}" "$COST_DISPLAY"
else
    printf "${DIM}💰 --${RESET}"
fi
if [ -n "$SPEND_MON" ]; then
    SPEND_COLOR="$GREEN"
    if [ -n "$SPEND_LIMIT" ] && is_num "$SPEND_LIMIT"; then
        case $(awk -v p="$SPEND_PROJ" -v l="$SPEND_LIMIT" \
            'BEGIN{ if (l>0 && p>l) print "r"; else if (l>0 && p>l*0.8) print "y"; else print "g" }') in
            r) SPEND_COLOR="$RED" ;;
            y) SPEND_COLOR="$YELLOW" ;;
        esac
    fi
    printf "  ${GRAY}│${RESET} ${SPEND_COLOR}今日 \$%s  今月 \$%s%s  見込 \$%s${RESET}" \
        "$SPEND_DAY" "$SPEND_MON" "${SPEND_LIMIT:+/$SPEND_LIMIT}" "$SPEND_PROJ"
fi
if [ -n "$RL5H" ] || [ -n "$RL7D" ]; then
    [ -n "$RL5H" ] && printf "  ${GRAY}│${RESET} ⏱ ${YELLOW}5h: %d%%${RESET}" "$RL5H"
    [ -n "$RL7D" ] && printf "  ${GRAY}│${RESET} 📅 ${YELLOW}7d: %d%%${RESET}" "$RL7D"
fi
printf "\n"
