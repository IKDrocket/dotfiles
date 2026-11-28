#!/usr/bin/env bash
# backup-conflicting-dotfiles.sh の挙動テスト。
#   bash scripts/backup-conflicting-dotfiles.test.sh
set -uo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/backup-conflicting-dotfiles.sh"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/bcd-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "FAIL: $1"; exit 1; }

# 宛先が実ファイル → .bak へ退避する
printf 'real\n' > "$tmp/real.conf"

# 宛先が symlink → 触らない（mise が貼り替えるので退避は不要）
printf 'src\n' > "$tmp/src.conf"
ln -s "$tmp/src.conf" "$tmp/link.conf"

# .bak が既にある → 上書きせず連番で避ける
printf 'new\n' > "$tmp/taken.conf"
printf 'OLD BACKUP\n' > "$tmp/taken.conf.bak"

# 宛先が存在しない → 何もしない
missing="$tmp/missing.conf"

bash "$SCRIPT" "$tmp/real.conf" "$tmp/link.conf" "$tmp/taken.conf" "$missing" >/dev/null || fail "終了コードが非ゼロ"

[ ! -e "$tmp/real.conf" ] || fail "real.conf が残っている"
[ -f "$tmp/real.conf.bak" ] || fail "real.conf.bak が作られていない"
[ "$(cat "$tmp/real.conf.bak")" = "real" ] || fail "real.conf.bak の中身が違う"

[ -L "$tmp/link.conf" ] || fail "symlink の link.conf が触られた"
[ ! -e "$tmp/link.conf.bak" ] || fail "symlink を退避してしまった"

[ "$(cat "$tmp/taken.conf.bak")" = "OLD BACKUP" ] || fail "既存の .bak を上書きした"
[ -f "$tmp/taken.conf.bak.1" ] || fail "taken.conf.bak.1 が作られていない"
[ "$(cat "$tmp/taken.conf.bak.1")" = "new" ] || fail "taken.conf.bak.1 の中身が違う"

[ ! -e "$missing.bak" ] || fail "存在しない宛先に .bak を作った"

# 宛先が ~/... 形式 → $HOME に展開して退避する。
# mise dotfiles diff は mise.toml のキーをそのまま出すので、引数なしで呼ばれたときは
# この形で渡ってくる。変数に入ったチルダは bash が展開しない。
printf 'tilde\n' > "$tmp/tilde.conf"
# shellcheck disable=SC2088  # 展開されないチルダを渡すのがこのケースの趣旨
HOME="$tmp" bash "$SCRIPT" '~/tilde.conf' >/dev/null || fail "チルダ形式で非ゼロ終了"
[ ! -e "$tmp/tilde.conf" ] || fail "チルダ形式の宛先が退避されていない"
[ -f "$tmp/tilde.conf.bak" ] || fail "チルダ形式で .bak が作られていない"
[ "$(cat "$tmp/tilde.conf.bak")" = "tilde" ] || fail "チルダ形式の .bak の中身が違う"

# 何も退避するものが無ければ終了コード 0 で静かに終わる
out="$(bash "$SCRIPT" "$missing" 2>&1)" || fail "退避対象なしで非ゼロ終了"
[ -z "$out" ] || fail "退避対象なしで出力した: $out"

echo "PASS: 退避 5 ケース（実ファイル / symlink / .bak 衝突 / 不在 / チルダ形式）"
