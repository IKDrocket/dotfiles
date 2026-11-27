#!/usr/bin/env bash
set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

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
# 1. Xcode Command Line Tools のインストール
# ──────────────────────────────────────────
xcode-select -p &>/dev/null || {
  echo "==> Installing Xcode Command Line Tools..."
  xcode-select --install
  until xcode-select -p &>/dev/null; do sleep 5; done
}

# ──────────────────────────────────────────
# 2. Rosetta のインストール（Apple Silicon 向け）
# ──────────────────────────────────────────
# Intel 製アプリの互換実行が不要な場合はコメントアウト
if [[ "$(uname -m)" == "arm64" ]] && ! pgrep -q oahd; then
  echo "==> Installing Rosetta..."
  softwareupdate --install-rosetta --agree-to-license
fi

# ──────────────────────────────────────────
# 3. Homebrew のインストール
# ──────────────────────────────────────────
command -v brew &>/dev/null || {
  echo "==> Installing Homebrew..."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  [[ "$(uname -m)" == "arm64" ]] && eval "$(/opt/homebrew/bin/brew shellenv)"
}

# ──────────────────────────────────────────
# 5. mise でツールのインストール
# ──────────────────────────────────────────
if command -v mise &>/dev/null; then
  echo "==> Installing tools via mise..."
  mise install --config "$DOTFILES_DIR/home/.config/mise/config.toml"
else
  echo "==> mise not found. Skipping tool installation. Install mise and re-run."
fi

# ──────────────────────────────────────────
# 6. mise.toml の宣言をまとめて適用する
# ──────────────────────────────────────────
# パッケージ・clone・シンボリックリンク・ツールと、[tasks.bootstrap]（skill の
# 取得・VS Code 拡張・MCP 登録）までここで走る。
mise bootstrap -E "$ENV_NAME"

echo ""
echo "==> Setup complete! Reloading shell..."
exec $SHELL -l
