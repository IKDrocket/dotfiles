# dotfiles

新しい Mac での開発環境を素早く再現するための設定ファイル集。

## セットアップ

見本をコピーしてから `setup.sh` を実行します。見本のコピーが無いと `setup.sh` はエラーで止まります。

```bash
git clone https://github.com/ikdrocket/dotfiles.git ~/dotfiles
cd ~/dotfiles
cp home/.zshrc.local.sample home/.zshrc.local
cp home/.gitconfig.sample home/.gitconfig
# .zshrc.local にこの端末だけの設定を書き、.gitconfig に自分の名前とメールを書いてから。
./setup.sh
```

`setup.sh` がやるのは mise を動かせる状態にするところまでです。

1. **Xcode CLI ツール** と **Rosetta**（Apple Silicon）
2. **Homebrew**
3. **mise**（`mise.toml` の宣言を適用するのが mise 自身なので、ここだけ brew で直接入れます）
4. `mise bootstrap -E <env>` の呼び出し

残りは `mise.toml` の宣言が引き受けます。

| フェーズ | 宣言 | 内容 |
| --- | --- | --- |
| packages | `[bootstrap.packages]` | brew と cask。共通の `mise.toml` に、この端末だけの `mise.local.toml` が足される |
| repos | `[bootstrap.repos]` | `IKDrocket/skills` を `~/skills` へ clone |
| dotfiles | `[dotfiles]` | シンボリックリンク |
| tools | `~/.config/mise/config.toml` の `[tools]` | 言語・CLI のバージョン |
| task | `[tasks.bootstrap]` | skill の取得・VS Code 拡張・MCP 登録 |

最後の `[tasks.bootstrap]` は、どれかが失敗しても後続を続けます。直して `mise run apply` を再実行してください。

## 2 回目以降

```bash
mise run apply        # 全部まとめて再適用（中身は mise bootstrap --skip-dirty）
```

一部だけやり直すときは次のとおりです。

```bash
mise bootstrap --only packages      # パッケージだけ
mise bootstrap --only dotfiles      # シンボリックリンクだけ
mise run skills:update              # skill だけ（~/.agent-skills を作り直す）
mise run vscode:extensions          # VS Code 拡張だけ
mise run mcp:setup                  # MCP の登録だけ
```

この端末だけのパッケージは `mise.local.toml` が足します。`mise.toml` と同じディレクトリにあれば常に読まれるので、`-E` や `MISE_ENV` は要りません。

マージは足し算だけです。`mise.local.toml` から共通の宣言を取り消すことはできないので、共通から外したいものは `mise.toml` の側を消します。

### シンボリックリンクの再作成（メンテナンス時）

`mise dotfiles diff` が dry-run です。反映は `mise dotfiles apply`。

宛先に実ファイルがある場合、`apply` は上書きを拒否して止まります。`scripts/backup-conflicting-dotfiles.sh` が `pre-dotfiles` フックで `.bak` へ退避してから貼るので、新しい Mac でも止まりません。

```bash
mise dotfiles diff    # 何が変わるか表示するだけ
mise dotfiles apply   # 反映する
```

やめる dotfile は行を消すだけでは symlink が残ります。`mode = "absent"` を立てて `apply` してください。

## 管理ファイル一覧

配置先の一覧は `mise.toml` の `[dotfiles]` がそのまま一覧です。宛先をキー、リポジトリ内の実体を `source` に書いてあります。表を二重に持つと必ずずれるので、ここには書きません。

## ディレクトリ構造

```
dotfiles/
├── setup.sh                 # セットアップスクリプト（メインエントリポイント）
├── mise.toml                # 共通の宣言（パッケージ・配置先・clone・タスク）
├── mise.local.toml.sample  # この端末だけの差分の見本（実体は git 管理外）
├── .gitignore
├── README.md
├── CLAUDE.md
├── home/                    # $HOME のミラー（配下がそのまま ~ に配置される）
│   ├── .zshrc
│   ├── .zshrc.local.sample # ~/.zshrc.local の見本（実体は git 管理外）
│   ├── .gitconfig.sample  # ~/.gitconfig の見本（実体は git 管理外）
│   ├── .vimrc
│   ├── .config/
│   │   ├── mise/config.toml
│   │   ├── starship.toml
│   │   ├── nvim/            # lazy.nvim ベースの Neovim 設定
│   │   └── zellij/config.kdl
│   └── .claude/
│       ├── settings.json
│       └── statusline.sh
├── shared/                  # Claude Code / Codex 共有の常時読み込み指示
│   ├── AGENTS.md            # ~/.claude/AGENTS.md と ~/.codex/AGENTS.md の実体
│   └── CLAUDE.md            # ~/.claude/CLAUDE.md の実体。AGENTS.md を @import するだけ
├── scripts/
│   ├── backup-conflicting-dotfiles.sh  # pre-dotfiles フックで実ファイルを .bak へ退避
│   └── backup-conflicting-dotfiles.test.sh
├── via/
│   └── EPOMAKER Split65/    # キーボードレイアウト設定
├── ghostty/
│   └── config
└── vscode/
    ├── settings.json
    ├── keybindings.json
    └── extensions.txt
```

skill の実体はこのリポジトリにありません。プライベートリポジトリ `IKDrocket/skills` にあり、`mise run skills:update` が `~/.agent-skills` を作り直して `~/.claude/skills` と `~/.agents/skills` がそこを指します。

## 除外ファイル（機密情報）

以下のファイルは機密情報を含むため管理対象外:

- `~/.npmrc` — npm 認証トークン
- `~/.ssh/` — SSH 秘密鍵
- `~/.aws/credentials` — AWS 認証情報
- `home/.zshrc.local` — マシンごとのシェル差分。読む zsh 断片とアカウント ID を書く。`~/.zshrc.local` へリンクする。見本は `home/.zshrc.local.sample`
- `home/.gitconfig` — マシンごとの Git ユーザー。`~/.gitconfig` へリンクする。見本は `home/.gitconfig.sample`

## シンボリックリンクの確認

```bash
ls -la ~ | grep '\->'
ls -la ~/.config/mise/
ls -la ~/Library/Application\ Support/Code/User/
```
