# KG-Terminal

Ghostty + herdr + zsh を「AIコーディングエージェントを複数走らせる」ことに最適化したターミナル環境の設定一式。

- 設計の根拠・調査結果・導入計画は **[ghostty-custom-design.md](ghostty-custom-design.md)** を参照
- 対象環境: macOS (Apple Silicon) / Ghostty 1.3.1 / zsh + prezto + starship

> **⚠️ このリポジトリは公開されています。** API キー・トークンの実体を絶対にコミットしないこと。
> 機密は `~/.config/secrets.zsh`（git 管理外・`chmod 600`）に置き、`.zshrc` から source する運用。

---

## 構成

| レイヤ | 役割 | 実体 |
|---|---|---|
| Ghostty 1.3.1 | 描画・入力・ネイティブタブ | `config/ghostty/` |
| herdr | エージェント多重化・状態監視・セッション永続化 | 別途インストール（下記） |
| zsh + prezto + starship | 対話シェル・プロンプト | `home/zshrc`, `config/kg-nocturne/`, `config/starship/` |
| CLI ツール | fzf / eza / bat / rg / fd / zoxide / lazygit / delta | `config/kg-nocturne/tools.zsh` で配線 |

## ファイルの対応

| リポジトリ内 | 配置先 |
|---|---|
| `config/ghostty/config` | `~/.config/ghostty/config` |
| `config/ghostty/theme.conf` | `~/.config/ghostty/theme.conf` |
| `config/ghostty/keybinds.conf` | `~/.config/ghostty/keybinds.conf` |
| `config/kg-nocturne/kg-nocturne.zsh` | `~/.config/kg-nocturne/kg-nocturne.zsh` |
| `config/kg-nocturne/tools.zsh` | `~/.config/kg-nocturne/tools.zsh` |
| `config/kg-nocturne/nav.zsh` | `~/.config/kg-nocturne/nav.zsh`（tools.zsh から読み込み） |
| `config/kg-nocturne/cdi-bookmarks.example` | `~/.config/kg-nocturne/cdi-bookmarks` の書き方の例（実体は git 管理外） |
| `config/starship/starship.toml` | `~/.config/starship.toml` |
| `home/zshrc` | `~/.zshrc` |
| `git/delta.gitconfig` | `~/.gitconfig` に include or 個別設定 |

`backup/` には変更前の設定が日付付きで入っている（復元用）。

---

## 導入

### 1. 依存ツール

```bash
# ターミナル
brew install --cask ghostty
brew install --cask font-geist-mono-nerd-font

# CLI ツール
brew install starship zoxide fzf eza bat ripgrep fd lazygit git-delta yazi

# herdr（AIエージェント用マルチプレクサ）
# ※ Intel Homebrew 環境では brew install だと x86_64 が入るため、
#    Apple Silicon では公式インストーラを使う。
#    curl | sh で直接パイプせず、必ず中身を確認してから実行すること。
curl -fsSL https://herdr.dev/install.sh -o /tmp/herdr-install.sh
less /tmp/herdr-install.sh
sh /tmp/herdr-install.sh
```

### 2. 設定の配置

```bash
REPO="$(pwd)"
mkdir -p ~/.config/ghostty ~/.config/kg-nocturne

cp "$REPO"/config/ghostty/*            ~/.config/ghostty/
cp "$REPO"/config/kg-nocturne/*.zsh    ~/.config/kg-nocturne/
cp "$REPO"/config/starship/starship.toml ~/.config/starship.toml
cp "$REPO"/home/zshrc                  ~/.zshrc

git config --global include.path "$REPO/git/delta.gitconfig"
```

### 3. 自動生成物の作成

補完ファイルはリポジトリに含めていない（再生成できるため）。

```bash
mkdir -p ~/.config/kg-nocturne/completions
herdr completion zsh > ~/.config/kg-nocturne/completions/_herdr

# 既存の補完キャッシュが残っていると新規補完が登録されないので削除する
rm -f ~/.cache/prezto/zcompdump ~/.cache/prezto/zcompdump.zwc
```

### 4. 反映と検証

```bash
ghostty +validate-config    # → exit 0 であること
exec zsh
```

Ghostty 側は起動中のインスタンスに自動反映されないため、`cmd+shift+,` でリロード（または再起動）が必要。

---

## キーバインド

### Ghostty（Cmd 系に統一）

Ctrl 系は一切バインドしない。`ctrl+b` は herdr、`ctrl+d`/`ctrl+w` などは readline や Claude Code のものとして素通しする。

| 操作 | キー |
|---|---|
| Quick Terminal（グローバル） | `cmd+@` |
| 分割 右 / 下 | `cmd+d` / `cmd+shift+d` |
| ペイン移動 | `cmd+option+矢印` |
| ペインリサイズ | `cmd+ctrl+矢印` |
| ペインズーム | `cmd+shift+enter` |
| タブ | `cmd+t` / `cmd+1`〜`5` / `cmd+shift+[` `]` |
| プロンプト間ジャンプ | `cmd+↑` / `cmd+↓` |
| スクロールバック検索 | `cmd+f`（Ghostty 1.3 ネイティブ） |
| コマンドパレット | `cmd+shift+p`（同上） |
| 画面クリア / 書き出し | `cmd+k` / `cmd+shift+s` |

### herdr（プレフィックス `ctrl+b`）

| 操作 | キー |
|---|---|
| 分割 右 / 下 | `ctrl+b v` / `ctrl+b -` |
| 新規タブ | `ctrl+b c` |
| ワークスペース切替 / 新規 | `ctrl+b w` / `ctrl+b shift+n` |
| デタッチ（エージェントは生存） | `ctrl+b q` |
| キーバインド一覧 | `ctrl+b ?` |

### zsh（fzf）

| 操作 | キー |
|---|---|
| 履歴をあいまい検索 | `ctrl+r` |
| ファイル選択して挿入 | `ctrl+t` |
| ディレクトリを選んで cd | `alt+c`（左 Option） |

### zsh（fzf ナビゲーション: `nav.zsh`）

**迷ったら `kgh`（`alt+h`）**。全コマンドの一覧が出て、選んで Enter でそのまま実行できる（`ctrl+e` ならコマンドラインに入れて引数を足せる）。

| 分類 | コマンド | キー | 内容 |
|---|---|---|---|
| 移動 | `cdi [語]` | `alt+j` | 作業フォルダ一覧（git リポジトリ自動検出 ＋ 📌 ブックマーク、zoxide のよく行く順）から選んで cd。中で `ctrl+o` 中へ潜る / `ctrl+u` 一覧に戻る / `alt+o` Orca で開く |
| 移動 | `cdi-add` / `cdi-rm` | | ブックマークの追加 / 選んで削除 |
| 移動 | `cdr` / `up [n]` | | git ルートへ / 親フォルダを選んで上がる |
| Orca | `ops` | `alt+o` | Orca の全ワークスペースの進行状況（エージェント状態・PR・未読）。Enter で Orca のその画面へ / `alt+c` でそこへ cd / `ctrl+r` 更新 |
| Orca | `oo [パス]` | | 今いるプロジェクトを Orca で開く（未登録なら登録してから） |
| Git | `gco` | | ブランチを選んで切り替え（リモートは追跡ブランチを作成） |
| 開発 | `npr` | | package.json の scripts を選んで実行（bun / pnpm / yarn / npm 自動判別） |
| 開発 | `fport` / `fkill` | | LISTEN ポート一覧（Enter でブラウザ / `ctrl+x` で停止）/ プロセスを選んで停止 |

- 自動検出の対象は `KG_CDI_ROOTS`（既定 `~/仕事_Work ~/dev`）。`.zshrc` で `KG_CDI_ROOTS=(~/a ~/b)` と上書きできる
- Orca のフォルダ型ワークスペースは CLI から直接開けない（Orca 側の仕様）ため、Orca を前面に出してサイドバーから選ぶ案内になる
- コマンドを足したら `nav.zsh` の `KG_NAV_HELP` に 1 行足すと `kgh` に出る

---

## 復元

```bash
cp backup/20260828-pre-kg-terminal-v2/ghostty-config ~/.config/ghostty/config
rm -f ~/.config/ghostty/theme.conf ~/.config/ghostty/keybinds.conf

cp backup/20260828-pre-kg-terminal-v2/zshrc ~/.zshrc
rm -f ~/.config/kg-nocturne/tools.zsh

herdr server stop && rm -f ~/.local/bin/herdr

git config --global --unset core.pager
git config --global --unset interactive.diffFilter
```

---

## 設計上の要点

詳細は [ghostty-custom-design.md](ghostty-custom-design.md) にあるが、特に踏みやすい落とし穴を再掲する。

- **Ghostty は行末コメントを値の一部として解釈する。** `key = value  # コメント` は構文エラーになる。コメントは必ず独立行に書く。
- **`scrollback-limit` の単位はバイト**（行数ではない）。デフォルト 10MB、本設定は 100MB。
- **`fpath` への追加は `compinit` より前**に置く必要がある。`.zshrc` 先頭で設定している理由がこれ。
- **`alias grep='rg'` は採用しない。** rg は既定で `.gitignore` を無視しフラグ体系も異なるため、黙って別の結果を返す事故になる。
- **nodenv は削除ではなくガード方式。** 単純に消すと `.zprofile` が走らないサブシェルで壊れる。
