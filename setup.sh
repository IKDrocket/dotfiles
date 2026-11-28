#!/usr/bin/env bash
# 新しい Mac をこのリポジトリから復元する入口。
#
#   cp home/.zshrc.local.sample home/.zshrc.local
#   cp home/.gitconfig.sample home/.gitconfig
#   ./setup.sh
#
# ここでやるのは mise を動かせる状態にするところまで。あとは mise.toml の宣言
# （パッケージ・clone・シンボリックリンク・ツール）と [tasks.bootstrap]（skill の
# 取得・VS Code 拡張・MCP 登録）が引き受ける。
#
# 2 回目以降の再適用は ./setup.sh ではなく mise run apply。
set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DOTFILES_DIR"

# 環境プロファイル（private / work）は廃止した。この端末だけのパッケージは
# mise.local.toml に書く。旧習で引数を付けて叩いたときに黙って無視しないよう、
# インストールを何も始める前に止める。
if [[ $# -gt 0 ]]; then
  echo "error: この入口は引数を取りません（渡された: $*）" >&2
  echo "  ./setup.sh だけで実行してください。" >&2
  echo "  この端末だけのパッケージは mise.local.toml に書きます（見本: mise.local.toml.sample）。" >&2
  exit 1
fi

echo "==> Starting dotfiles setup from: $DOTFILES_DIR"

require_file() {
  local path="$1"
  local sample="$2"
  if [[ ! -f "$path" ]]; then
    echo "error: $path がありません。" >&2
    echo "  cp \"$sample\" \"$path\" を実行してから、setup.sh を再実行してください。" >&2
    exit 1
  fi
}
require_file "$DOTFILES_DIR/home/.zshrc.local" "$DOTFILES_DIR/home/.zshrc.local.sample"
require_file "$DOTFILES_DIR/home/.gitconfig" "$DOTFILES_DIR/home/.gitconfig.sample"

# ──────────────────────────────────────────
# 1. Xcode Command Line Tools
# ──────────────────────────────────────────
xcode-select -p &>/dev/null || {
  echo "==> Installing Xcode Command Line Tools..."
  xcode-select --install
  until xcode-select -p &>/dev/null; do sleep 5; done
}

# ──────────────────────────────────────────
# 2. Rosetta（Apple Silicon 向け）
# ──────────────────────────────────────────
# Intel 製アプリの互換実行が不要な場合はコメントアウト
if [[ "$(uname -m)" == "arm64" ]] && ! pgrep -q oahd; then
  echo "==> Installing Rosetta..."
  softwareupdate --install-rosetta --agree-to-license
fi

# ──────────────────────────────────────────
# 3. Homebrew
# ──────────────────────────────────────────
command -v brew &>/dev/null || {
  echo "==> Installing Homebrew..."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
}
# 入れた直後は PATH に乗っていないので通す
[[ -x /opt/homebrew/bin/brew ]] && eval "$(/opt/homebrew/bin/brew shellenv)"

# ──────────────────────────────────────────
# 4. mise
# ──────────────────────────────────────────
# mise 自身も mise.toml の [bootstrap.packages] に入っているが、それを適用する
# のが mise なので、ここだけは brew で直接入れる。
command -v mise &>/dev/null || {
  echo "==> Installing mise..."
  brew install mise
}
# リポジトリ直下の mise.toml / mise.local.toml を信頼させる。未信頼だと読まれない。
mise trust

# ──────────────────────────────────────────
# 5. mise.toml の宣言をまとめて適用する
# ──────────────────────────────────────────
mise bootstrap

echo ""
echo "==> Setup complete!"
echo "    2 回目以降の再適用: mise run apply"
echo ""
echo "==> Reloading shell..."
exec "$SHELL" -l
