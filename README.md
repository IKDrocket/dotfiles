# dotfiles

新しい Mac での開発環境を素早く再現するための設定ファイル集。

## セットアップ

見本をコピーしてから `setup.sh` を実行します。`.zshrc.local` と `.gitconfig` のコピーが無いと `setup.sh` はエラーで止まります。`mise.local.toml` だけは任意です。

```bash
git clone https://github.com/ikdrocket/dotfiles.git ~/dotfiles
cd ~/dotfiles
cp home/.zshrc.local.sample home/.zshrc.local
cp home/.gitconfig.sample home/.gitconfig
cp mise.local.toml.sample mise.local.toml   # 任意。この端末だけのパッケージを入れるなら
# .zshrc.local にこの端末だけの設定を、.gitconfig に自分の名前とメールを、
# mise.local.toml にこの端末だけのパッケージを書いてから。
./setup.sh
```

`setup.sh` がやるのは mise を動かせる状態にするところまでです。

1. **Xcode CLI ツール** と **Rosetta**（Apple Silicon）
2. **Homebrew**
3. **mise**（`mise.toml` の宣言を適用するのが mise 自身なので、ここだけ brew で直接入れます）
4. `mise bootstrap` の呼び出し

残りは `mise.toml` の宣言が引き受けます。

| フェーズ | 宣言 | 内容 |
| --- | --- | --- |
| packages | `[bootstrap.packages]` | brew と cask。共通の `mise.toml` に、この端末だけの `mise.local.toml` が足される |
| repos | `[bootstrap.repos]` | 自作 skill のリポジトリを `~/skills` へ clone |
| dotfiles | `[dotfiles]` | シンボリックリンク |
| tools | `~/.config/mise/config.toml` の `[tools]` | 言語・CLI のバージョン |
| task | `[tasks.bootstrap]` | skill の取得・VS Code 拡張・MCP 登録 |

最後の `[tasks.bootstrap]` は、どれかが失敗しても後続を続けます。直して `mise run apply` を再実行してください。

## 2 回目以降

環境プロファイル（`private` / `work`）を使っていた Mac で初めて `pull` したときは、`apply` の前に末尾の「環境プロファイル廃止からの移行」を読んでください。順番を逆にするとログインのたびにエラーが出ます。

```bash
mise run apply        # 全部まとめて再適用（中身は mise bootstrap --skip-dirty）
```

一部だけやり直すときは次のとおりです。

```bash
mise bootstrap --only packages      # パッケージだけ
mise bootstrap --only dotfiles      # シンボリックリンクだけ
mise run skills:update              # skill だけ（~/.agent-skills を作り直す）
mise run gh:extensions              # gh 拡張だけ
mise run vscode:extensions          # VS Code 拡張だけ
mise run mcp:setup                  # MCP の登録だけ
mise run claude:settings            # ~/.claude/settings.json が無ければひな形をコピー（あれば触らない）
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

やめる dotfile は行を消すだけでは symlink が残ります。`mode = "absent"` を立てて `apply` してください。ただし実ファイルに置き換える dotfile（`~/.claude/settings.json`）は `absent` を使いません（実ファイルまで消えるため）。専用タスク `claude:settings` が symlink を外します。

`~/.claude/settings.json` は PC ごとの実ファイルで、dotfiles にあるのはひな形（`home/.claude/settings.template.json`）だけです。Claude Code や Orca がこの PC で書き換える内容（許可したコマンド、フック、`model`）を public のリポジトリに入れないためで、`claude:settings` が無いときだけ 1 回コピーします。ひな形を直しても既存の PC には反映されないので、必要なら手で足してください。ひな形に `disableBypassPermissionsMode` を入れないのは意図どおりで、Orca のワーカーが bypass モードで動くためです。`model` も PC ごとに選ぶので入れていません。

**他の PC での移行（symlink だった PC）:** `pull` の前に `~/.claude/settings.json` の実体をコピーして控えておいてください（または旧版の `claude:settings` を先に流す）。`pull` するとリンク先の `home/.claude/settings.json` が消えて壊れたリンクになり、`claude:settings` はひな形から作り直すので、その PC で積み上がった許可リストが上書きされます。控えから戻せば元どおりです。

`~/.claude/` 配下は Claude Code が管理しているため、動作中に貼った symlink が消されます（`~/.claude/CLAUDE.md` と `~/.claude/skills` で起きます）。`apply` しても `mise dotfiles diff` に残り続けるときは、Claude Code を終了してから `apply` してください。

## 仕事用 PC の追加設定

仕事用 PC では、`mise run claude:settings` でできる `~/.claude/settings.json`（PC ごとの実ファイル。このリポジトリには置かない）に、次を手で足します。職場名・社内ホスト名・上限額などはこのファイルにだけ書き、このリポジトリには書きません。

1. **既定モデル**: `"model": "sonnet"` を足します。設計のときだけ `/model opusplan` に切り替え（plan モードが Opus、実行が Sonnet）、終わったら `/model sonnet` に戻します。
2. **使用額の見える化**: `env` に `CLAUDE_MONTHLY_LIMIT_USD`（月の上限、USD）と、必要なら `CLAUDE_COST_SCALE`（倍率、既定 1）を足します。ステータスラインの額は `cost.total_cost_usd` による API 料金換算の推計で、組織の請求と同じ数字とは限りません。週に 1 回、組織の個人別使用額のレポートと突き合わせ、比率を `CLAUDE_COST_SCALE` に入れて補正します。台帳に入るのは、この PC でステータスラインが描画された間の消費だけです（`-p` の非対話実行は入りません）。
3. **外部へ送るもの**: ひな形の `enabledPlugins` の `codex@openai-codex` と `extraKnownMarketplaces` は、業務のコードが外部のサービスへ送られうるので、社内ルールを確認するまで外します。
4. **sandbox**: `sandbox.network.allowedDomains` は GitHub と npm だけです。社内のレジストリ・Git ホストなど、仕事で使うホストを足します。
5. **引き継ぎファイル**: `/clear` の前に lean-dev が `.claude/handoff.local.md` を書きます。各リポジトリで `.git/info/exclude` に `.claude/handoff.local.md` を 1 行足し、コミットされないようにします。

理由: 額を下げる効果の大半は既定モデルを Sonnet にすることから来ます（同じ作業で Opus の約 45%、質は同等）。subagent への委譲（`scout`・`implementer`・`reviewer`）は、短い会話では委譲のたびに文脈を読み直すため、Sonnet 単独の約 2 倍の額になり、質も変わりません。そのため agent は既定では使わず、会話が長くなったときに名前を挙げて手で呼びます。

## 管理ファイル一覧

配置先の一覧は `mise.toml` の `[dotfiles]` がそのまま一覧です。宛先をキー、リポジトリ内の実体を `source` に書いてあります。表を二重に持つと必ずずれるので、ここには書きません。

## ディレクトリ構造

```
dotfiles/
├── setup.sh                 # セットアップスクリプト（メインエントリポイント）
├── mise.toml                # 共通の宣言（パッケージ・配置先・clone・タスク）
├── mise.local.toml.sample   # この端末だけの差分の見本（実体は git 管理外）
├── .gitignore
├── README.md
├── CLAUDE.md
├── home/                    # $HOME のミラー（配下がそのまま ~ に配置される）
│   ├── .zshrc
│   ├── .zshrc.local.sample  # ~/.zshrc.local の見本（実体は git 管理外）
│   ├── .gitconfig.sample    # ~/.gitconfig の見本（実体は git 管理外）
│   ├── .vimrc
│   ├── .config/
│   │   ├── mise/config.toml
│   │   ├── starship.toml
│   │   ├── nvim/            # lazy.nvim ベースの Neovim 設定
│   │   └── zellij/config.kdl
│   └── .claude/
│       ├── settings.template.json  # ~/.claude/settings.json のひな形（実体は PC ごと）
│       ├── statusline.sh    # 使用額の台帳つきステータスライン
│       └── agents/          # subagent 定義（scout / implementer / reviewer）
├── agents/                  # Claude Code / Codex 共有の常時読み込み指示
│   ├── AGENTS.md            # ~/.claude/AGENTS.md と ~/.codex/AGENTS.md の実体
│   └── CLAUDE.md            # ~/.claude/CLAUDE.md の実体。AGENTS.md を @import するだけ
├── scripts/
│   ├── backup-conflicting-dotfiles.sh  # pre-dotfiles フックで実ファイルを .bak へ退避
│   ├── backup-conflicting-dotfiles.test.sh
│   └── statusline.test.sh
├── via/
│   └── EPOMAKER Split65/    # キーボードレイアウト設定
├── ghostty/
│   └── config
└── vscode/
    ├── settings.json
    ├── keybindings.json
    └── extensions.txt
```

skill の実体はこのリポジトリにありません。別のプライベートリポジトリにあり、`mise run skills:update` が `~/.agent-skills` を作り直して `~/.claude/skills` と `~/.agents/skills` がそこを指します。

Orca ボットの中身（`~/.orca/bots`）も別のプライベートリポジトリにあり、`mise run orca:bots` が clone します（`[vars] orca_bots_repo`）。既に `~/.orca/bots` があれば触らず、gh 未ログインや権限なしのときは飛ばします。

どのリポジトリを使うかは `mise.toml` の `[vars] skills_repo` の 1 行だけで決まります。`[bootstrap.repos]` の clone 先 URL と `pre-repos` の可視性チェックがそこを参照するので、自分のリポジトリに差し替えるならここ 1 か所です。

自作 skill をまったく使わないなら消すところは 4 か所あります。`[vars] skills_repo`、`[bootstrap.repos]` の行、`pre-repos` フック全体、`skills:update` の `gh skill install "$HOME/skills"` の行です。`pre-repos` は `[bootstrap.repos]` が空でも走り、前半の gh 認証ゲートが非対話実行を止めるので、可視性チェックだけでなくフックごと消します。入れたい公開 skill は `skills:update` の `external` 配列に書きます。

## 除外ファイル（機密情報）

以下のファイルは機密情報を含むため管理対象外:

- `~/.npmrc` — npm 認証トークン
- `~/.ssh/` — SSH 秘密鍵
- `~/.aws/credentials` — AWS 認証情報
- `home/.zshrc.local` — この端末だけのシェル設定とアカウント ID を書く。`~/.zshrc.local` へリンクする。見本は `home/.zshrc.local.sample`
- `home/.gitconfig` — マシンごとの Git ユーザー。`~/.gitconfig` へリンクする。見本は `home/.gitconfig.sample`

## シンボリックリンクの確認

```bash
ls -la ~ | grep '\->'
ls -la ~/.config/mise/
ls -la ~/Library/Application\ Support/Code/User/
```

## 環境プロファイル廃止からの移行

`mise.local.toml` と `~/.zshrc.local` は git 管理外なので、`pull` しただけでは揃いません。環境プロファイル（`private` / `work`）を使っていた Mac では、**`apply` の前に** シェルの参照を外してください。順番を逆にするとログインのたびに `source: no such file or directory` が出ます。

```bash
cd ~/dotfiles && git pull

# 1. 先に ~/.zshrc.local から廃止した参照を外す
#    - source "$HOME/.config/zsh/private.zsh" / work.zsh の行を削る
#      （中身が要るなら、その行の代わりに alias などを直接書く）
#    - export MISE_ENV=... の行を削る（もう読まれない）

# 2. そのあとで symlink を消させる
mise dotfiles apply        # ~/.config/zsh/*.zsh が removed と出る
rmdir ~/.config/zsh        # 空になったディレクトリを片付ける

# 3. この端末だけのパッケージを宣言する（任意）
cp mise.local.toml.sample mise.local.toml
mise run apply
```

`mise.toml` の `[dotfiles]` にある `# ── 退役中 ──` の `absent` 行は、両方の Mac がこの手順を終えてから削ってください。先に削ると mise が symlink に触らなくなり、宛先の無いリンクが残ります（`mise dotfiles diff` にも出ません）。
