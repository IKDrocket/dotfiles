# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.
Think in English, interact with the user in Japanese.

## Overview

新しい Mac での開発環境を素早く再現するための dotfiles リポジトリ。シンボリックリンクで設定ファイルを管理し、全工程の入口は `setup.sh`。再実行したい工程は単体スクリプトに切り出してある。

## Setup

```bash
# 新規 Mac セットアップ（全工程）
# 先に見本をコピーする。無いと setup.sh はエラーで止まる。
# 引数は private か work。zsh の選択は .zshrc.local の source。
cp home/.zshrc.local.sample home/.zshrc.local
cp home/.gitconfig.sample home/.gitconfig
./setup.sh private

# シンボリックリンクのみ再作成（dotfiles メンテナンス時）
./link.sh           # デフォルトは dry-run（実行予定の操作を表示するだけ）
./link.sh --apply   # 実際に反映する

# 一部だけ再実行
mise bootstrap --only packages -E private   # パッケージの再インストール
./claude/setup-mcp.sh
./claude/sync-skills.sh
./vscode/install-extensions.sh
```

`link.sh` はデフォルトで dry-run。削除・退避・リンク作成の予定を表示するだけで何も変更しない。実際に反映するには `--apply` を渡す（`setup.sh` は `--apply` 付きで呼ぶ）。

## Architecture

`setup.sh` が `link.sh` を呼び、リポジトリ内のファイルを `$HOME` にシンボリックリンクで配置する構成。設定の大多数は `home/`（`$HOME` のミラー）に置き、リポジトリ上の階層がそのまま配置先になる（`home/.config/nvim` → `~/.config/nvim`）。`link.sh` の `link_home` は home 相対パス 1 つから配置先を自動導出する。ミラーで表現できない 2 種類は例外として明示的に `link` する:

- **1 実体 → 複数箇所のファンアウト**: `shared/`（`AGENTS.md`・`skills/`）
- **Library 配下の特殊パス**: `vscode/`・`ghostty/`

## Key Files

- **`home/`** — `$HOME` のミラー。配下のファイルは同じ相対パスで `~` にリンクされる。
- **`mise.toml`** — 共通の宣言。パッケージは `[bootstrap.packages]`（`brew:X` と `brew-cask:X`）。環境差分は `mise.private.toml` か `mise.work.toml` で、どちらを読むかは `./setup.sh private` または `./setup.sh work`（`mise bootstrap -E <env>` に渡る）。環境別 config を読まずに走ると `pre-packages` フックが止める。zsh の選択は `~/.zshrc.local` が `private.zsh` か `work.zsh` を source する。
- **`shared/`** — Claude Code / Codex 共有の AI エージェント資産。`AGENTS.md`（共通グローバル指示）と `skills/`（Agent Skills 標準の SKILL.md 群）。両ツールのグローバルパスに同じ実体をリンクする（1 実体 → 複数箇所なので `home/` ミラーではなく例外扱い）。Claude Code は `AGENTS.md` を読まないため、`CLAUDE.md`（`@~/.claude/AGENTS.md` を import するだけの薄いファイル）を経由させる。
- **`claude/`** — Claude Code 関連の repo ツールで `$HOME` には配置しない（`setup-mcp.sh`・`sync-skills.sh`・`skills-manifest.txt`）。グローバル設定の実体は `home/.claude/` 側にある。

## Adding a New Dotfile

1. `home/` 配下に、`$HOME` での配置先と同じ相対パスで設定ファイルを置く（例: `~/.config/foo/bar` → `home/.config/foo/bar`）
2. `link.sh` に `link_home "<home 相対パス>"` を 1 行追加する（Library 配下やファンアウトが必要な場合のみ例外セクションに `link` を追加）
3. `.gitignore` は `/*` のホワイトリスト方式。`home/` 配下は追跡対象だが、`shared/skills/*` のように個別許可している箇所へ追加する場合は `!` 行も足す
4. `README.md` のリンク一覧を更新する
