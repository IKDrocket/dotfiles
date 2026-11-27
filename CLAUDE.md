# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.
Think in English, interact with the user in Japanese.

## Overview

新しい Mac での開発環境を素早く再現するための dotfiles リポジトリ。パッケージ・配置先・clone・手続きをすべて `mise.toml` に宣言し、新規セットアップの入口は `setup.sh`、2 回目以降の再適用は `mise run apply`。

## Setup

```bash
# 新規 Mac セットアップ（全工程）
# 先に見本をコピーする。無いと setup.sh はエラーで止まる。
# 引数は private か work。zsh の選択は .zshrc.local の source。
cp home/.zshrc.local.sample home/.zshrc.local
cp home/.gitconfig.sample home/.gitconfig
./setup.sh private

# シンボリックリンクのみ再作成（dotfiles メンテナンス時）
mise dotfiles diff    # dry-run（何が変わるか表示するだけ）
mise dotfiles apply   # 実際に反映する

# 2 回目以降の再適用（全部）
mise run apply

# 一部だけ再実行
mise bootstrap --only packages -E private   # パッケージの再インストール
mise run mcp:setup                          # MCP の再登録
mise run skills:update                      # skill の再取得
mise run vscode:extensions                  # VS Code 拡張の再インストール
```

`mise dotfiles diff` が dry-run。`mise dotfiles apply` で反映する。宛先に実ファイルがあると `apply` は上書きを拒否して止まるため、`pre-dotfiles` フックの `scripts/backup-conflicting-dotfiles.sh` が先に `.bak` へ退避する。

## Architecture

`setup.sh` は Xcode CLI・Rosetta・Homebrew・mise を入れて `mise bootstrap -E <env>` を呼ぶだけ。あとは `mise.toml` の宣言が効く。パッケージは `[bootstrap.packages]`、配置先は `[dotfiles]`、clone は `[bootstrap.repos]`、手続き的な処理は `[bootstrap.hooks]` と `[tasks.*]`。

設定の大多数は `home/`（`$HOME` のミラー）に置き、リポジトリ上の階層がそのまま配置先になる（`home/.config/nvim` → `~/.config/nvim`）。`[dotfiles]` は宛先をキーにするので、ミラーに載らないもの（1 実体を複数箇所へ配るファンアウト、Library 配下の特殊パス）も同じ 1 行で書ける。link.sh 時代の「例外」という区別は無くなった。

## Key Files

- **`home/`** — `$HOME` のミラー。配下のファイルは同じ相対パスで `~` にリンクされる。
- **`mise.toml`** — 共通の宣言。パッケージは `[bootstrap.packages]`（`brew:X` と `brew-cask:X`）。環境差分は `mise.private.toml` か `mise.work.toml` で、どちらを読むかは `./setup.sh private` または `./setup.sh work`（`mise bootstrap -E <env>` に渡る）。環境別 config を読まずに走ると `pre-packages` フックが止める。zsh の選択は `~/.zshrc.local` が `private.zsh` か `work.zsh` を source する。
- **`shared/`** — Claude Code / Codex 共有の常時読み込み指示。`AGENTS.md`（共通グローバル指示）と `CLAUDE.md`。両ツールのグローバルパスに同じ実体をリンクする。Claude Code は `AGENTS.md` を読まないため、`CLAUDE.md`（`@~/.claude/AGENTS.md` を import するだけの薄いファイル）を経由させる。
- **skill** — 実体は別のプライベートリポジトリ `IKDrocket/skills`（`~/skills` へ clone）。`mise run skills:update` が作業用ディレクトリに自作と外部をすべて入れてから `~/.agent-skills` と丸ごと入れ替え、`~/.claude/skills` と `~/.agents/skills` はそこへの symlink。`~/.claude/skills` の symlink を貼り直すときだけ Claude Code を終了する（セッション実行中の変更は巻き戻される）。

## Adding a New Dotfile

1. `home/` 配下に、`$HOME` での配置先と同じ相対パスで設定ファイルを置く（例: `~/.config/foo/bar` → `home/.config/foo/bar`）。`home/` ミラーに載らないもの（1 実体を複数箇所へ配る、Library 配下など）はリポジトリ内の好きな場所でよい
2. `mise.toml` の `[dotfiles]` に 1 行足す。宛先がキー、実体が `source`。`source` は `mise.toml` のあるディレクトリ基準で解決される
3. `mise dotfiles diff` で差分を見てから `mise dotfiles apply` で反映する
4. `.gitignore` は `/*` のホワイトリスト方式。トップレベルに新しいファイルやディレクトリを足したら `!` 行を 1 行追加する

## Retiring a Dotfile

`[dotfiles]` から行を消しても、できている symlink は消えない（`--prune` は dotfile group 専用で、素のエントリには効かない）。やめるときは次の順で行う。

1. その行を `mode = "absent"` に書き換えて `mise dotfiles apply` を走らせる。宛先が削除される
2. 全マシンに行き渡ってから、`absent` の行自体を削る
