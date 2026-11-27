#!/usr/bin/env bash
# 新しい Mac をこのリポジトリから復元する入口。
#
#   cp home/.zshrc.local.sample home/.zshrc.local
#   cp home/.gitconfig.sample home/.gitconfig
#   ./setup.sh private      # または work
#
# ここでやるのは mise を動かせる状態にするところまで。あとは mise.toml の宣言
# （パッケージ・clone・シンボリックリンク・ツール）と [tasks.bootstrap]（skill の
# 取得・VS Code 拡張・MCP 登録）が引き受ける。
#
# 2 回目以降の再適用は ./setup.sh ではなく mise run apply。
set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DOTFILES_DIR"

case "${1:-}" in
  private|work) ENV_NAME="$1" ;;
  *)
    echo "Usage: $0 private|work" >&2
    exit 1
    ;;
esac

echo "==> Starting dotfiles setup from: $DOTFILES_DIR ($ENV_NAME)"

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
# リポジトリ直下の mise.toml / mise.<env>.toml を信頼させる。未信頼だと読まれない。
mise trust

# ──────────────────────────────────────────
# 5. mise.toml の宣言をまとめて適用する
# ──────────────────────────────────────────
mise bootstrap -E "$ENV_NAME"

echo ""
echo "==> Setup complete!"
echo "    2 回目以降の再適用: mise run apply"
echo "    ~/.zshrc.local に export MISE_ENV=$ENV_NAME を書いておくと -E が省ける"
echo ""
echo "==> Reloading shell..."
exec "$SHELL" -l
