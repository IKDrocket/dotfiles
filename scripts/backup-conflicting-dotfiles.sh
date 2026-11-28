#!/usr/bin/env bash
# mise の [dotfiles] を貼る前に、宛先にある「実ファイル・実ディレクトリ」を退避する。
#
# mise dotfiles apply は宛先に実体があると
#   refusing to overwrite existing files (use --force)
# で止まり、--force は退避せず上書きする。新しい Mac では ~/.zshrc や
# VS Code の settings.json が実ファイルで先に存在するのが普通なので、
# これを退避してから apply する。
#
# mise.toml の [bootstrap.hooks] pre-dotfiles から呼ばれる。
#
# 使い方:
#   backup-conflicting-dotfiles.sh                 # mise dotfiles diff から宛先を得る
#   backup-conflicting-dotfiles.sh <path>...        # 宛先を明示（テスト用）
set -uo pipefail

targets=("$@")

if [ "${#targets[@]}" -eq 0 ]; then
  # mise が「差分あり」と判定した宛先だけを見る。
  # 出力例: dotfile differs: ~/.zshrc
  while IFS= read -r line; do
    targets+=("$line")
  done < <(mise dotfiles diff 2>/dev/null | sed -n 's/^dotfile differs: //p')
fi

[ "${#targets[@]}" -eq 0 ] && exit 0

for path in "${targets[@]}"; do
  # mise dotfiles diff は宛先を mise.toml のキーのまま出すので ~/... の形で来る。
  # 変数に入ったチルダは bash が展開しないため、ここで $HOME に直す。
  # 絶対パスで渡された宛先は先頭が ~/ でないのでそのまま通る。
  path="${path/#\~\//$HOME/}"

  # symlink は mise が貼り替えるので退避しない（壊れたリンクも同じ）
  [ -L "$path" ] && continue
  [ -e "$path" ] || continue

  dest="$path.bak"
  n=1
  while [ -e "$dest" ] || [ -L "$dest" ]; do
    dest="$path.bak.$n"
    n=$((n + 1))
  done

  mv "$path" "$dest" || exit 1
  echo "==> 退避: $path -> $dest"
done
