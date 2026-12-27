# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.
Think in English, interact with the user in Japanese.

## Overview

新しい Mac での開発環境を素早く再現するための dotfiles リポジトリ。パッケージ・配置先・clone・手続きをすべて `mise.toml` に宣言し、新規セットアップの入口は `setup.sh`、2 回目以降の再適用は `mise run apply`。

## Setup

```bash
# 新規 Mac セットアップ（全工程）
# 先に見本をコピーする。無いと setup.sh はエラーで止まる。
# この端末だけの設定は .zshrc.local と mise.local.toml に書く（どちらも git 管理外）。
cp home/.zshrc.local.sample home/.zshrc.local
cp home/.gitconfig.sample home/.gitconfig
./setup.sh

# シンボリックリンクのみ再作成（dotfiles メンテナンス時）
mise dotfiles diff    # dry-run（何が変わるか表示するだけ）
mise dotfiles apply   # 実際に反映する

# 2 回目以降の再適用（全部）
mise run apply

# 一部だけ再実行
mise bootstrap --only packages              # パッケージの再インストール
mise run mcp:setup                          # MCP の再登録
mise run claude:settings                    # ~/.claude/settings.json が無ければひな形をコピー
mise run orca:bots                          # Orca ボットを ~/.orca/bots へ clone（あれば触らない）
mise run skills:update                      # skill の再取得
mise run gh:extensions                      # gh 拡張の再インストール
mise run vscode:extensions                  # VS Code 拡張の再インストール
mise run vscode:diff                        # 実機の VS Code 拡張と宣言の差分（何も変えない）
mise run vscode:export                      # 実機の拡張で vscode/extensions.txt を上書き（コミットは手で）
```

`mise dotfiles diff` が dry-run。`mise dotfiles apply` で反映する。宛先に実ファイルがあると `apply` は上書きを拒否して止まるため、`pre-dotfiles` フックの `scripts/backup-conflicting-dotfiles.sh` が先に `.bak` へ退避する。

## Architecture

`setup.sh` は Xcode CLI・Rosetta・Homebrew・mise を入れて `mise bootstrap` を呼ぶだけ（引数は取らない）。あとは `mise.toml` の宣言が効く。パッケージは `[bootstrap.packages]`、配置先は `[dotfiles]`、clone は `[bootstrap.repos]`、手続き的な処理は `[bootstrap.hooks]` と `[tasks.*]`。

設定の大多数は `home/`（`$HOME` のミラー）に置き、リポジトリ上の階層がそのまま配置先になる（`home/.config/nvim` → `~/.config/nvim`）。`[dotfiles]` は宛先をキーにするので、ミラーに載らないもの（1 実体を複数箇所へ配るファンアウト、Library 配下の特殊パス）も同じ 1 行で書ける。

## Key Files

- **`home/`** — `$HOME` のミラー。配下のファイルは同じ相対パスで `~` にリンクされる。
- **`mise.toml`** — 共通の宣言。パッケージは `[bootstrap.packages]`（`brew:X` と `brew-cask:X`）。この端末だけのパッケージは `mise.local.toml`（git 管理外。見本は `mise.local.toml.sample`）に書く。同じディレクトリにあれば常に読まれるので `-E` や `MISE_ENV` は不要。マージは足し算だけなので、共通から外したいものは `mise.toml` の側を消す。この端末だけのシェル設定は `~/.zshrc.local` に直接書く。
- **`agents/`** — Claude Code / Codex 共有の常時読み込み指示。`AGENTS.md`（共通グローバル指示）と `CLAUDE.md`。両ツールのグローバルパスに同じ実体をリンクする。Claude Code は `AGENTS.md` を読まないため、`CLAUDE.md`（`@~/.claude/AGENTS.md` を import するだけの薄いファイル）を経由させる。
- **`home/.claude/agents/`** — Claude Code の subagent 定義（`scout`・`implementer`・`reviewer`）。`~/.claude/agents` にディレクトリごとリンクする。既定では使わず、会話が長くなったときに名前を挙げて手で呼ぶ（description も自動委譲を誘わない書き方にしてある）。短い会話では委譲のたびに文脈を読み直すため、額が上がるだけで質は変わらない。職場・案件固有の定義は置かない。
- **`home/.claude/statusline.sh`** — ステータスライン。`cost.total_cost_usd`（API 料金換算の推計）の増分を `~/.claude/spend/` の日別台帳に追記し、今日・今月・月末見込みを出す。月の上限は環境変数 `CLAUDE_MONTHLY_LIMIT_USD`（PC ごとの `~/.claude/settings.json` の `env` に書く）。挙動テストは `bash scripts/statusline.test.sh`。職場 PC の設定手順は README の「仕事用 PC の追加設定」。
- **`~/.claude/settings.json`** — PC ごとの実ファイルで、dotfiles にはひな形 `home/.claude/settings.template.json` だけを置く（`[dotfiles]` にリンクの行は無い）。`claude:settings` タスクが無いときだけ 1 回コピーする。Claude Code / Orca が書き換える内容を public に入れないための構成なので、`home/.claude/settings.json` を作ってリンクし直さない。ひな形に `disableBypassPermissionsMode` が無いのは意図どおり（Orca のワーカーが bypass で動くため）。
- **skill** — 実体は別のプライベートリポジトリ（`~/skills` へ clone）。どのリポジトリかは `mise.toml` の `[vars] skills_repo` の 1 行で決まり、`[bootstrap.repos]` の URL と `pre-repos` の可視性チェックがそこを参照する。fork したときに直すのはこの 1 か所。`mise run skills:update` が作業用ディレクトリに自作と外部をすべて入れてから `~/.agent-skills` と丸ごと入れ替え、`~/.claude/skills` と `~/.agents/skills` はそこへの symlink。`~/.claude/` 配下の symlink を貼り直すときは Claude Code を終了する（動作中は貼った symlink が消される）。

## Adding a New Dotfile

1. `home/` 配下に、`$HOME` での配置先と同じ相対パスで設定ファイルを置く（例: `~/.config/foo/bar` → `home/.config/foo/bar`）。`home/` ミラーに載らないもの（1 実体を複数箇所へ配る、Library 配下など）はリポジトリ内の好きな場所でよい
2. `mise.toml` の `[dotfiles]` に 1 行足す。宛先がキー、実体が `source`。`source` は `mise.toml` のあるディレクトリ基準で解決される
3. `mise dotfiles diff` で差分を見てから `mise dotfiles apply` で反映する
4. `.gitignore` は `/*` のホワイトリスト方式。トップレベルに新しいファイルやディレクトリを足したら `!` 行を 1 行追加する

## Retiring a Dotfile

`[dotfiles]` から行を消しても、できている symlink は消えない（`--prune` は dotfile group 専用で、素のエントリには効かない）。やめるときは次の順で行う。

1. その行を `mode = "absent"` に書き換えて `mise dotfiles apply` を走らせる。宛先が削除される
2. 全マシンに行き渡ってから、`absent` の行自体を削る

例外: 実ファイルに置き換える dotfile（`~/.claude/settings.json`）は `absent` を使わない（実ファイルまで消える）。専用タスク `claude:settings` が symlink を外す。
