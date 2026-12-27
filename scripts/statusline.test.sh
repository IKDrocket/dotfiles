#!/usr/bin/env bash
# home/.claude/statusline.sh の使用額台帳の挙動テスト。本物の ~/.claude には触れない。
#   bash scripts/statusline.test.sh
set -uo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/home/.claude/statusline.sh"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/statusline-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "FAIL: $1"; exit 1; }

export CLAUDE_SPEND_DIR="$tmp/spend"
export CLAUDE_SPEND_TODAY="2026-02-10"
unset CLAUDE_MONTHLY_LIMIT_USD CLAUDE_COST_SCALE

# ステータスライン用 JSON の模造品。引数: セッション ID、cost
feed() {
  printf '{"session_id":"%s","cost":{"total_cost_usd":%s},"model":{"display_name":"Test"},"context_window":{"used_percentage":12.5,"context_window_size":200000},"cwd":"%s"}' \
    "$1" "$2" "$tmp" | bash "$SCRIPT" 2>/dev/null
}
strip() { sed $'s/\x1b\\[[0-9;]*m//g'; }
ledger_sum() { cat "$CLAUDE_SPEND_DIR"/*.log 2>/dev/null | awk '{s+=$1} END{printf "%.2f", s+0}'; }

# 1. 初回表示では既存コストを計上しない
feed s1 5.00 >/dev/null
[ "$(ledger_sum)" = "0.00" ] || fail "初回表示で既存コストを計上した: $(ledger_sum)"

# 2. 増分が今日の台帳に入る（5.00 → 6.50 → 8.00 で +3.00）
feed s1 6.50 >/dev/null
feed s1 8.00 >/dev/null
[ "$(ledger_sum)" = "3.00" ] || fail "増分が違う: $(ledger_sum)"
[ -f "$CLAUDE_SPEND_DIR/2026-02-10.log" ] || fail "日別の台帳ができていない"
# 同じ値を再描画しても増えない
feed s1 8.00 >/dev/null
[ "$(ledger_sum)" = "3.00" ] || fail "再描画で増えた: $(ledger_sum)"

# 3. cost が 0 に戻っても（/clear 相当）二重計上も取りこぼしもしない
#    s2: 0 → 1.00 → 2.50 → 0（クリア）→ 0.30 → 0.80。s2 の実消費は 2.50 + 0.80 = 3.30
feed s2 0 >/dev/null
feed s2 1.00 >/dev/null
feed s2 2.50 >/dev/null
feed s2 0 >/dev/null
feed s2 0.30 >/dev/null
feed s2 0.80 >/dev/null
[ "$(ledger_sum)" = "6.30" ] || fail "cost が 0 に戻ったときの合計が違う: $(ledger_sum)（期待 6.30）"

#    0 を描画せずに 2.50 → 0.30 と直接下がる場合も取りこぼさない。s5 の実消費は 2.50 + 0.80 = 3.30
feed s5 0 >/dev/null
feed s5 2.50 >/dev/null
feed s5 0.30 >/dev/null
feed s5 0.80 >/dev/null
[ "$(ledger_sum)" = "9.60" ] || fail "cost が直接下がったときの合計が違う: $(ledger_sum)（期待 9.60）"

# 4. 別の日の台帳は今日に混ざらず、今月には入る。月末見込み = 今月 ÷ 日 × 月の日数
rm -rf "$CLAUDE_SPEND_DIR"; mkdir -p "$CLAUDE_SPEND_DIR"
echo 10.00 > "$CLAUDE_SPEND_DIR/2026-02-01.log"
echo 20.00 > "$CLAUDE_SPEND_DIR/2026-02-05.log"
echo 99.00 > "$CLAUDE_SPEND_DIR/2026-01-31.log"   # 先月分は含めない
echo 4.00 > "$CLAUDE_SPEND_DIR/2026-02-10.log"
out="$(feed s3 0 | strip)"
# 今月 34.00、10 日経過、2 月は 28 日 → 34 / 10 × 28 = 95.2 → 95
grep -q '今日 \$4.00' <<<"$out" || fail "今日の額が違う: $out"
grep -q '今月 \$34.00' <<<"$out" || fail "今月の額が違う: $out"
grep -q '見込 \$95' <<<"$out" || fail "月末見込みが違う: $out"

# 5. 閏年の 2 月は 29 日: 2028-02-10 → 34 / 10 × 29 = 98.6 → 99
mkdir -p "$tmp/leap"
echo 10.00 > "$tmp/leap/2028-02-01.log"; echo 20.00 > "$tmp/leap/2028-02-05.log"; echo 4.00 > "$tmp/leap/2028-02-10.log"
out="$(CLAUDE_SPEND_DIR="$tmp/leap" CLAUDE_SPEND_TODAY=2028-02-10 feed s3 0 | strip)"
grep -q '見込 \$99' <<<"$out" || fail "閏年の月末見込みが違う: $out"

# 6. 上限が空なら上限を出さない。あれば「今月 $x/上限」
grep -q '今月 \$34.00 ' <<<"$out" || fail "上限が空なのに上限らしき表示がある: $out"
out="$(CLAUDE_MONTHLY_LIMIT_USD=300 feed s3 0 | strip)"
grep -q '今月 \$34.00/300' <<<"$out" || fail "上限が表示されない: $out"

# 7. 倍率で推計を補正できる（1.5 倍 → 今日 6.00）
out="$(CLAUDE_COST_SCALE=1.5 feed s3 0 | strip)"
grep -q '今日 \$6.00' <<<"$out" || fail "倍率が効かない: $out"

# 8. jq が無くてもステータスラインは落ちず、台帳の表示だけが消える
mkdir -p "$tmp/bin"
for c in awk date git cat seq mkdir tr sed grep bash; do
  p="$(command -v "$c")" && ln -sf "$p" "$tmp/bin/$c"
done
out="$(printf '{"session_id":"x","cost":{"total_cost_usd":1}}' | PATH="$tmp/bin" bash "$SCRIPT" 2>/dev/null)"; rc=$?
[ "$rc" = 0 ] || fail "jq が無いと終了コードが非ゼロ: $rc"
[ -n "$out" ] || fail "jq が無いと何も出力しない"
[[ "$(strip <<<"$out")" != *今月* ]] || fail "jq が無いのに台帳を表示した"

# 9. 入力が壊れていても落ちない（空・不正 JSON・cost が数値でない）
for bad in '' 'not json' '{"session_id":"x","cost":{"total_cost_usd":"abc"}}'; do
  out="$(printf '%s' "$bad" | bash "$SCRIPT" 2>/dev/null)"; rc=$?
  [ "$rc" = 0 ] || fail "壊れた入力 [$bad] で終了コードが非ゼロ: $rc"
  [ -n "$out" ] || fail "壊れた入力 [$bad] で何も出力しない"
done

# 10. 台帳の置き場に書けなくても落ちない
out="$(CLAUDE_SPEND_DIR=/dev/null/nope feed s4 1 | strip)"; rc=$?
[ "$rc" = 0 ] || fail "書けない台帳で終了コードが非ゼロ"
[ -n "$out" ] || fail "書けない台帳で何も出力しない"

echo "OK"
