# Ghostty カスタマイズ設計書 — KG-Terminal v2

| 項目 | 内容 |
|---|---|
| 文書名 | Ghostty カスタマイズ設計書 (KG-Terminal v2) |
| 作成日 | 2026-08-28 |
| 対象環境 | macOS (Darwin 25.2) / Apple M2 Pro / 16GB RAM / Ghostty 1.3.1 (stable) |
| 対象ユーザー | Keigo Ikeda (k-Grid) |
| ステータス | Draft v1.0 |

---

## 1. 目的と設計原則

### 1.1 目的

現行の KG-Nocturne 構成をベースに、以下を満たすターミナル環境を設計する。

1. **軽くて軽量** — 描画・起動・メモリのすべてで無駄を削る
2. **AIエージェント駆動が第一級市民** — Claude Code 等のエージェントを複数並列で走らせ、状態を見失わない
3. **Herdr の採用** — エージェント専用マルチプレクサでセッション永続化と状態監視を実現
4. **トップエンジニアの構成哲学を採用** — 「ターミナルエミュレータは薄く、道具は鋭く」
5. **現時点で最も効率のいい CLI** — 移動・検索・履歴・Git 操作の摩擦を最小化

### 1.2 設計原則

| # | 原則 | 意味 |
|---|---|---|
| P1 | **各層は一つの仕事だけ** | Ghostty は「描画と入力」、Herdr は「多重化と観測」、zsh は「対話」、エージェントは「作業」。層をまたいで機能を重複させない |
| P2 | **Ctrl キーはアプリのもの** | ターミナルエミュレータが Ctrl 系ショートカットを奪わない。Ctrl は readline / Claude Code / Herdr に届ける。Ghostty 操作は Cmd 系に統一（macOS 流儀） |
| P3 | **デフォルトに寄せる** | Ghostty はデフォルトが優秀。上書きは「理由を言える行だけ」。設定は少ないほど壊れない |
| P4 | **セッションはターミナルより長生き** | ウィンドウを閉じてもエージェントは死なない（Herdr のサーバーモデル） |
| P5 | **KG-Nocturne の美学は維持** | パレット・スプラッシュ・starship は既存アイデンティティを継承。軽量化と美観はトレードしない範囲で両立 |

---

## 2. 現状分析（As-Is）

### 2.1 環境調査結果

| 領域 | 現状 |
|---|---|
| ターミナル | Ghostty 1.3.1 / Metal レンダラ / KG-Nocturne カスタム config |
| シェル | zsh + prezto (syntax-highlighting / autosuggestions / completion 有効) |
| プロンプト | starship（KG-Nocturne カスタム。Claude 稼働インジケータ・ccusage トークン表示付き） |
| zsh 起動時間 | **約 0.30 秒**（実測 3 回平均） |
| 導入済みツール | starship / zoxide / fzf / eza / bat / ripgrep / fd / yazi / gh / bun / claude |
| 未導入 | **herdr** / mise / lazygit / delta / atuin / btop |
| Homebrew | **Intel 版（/usr/local）** — M2 Pro 上で Rosetta 2 経由 |
| ランタイム管理 | nodenv + rbenv + conda（conda は遅延化済み） |

### 2.2 現行設定の問題点（重要度順）

#### 🔴 A. scrollback-limit の単位誤り（実害あり）

```ini
# 現行
scrollback-limit = 50000
```

Ghostty の `scrollback-limit` は**行数ではなくバイト数**（デフォルト 10,000,000 = 10MB）。現行値 50000 は **約50KB ≒ 数百行**しか保持できず、Claude Code の長い出力はほぼ即座に流れて消える。AIエージェント運用では最も痛い設定ミス。

#### 🔴 B. Ctrl 系キーバインドがシェル/TUI の基本操作を奪っている

現行の ccmux 風バインドは、ターミナル内アプリに届くべきキーを Ghostty が横取りしている。

| 現行バインド | Ghostty 側の動作 | 本来の意味（奪われているもの） |
|---|---|---|
| `ctrl+d` | 分割(右) | シェル終了 (EOF)・fzf/less の半ページ送り |
| `ctrl+e` | 分割(下) | 行末移動 (readline) |
| `ctrl+w` | ペインを閉じる | 単語削除 (readline) |
| `ctrl+h/j/k/l` | ペイン移動 | Backspace / 改行 / kill-line / **画面クリア** |
| `shift+←→↑↓` | ペインリサイズ | TUI アプリのテキスト選択・範囲操作 |

Herdr は `ctrl+b` プレフィックスで操作するため、この方針のままでは Herdr・Claude Code・readline すべてと衝突し続ける。**Ctrl/Shift 単独系は全廃し、Cmd 系へ移行する**（→ 4.3）。

#### 🟡 C. 指定フォントが未インストール

`font-family = "GeistMono Nerd Font"` ほか 3 候補すべてが未インストール（フォントディレクトリ・Ghostty の `+list-fonts` 双方で確認）。現在は Ghostty 内蔵の JetBrains Mono に暗黙フォールバックしており、config のフォント指定は空振りしている。

#### 🟡 D. nodenv init の二重実行

`.zprofile` と `.zshrc` の両方で `eval "$(nodenv init -)"` が走っており、起動時間を無駄に消費（ログインシェルでは 2 回実行される）。

#### 🟢 E. Homebrew が Rosetta 2 経由（中長期課題)

/usr/local の Intel Homebrew のため、CLI ツール群が x86_64 バイナリで動作。動くが、M2 ネイティブ比で起動・実行にペナルティ。全面移行はコストが大きいので Phase 3（任意）とする。

### 2.3 現行設定の良い点（維持するもの)

- KG-Nocturne パレット・カーソル・選択色（アイデンティティとして維持)
- `shell-integration-features = cursor,sudo,title`（OSC 133 プロンプト追跡が有効)
- `macos-option-as-alt = true`（Claude Code の Alt 系キー操作に必須)
- `confirm-close-surface` / `quit-after-last-window-closed = false`
- `mouse-hide-while-typing` / `copy-on-select = clipboard`
- 非アクティブペインの減光（unfocused-split-opacity）
- starship の Claude インジケータ・ccusage キャッシュ（すでに起動非ブロッキング設計)

---

## 3. 全体アーキテクチャ（To-Be）

### 3.1 レイヤ構成

```
┌─────────────────────────────────────────────────────┐
│ Layer 0  macOS                                      │
│   Quick Terminal (cmd+`) ← どこからでも1発呼び出し   │
├─────────────────────────────────────────────────────┤
│ Layer 1  Ghostty 1.3.1  「窓」                       │
│   描画(Metal) / 入力 / ネイティブタブ / テーマ        │
│   タブ = プロジェクト単位のコンテキスト               │
├─────────────────────────────────────────────────────┤
│ Layer 2  Herdr  「多重化と観測」                     │
│   ワークスペース / ペイン / エージェント状態サイドバー │
│   (working・blocked・done・idle) / デタッチ永続化     │
├─────────────────────────────────────────────────────┤
│ Layer 3  zsh + prezto + starship  「対話」           │
│   KG-Nocturne プロンプト / 補完 / シンタックス        │
├─────────────────────────────────────────────────────┤
│ Layer 4  CLI ツール  「道具」                        │
│   zoxide(移動) fzf(選択) eza(一覧) bat(閲覧)         │
│   rg/fd(検索) yazi(ファイラ) gh(GitHub) lazygit(Git) │
├─────────────────────────────────────────────────────┤
│ Layer 5  AI エージェント  「作業者」                  │
│   Claude Code (複数並列 / git worktree 分離)         │
└─────────────────────────────────────────────────────┘
```

### 3.2 責務分担の設計判断

| 決定 | 内容 | 理由 |
|---|---|---|
| **D1** | ペイン分割・セッション管理は **Herdr に一本化**。Ghostty ネイティブ分割は「Herdr を使わない単発作業」用の補助に降格 | Herdr はデタッチ可能でエージェントが生き残る (P4)。エージェント状態サイドバーは Ghostty 分割では得られない。tmux は導入しない（Herdr が代替） |
| **D2** | Ghostty のキーバインドは **Cmd 系のみ**。Ctrl は一切バインドしない | Herdr のプレフィックス `ctrl+b`、readline、Claude Code の Ctrl 系操作をすべて素通しにする (P2) |
| **D3** | フォントは **Ghostty 内蔵 JetBrains Mono + 内蔵 Nerd Font シンボル**をベースラインとし、Geist Mono Nerd Font は任意インストール | 外部依存ゼロで確実に動く。Ghostty はNerd Fontシンボルを内蔵しているため、通常フォントでもアイコンが表示できる |
| **D4** | Ghostty タブ = プロジェクト、Herdr ワークスペース = エージェント群 | 「どのプロジェクトか」はタブバーで、「どのエージェントが手待ちか」は Herdr サイドバーで、一目で判別 |
| **D5** | 履歴・移動・検索は zoxide + fzf を配線して完成させる（atuin は任意） | 既にインストール済みなのに fzf のキーバインド (Ctrl+R/T) が未配線。追加コストほぼゼロで効率が大きく上がる |

### 3.3 標準ワークフロー（1プロジェクトの作業風景)

```
Ghostty タブ「k-grid-app」
└─ herdr (ctrl+b プレフィックス)
   ├─ ワークスペース: k-grid-app
   │  ├─ ペイン1: claude          ← メインエージェント
   │  ├─ ペイン2: claude (worktree) ← 並列エージェント（別ブランチ)
   │  └─ ペイン3: bun run dev      ← 開発サーバー
   └─ サイドバー: 全エージェントの working/blocked/done/idle を常時表示

別アプリで作業中に確認したいとき:
  cmd+` → Quick Terminal が画面上部にスライドイン → herdr にアタッチして状態確認
```

---

## 4. Ghostty 設定設計

### 4.0 採用した実例パターン（トップエンジニアの構成調査より)

| 出典 | 採用したパターン | 本設計での扱い |
|---|---|---|
| **Mitchell Hashimoto**（Ghostty 作者）[本人の config](https://github.com/mitchellh/nixos-config/blob/main/users/mitchellh/ghostty.linux) | `cmd+d` / `cmd+shift+d` の分割、JetBrains Mono、`macos-option-as-alt = left`、テーマ指定すらない超ミニマル哲学 | 分割キー・Option 設定・「デフォルトに寄せる」原則 (P3) をそのまま採用 |
| **walterra** [Ghostty macOS config](https://walterra.dev/blog/2025-09-22-ghostty-macos-config) | 自動更新の再起動でセッションを失った実害から `window-save-state = always` + `auto-update = check` | エージェント保護設定として採用 |
| **Fredrik Averpil** [Ghostty on macOS](https://fredrikaverpil.github.io/blog/2024/12/04/ghostty-on-macos/) | `macos-titlebar-style = tabs`、「tmux の描画レイテンシが気になる」ためネイティブタブ派 | タイトルバー統合タブを採用。多重化は tmux でなく Herdr へ |
| **Daniel Miessler** [Claude Code + Ghostty](https://danielmiessler.com/blog/claude-code-neovim-ghostty-integration) | タブ=プロジェクト、分割=エージェント+補助シェルのレイアウト | レイアウト思想を採用。ただし同氏の `ctrl+h/j/k/l` ペイン移動は **不採用**（Herdr・readline と衝突するため。P2） |
| コミュニティ多数派 | JetBrains Mono が圧倒的多数、`font-thicken = true`（Retina）、config は10行前後で十分という共通見解 | フォールバック戦略・theme.conf の任意オプションに反映 |

**性能面の補強材料**: Ghostty はアイドルメモリ約24MB（iTerm2 の1/3以下）・スループット約3倍という比較報告があり、1.3.0 では大量出力時のレンダラロックが2〜5倍削減された。また **1.2.x には Claude Code の大量出力が引き金の重大メモリリーク（16GB機で70GB超消費の報告 → [作者による修正解説](https://mitchellh.com/writing/ghostty-memory-leak-fix)）があり 1.3.0 で修正済み**。本環境は 1.3.1 のため問題ないが、これが `auto-update = check` で安定版を追い続ける理由でもある。

### 4.0.1 実装時の落とし穴（Phase 1 実施で判明・2026-08-28）

| 事象 | 内容 |
|---|---|
| **行末コメントが値になる** | Ghostty は `key = value  # コメント` の行末コメントを**値の一部として解釈**して構文エラーになる。`window-save-state = always # 復元` は値 `"always # 復元"` と解釈され invalid。**コメントは必ず独立した行に書く** |
| `quick-terminal-size` は存在しない | 1.2.0 で追加という情報があったが、1.3.1 の `+show-config --default` に**当該キーは無い**。設定しても無効。本設計から除外済み |
| フォントの正式名 | Homebrew の `font-geist-mono-nerd-font` が登録するファミリー名は `GeistMono Nerd Font` ではなく **`GeistMono Nerd Font Mono`**。`ghostty +list-fonts` で実名を確認すること |
| 通知は既定でベルのみ | `notify-on-command-finish-action` の既定は `bell,no-notify`。デスクトップ通知を出すには **`no-bell,notify`** を明示（`no-` 接頭辞で個別に無効化できる） |

### 4.1 ファイル構成

設定は責務ごとに分割し、メイン config から include する（Ghostty の `config-file` ディレクティブ)。

```
~/.config/ghostty/
├── config              # 本体: 挙動・パフォーマンス・include 宣言
├── theme.conf          # KG-Nocturne パレット・見た目
├── keybinds.conf       # キーバインド（Cmd 系のみ)
└── config.v1.backup    # 現行設定の退避（ロールバック用)
```

### 4.2 本体 config（設計値と根拠)

```ini
# ~/.config/ghostty/config
# ═══════════════════════════════════════════════════════
#  KG-Terminal v2 — 挙動・パフォーマンス
#  原則: デフォルトが正しい行は書かない
# ═══════════════════════════════════════════════════════

config-file = theme.conf
config-file = keybinds.conf

# ─── Scrollback（バイト指定！ 旧設定の 50000 は 50KB だった)──
# AIエージェントの長出力に備え 100MB。遅延確保のため未使用分の
# メモリコストはゼロ。1.3 の cmd+f 検索と組み合わせてログを遡る
scrollback-limit = 100000000

# ─── Shell integration ────────────────────────────────
# sudo: sudo 後もインテグレーション維持 / path: PATH へ ghostty CLI 追加
# ssh-*: SSH 先へ環境変数と terminfo を伝播（リモートで herdr を使う場合も快適)
shell-integration = detect
shell-integration-features = cursor,sudo,title,path,ssh-env,ssh-terminfo

# ─── macOS ────────────────────────────────────────────
macos-titlebar-style = tabs
# 左 Option のみ Alt 化（Claude Code の Alt 系操作に必須)。
# 右 Option は記号・特殊文字入力用に温存 — Ghostty 作者 Mitchell と同設定
macos-option-as-alt = left
macos-non-native-fullscreen = visible-menu

# ─── ウィンドウ復元・誤操作防止 ─────────────────────────
# ※ 行末コメント禁止（値として解釈される）。コメントは行頭に。
# 再起動でタブ/ウィンドウ配置を復元
window-save-state = always
# プロセス実行中のみ確認（always は過剰)
confirm-close-surface = true
quit-after-last-window-closed = false

# ─── 更新（走行中エージェントの保護)────────────────────
# 自動更新の再起動でセッションを失わない。更新は通知のみ受けて手動適用
auto-update = check

# ─── マウス・クリップボード ────────────────────────────
mouse-hide-while-typing = true
copy-on-select = clipboard
# clipboard-paste-protection = true は既定で有効（複数行ペースト保護。
# エージェントへの長文貼り付けが多いので既定のまま維持)

# ─── 通知 ─────────────────────────────────────────────
# desktop-notifications = true は既定で有効（OSC 9/777 → macOS 通知センター)。
# 非フォーカス時、5秒超のコマンド完了を通知 (1.3+)。
# no-bell: Claude Code のビープで集中が切れるのを防ぐ（音なし・通知のみ）
notify-on-command-finish = unfocused
notify-on-command-finish-action = no-bell,notify

# ─── Quick Terminal ───────────────────────────────────
# ※ quick-terminal-size は 1.3.1 に存在しないため指定しない
quick-terminal-position = top
# 監視に常用するなら false へ
quick-terminal-autohide = true
```

**削られた行の根拠（P3: デフォルトに寄せる）**

| 削除した現行行 | 理由 |
|---|---|
| `window-vsync` 等の描画系 | 1.3.1 の既定 (`true`) が最適。Metal レンダラは無設定で最速 |
| `resize-overlay` 系 | 既定 (`after-first`) で十分 |
| `shell-integration = detect` 以外の統合系微調整 | 既定で機能する |

### 4.3 keybinds.conf（Ctrl 全廃 → Cmd 系へ)

```ini
# ~/.config/ghostty/keybinds.conf
# ═══════════════════════════════════════════════════════
#  原則 P2: Ctrl / Shift 単独はアプリ（herdr, claude, readline)のもの。
#  Ghostty の操作はすべて Cmd 系。
# ═══════════════════════════════════════════════════════

# ─── Quick Terminal（グローバル: どのアプリからでも)─────
keybind = global:cmd+grave_accent=toggle_quick_terminal

# ─── ネイティブ分割（Herdr を使わない単発作業用の補助)──
keybind = cmd+d=new_split:right
keybind = cmd+shift+d=new_split:down
keybind = cmd+alt+left=goto_split:left
keybind = cmd+alt+right=goto_split:right
keybind = cmd+alt+up=goto_split:top
keybind = cmd+alt+down=goto_split:bottom
keybind = cmd+shift+enter=toggle_split_zoom
keybind = cmd+ctrl+left=resize_split:left,30
keybind = cmd+ctrl+right=resize_split:right,30
keybind = cmd+ctrl+up=resize_split:up,15
keybind = cmd+ctrl+down=resize_split:down,15
keybind = cmd+ctrl+equal=equalize_splits

# ─── タブ = プロジェクト ───────────────────────────────
keybind = cmd+t=new_tab
keybind = cmd+shift+left_bracket=previous_tab
keybind = cmd+shift+right_bracket=next_tab
keybind = cmd+physical:one=goto_tab:1
keybind = cmd+physical:two=goto_tab:2
keybind = cmd+physical:three=goto_tab:3
keybind = cmd+physical:four=goto_tab:4
keybind = cmd+physical:five=goto_tab:5
keybind = cmd+physical:nine=last_tab

# ─── プロンプト間ジャンプ（OSC 133 / shell-integration 前提)──
# 長いエージェント出力を飛ばして前のプロンプトへ一瞬で戻る
keybind = cmd+up=jump_to_prompt:-1
keybind = cmd+down=jump_to_prompt:1

# ─── 画面・フォント ────────────────────────────────────
# cmd+f はバインドしない → 1.3 ネイティブのスクロールバック検索に譲る。
# cmd+shift+p のコマンドパレット、cmd+z の「閉じ操作 Undo」もネイティブ機能
keybind = cmd+k=clear_screen
keybind = cmd+shift+s=write_screen_file:open
keybind = cmd+plus=increase_font_size:1
keybind = cmd+minus=decrease_font_size:1
keybind = cmd+zero=reset_font_size

# ─── ウィンドウ ───────────────────────────────────────
keybind = cmd+n=new_window
keybind = cmd+enter=toggle_fullscreen
keybind = cmd+w=close_surface
keybind = cmd+q=quit
```

**移行対応表（筋肉の記憶の張り替え、2〜3日で慣れるレベル)**

| 操作 | 旧 (v1) | 新 (v2) | 備考 |
|---|---|---|---|
| 分割 右/下 | ctrl+d / ctrl+e | **cmd+d / cmd+shift+d** | Herdr 内では `ctrl+b v` / `ctrl+b -` |
| ペイン移動 | ctrl+h/j/k/l | **cmd+alt+矢印** | Herdr 内ではマウスクリックでも可 |
| リサイズ | shift+矢印 | **cmd+ctrl+矢印** | shift+矢印を TUI に返却 |
| ペインを閉じる | ctrl+w | **cmd+w** | ctrl+w を readline に返却 |
| 画面クリア | cmd+k | cmd+k | 変更なし |
| 画面書き出し | cmd+f | **cmd+shift+s** | cmd+f は 1.3 のスクロールバック検索に譲る |

### 4.4 theme.conf（KG-Nocturne 維持 + 軽量化)

```ini
# ~/.config/ghostty/theme.conf — KG-Nocturne v2

# ─── パレット（現行を完全継承)──────────────────────────
background = 0A0E1A
foreground = E8E6E3
cursor-color = 00D9FF
cursor-text = 0A0E1A
selection-background = 1F2940
selection-foreground = E8E6E3
palette = 0=#131829
palette = 1=#FB7185
palette = 2=#4ADE80
palette = 3=#FFB454
palette = 4=#00D9FF
palette = 5=#FF6B9D
palette = 6=#67E8F9
palette = 7=#E8E6E3
palette = 8=#4A5575
palette = 9=#FF8FA5
palette = 10=#6EE7B7
palette = 11=#FCD34D
palette = 12=#38BDF8
palette = 13=#F9A8D4
palette = 14=#A5F3FC
palette = 15=#F3F4F6
bold-is-bright = false

# ─── フォント ─────────────────────────────────────────
# Geist Mono (Vercel製・Nerd Font パッチ版)。ファミリー名は
# `ghostty +list-fonts` で確認した実名を使うこと（"Nerd Font" ではなく
# "Nerd Font Mono" で登録される）。
# 未指定・欠落時は Ghostty 内蔵 JetBrains Mono + 内蔵 Nerd Font
# シンボルへ自動フォールバックするため、壊れることはない。
font-family = "GeistMono Nerd Font Mono"
font-size = 14
font-feature = +liga
font-feature = +calt
font-feature = +ss01
adjust-cell-height = 15%
# font-thicken = true              # Retina で線が細く見える場合に有効化（macOS 定番)

# ─── 背景（軽量化: blur を段階的に削減)─────────────────
# v1: opacity 0.92 / blur 30 → v2: opacity 0.97 / blur 12
# blur は常時 GPU コスト。半減以下でも雰囲気は残る。
# 完全軽量化するなら opacity = 1 で blur 自体を無効化（最速)
background-opacity = 0.97
background-blur-radius = 12
window-padding-x = 14
window-padding-y = 12
window-padding-balance = true
window-padding-color = background

# ─── カーソル・分割線（現行継承)────────────────────────
cursor-style = bar
cursor-style-blink = true
cursor-opacity = 0.85
unfocused-split-opacity = 0.45
unfocused-split-fill = 000000
split-divider-color = 00D9FF
```

---

## 5. Herdr 導入・運用設計

### 5.1 Herdr とは / 採用理由

[Herdr](https://herdr.dev) は **AI コーディングエージェント専用に設計されたターミナルマルチプレクサ**（Rust 製・単一バイナリ約10MB）。tmux 相当のセッション永続化に加え、ペイン内のエージェント（Claude Code / Codex / Copilot CLI 等 15種以上）をプロセス名と出力パターンで自動検出し、**working / blocked / done / idle の4状態をサイドバーに常時表示**する。

| 要求 | Herdr の解 |
|---|---|
| 複数エージェントの状態を見失わない | サイドバーの状態表示。「どのエージェントが入力待ち(blocked)か」が全ワークスペース横断で一覧できる |
| ウィンドウを閉じてもエージェント継続 | サーバー/クライアント分離。デタッチしてもセッションはバックグラウンドで生存 |
| 軽量 | 単一 Rust バイナリ、ローカル完結（クラウド送信なし)、セッションはローカル JSON |
| エージェント自身によるオーケストレーション | CLI / ローカルソケット API。Claude Code が自分でワークスペースを作りペインを張れる |
| 学習コスト | マウスファースト設計（クリック・ドラッグ・右クリックメニュー)。プレフィックスは tmux 互換の `ctrl+b` |

### 5.2 インストール（重要: ネイティブ arm64 で入れる)

本環境の Homebrew は Intel 版（/usr/local）のため、`brew install herdr` では **x86_64 バイナリが Rosetta 経由で動く**恐れがある。公式インストーラで arm64 ネイティブを導入する。

```bash
curl -fsSL https://herdr.dev/install.sh | sh
```

導入後の確認:

```bash
herdr --version
file $(command -v herdr)   # → "arm64" を含むこと
```

更新は `herdr update`（stable チャンネル既定)。

### 5.3 基本操作（最初に覚える 8 個だけ)

| 操作 | キー / コマンド |
|---|---|
| 起動・アタッチ | プロジェクトディレクトリで `herdr` |
| ペイン分割 右 / 下 | `ctrl+b v` / `ctrl+b -` |
| 新規タブ | `ctrl+b c` |
| ワークスペース切替 | `ctrl+b w` |
| 新規ワークスペース | `ctrl+b shift+n` |
| デタッチ（エージェントは生存) | `ctrl+b q`（またはウィンドウを閉じるだけ) |
| キーバインド一覧 | `ctrl+b ?` |
| セッション完全停止 | `herdr server stop` |

※ ペイン移動・リサイズはマウス（クリック / 境界ドラッグ）で可。ショートカット暗記は後回しでよい。

### 5.4 運用ルール

1. **1 プロジェクト = 1 Herdr ワークスペース = 1 Ghostty タブ**。ワークスペース名はリポジトリ名と一致させる
2. エージェントペインでは素直に `claude` を起動するだけ（Herdr が自動検出)
3. **blocked（入力待ち）はサイドバーで拾う**。エージェントの完了待ちで画面に張り付かない
4. 離席・アプリ切替時はデタッチで放置。帰ってきたら `herdr` で再アタッチ
5. 並列エージェントは **git worktree で作業ツリーを分離**してからペインを分ける（→ 8.2)

---

## 6. シェル環境設計（zsh 高速化と配線完成)

方針: **prezto + starship + KG-Nocturne は維持**（0.30s は既に十分速く、資産を壊す理由がない)。重複排除と未配線ツールの配線のみ行う。目標起動時間 **0.20s 以下**。

### 6.1 修正項目

**(1) nodenv 二重 init の解消** — `.zshrc` の `eval "$(nodenv init -)"` を削除（`.zprofile` 側を正とする)。

**(2) fzf キーバインドの配線** — インストール済みなのに未配線。`.zshrc` に追加:

```zsh
# fzf: Ctrl+R 履歴検索 / Ctrl+T ファイル選択 / Alt+C ディレクトリ移動
source <(fzf --zsh)
# fd をファイル探索エンジンに（.gitignore 尊重で高速)
export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
```

※ `fzf --zsh` は fzf 0.48 以降。古い場合は `brew upgrade fzf`。

**(3) モダンコマンドの既定化** — エイリアスで置換:

```zsh
alias ls='eza --icons --group-directories-first'
alias ll='eza -la --icons --git --group-directories-first'
alias la='eza -a --icons --group-directories-first'
alias lt='eza --tree --level=2 --icons --git-ignore'
alias cat='bat --paging=never'   # 素の cat は \cat
alias lg='lazygit'
```

> **⚠️ `alias grep='rg'` は採用しない（初版の記載を撤回)**
> rg は既定で `.gitignore` を無視し隠しファイルも探さない。`-r` / `-E` などのフラグ体系も grep と異なるため、alias にすると「grep のつもりで打ったコマンドが黙って別の結果を返す」事故になる。**rg は rg として使う。**

**(4) 補完パスは `compinit` より前に**（実装時に判明）— herdr 等の補完を `fpath` に追加する行は、**prezto の読み込み（= `compinit` 実行）より前**に置く必要がある。後ろに置くと無言で無効になる。また既存の `zcompdump` キャッシュが残っていると新規補完が登録されないため、**追加時はキャッシュ削除が必要**:

```bash
rm -f ~/.cache/prezto/zcompdump ~/.cache/prezto/zcompdump.zwc
```

**(5) rbenv の遅延化（任意)** — conda と同じパターンで `rbenv()` 関数化。Ruby を使う頻度が低いなら効果あり。なお **nodenv は削除ではなくガードで対応**した（`NODENV_SHELL` が未設定のときだけ init する）。単純削除だと `.zprofile` が走らないサブシェルで `nodenv shell` が使えなくなるため。

### 6.1.1 ファイル配置（実装結果)

Ghostty と同じく責務を分離した。撤去は tools.zsh 削除＋ source 行1行の削除で完了する。

```
~/.zshrc                                  # fpath 追加 / nodenv ガード / source 行
~/.config/kg-nocturne/
├── kg-nocturne.zsh                       # 既存: スプラッシュ・kgp 等（無変更）
├── tools.zsh                             # 新規: fzf / eza / bat / lazygit の配線
└── completions/_herdr                    # 新規: herdr 補完のキャッシュ
```

### 6.2 触らないもの

- prezto のモジュール構成（syntax-highlighting / autosuggestions / completion は既に最適)。
  ※ [zsh プラグインマネージャのベンチマーク](https://github.com/rossmacarthur/zsh-plugin-manager-benchmark)では antidote / zinit (turbo mode) 等がより速いが、現状 0.30s → 目標 0.20s は重複排除だけで到達見込みのため、マネージャ移行はコストに見合わない
- KG-Nocturne スプラッシュと ccusage キャッシュ（既に非ブロッキング設計で高速)
- zoxide（配線済み。`z <キーワード>` で頻出ディレクトリへジャンプ)
- starship 設定（Claude インジケータ含め完成度が高い)

---

## 7. CLI ツールスタック

### 7.1 全体マップ

| 役割 | ツール | 状態 | 備考 |
|---|---|---|---|
| プロンプト | starship | ✅ 導入済 | KG-Nocturne カスタム維持 |
| ディレクトリ移動 | zoxide | ✅ 導入済 | 配線済み |
| あいまい選択 | fzf | ✅ 導入済 | **キーバインド配線を追加**（6.1) |
| 一覧 | eza | ✅ 導入済 | alias 既定化（6.1) |
| ファイル閲覧 | bat | ✅ 導入済 | alias 既定化（6.1) |
| 検索 | ripgrep / fd | ✅ 導入済 | fzf のエンジンにも接続 |
| ファイラ | yazi | ✅ 導入済 | — |
| GitHub | gh | ✅ 導入済 | — |
| **エージェント多重化** | **herdr** | ✅ **導入済 v0.8.2 (arm64)** | 本設計の中核 |
| Git TUI | lazygit | ✅ 導入済 0.64.1 | `lg` で起動。エージェントの差分レビューが速い |
| diff 表示 | delta | ✅ 導入済 0.19.2 | git pager に設定済み |
| 履歴DB | atuin | ⬜ 任意（Phase 3) | fzf Ctrl+R で足りるなら不要 |
| ランタイム統一 | mise | ⬜ 任意（Phase 3) | nodenv+rbenv+conda を一本化できるが移行コスト大 |

### 7.2 lazygit + delta（Phase 2)

エージェントが書いたコードのレビューを高速化する。`git add -p` 相当の部分ステージ、コミット分割、ブランチ操作が全部キーボードで完結。

```bash
brew install lazygit git-delta
```

```gitconfig
# ~/.gitconfig 追記
[core]
    pager = delta
[interactive]
    diffFilter = delta --color-only
[delta]
    navigate = true
    line-numbers = true
    dark = true
```

---

## 8. AI エージェント運用フロー

### 8.1 通知設計 — 「完了・入力待ちに気づく」を三層で

Claude Code 公式ドキュメントいわく、**デスクトップ通知がデフォルトで届くターミナルは Ghostty / Kitty / iTerm2 のみ**。Ghostty は OSC 9/777 を macOS 通知センターへ転送し、OSC 9;4 のプログレスバーもターミナル上部にネイティブ描画される。macOS 側で Ghostty の通知許可（バナー表示）を有効にしておくこと。

| 層 | 仕組み | 設定 |
|---|---|---|
| Herdr サイドバー | blocked / done 状態の常時表示 | 既定で有効 |
| macOS 通知 | Ghostty `desktop-notifications`（既定有効）+ `notify-on-command-finish = unfocused`（4.2） | Claude Code 側は `~/.claude/settings.json` に `"preferredNotifChannel": "terminal_bell"`（音）か、通知プラグイン導入（下記) |
| Quick Terminal | `cmd+`` でどこからでも状態確認 | keybinds.conf（4.3) |

**Claude Code → Ghostty 通知プラグイン（推奨)**: [ishtartec/claude-code-ghostty](https://github.com/ishtartec/claude-code-ghostty) は Notification / PermissionRequest / Stop の3フックを OSC 777 で macOS 通知に変換する。

```
/plugin marketplace add ishtartec/claude-code-ghostty
```

### 8.2 並列エージェント standard operating procedure

同一リポジトリで複数の Claude Code を走らせる場合、作業ツリーの衝突を git worktree で防ぐ。**herdr は worktree 管理を内蔵している**ため、手動の `git worktree add` は不要。

```bash
# 例: F006(構造化処理) と F011(履歴保存) を並列開発
herdr worktree create      # worktree を作り、ワークスペースとして開くまで一括
herdr worktree list        # 一覧
herdr worktree remove      # 後片付け
```

各ワークスペースのペインで `claude` を起動すれば、サイドバーに複数エージェントの状態が並ぶ。

### 8.2.1 エージェントによるエージェント制御（herdr の CLI/API)

`herdr agent` サブコマンドで、Claude Code 自身が他のペインのエージェントを操作できる。オーケストレーション用途で有効。

| コマンド | 用途 |
|---|---|
| `herdr agent list` / `get` | 稼働中エージェントと状態の取得 |
| `herdr agent read` | 対象エージェントの端末出力を読む |
| `herdr agent prompt` | プロンプトを投入 |
| `herdr agent wait` | 指定状態（done 等）になるまで待機 |
| `herdr agent send-keys` / `focus` / `attach` | キー送出・フォーカス・直接接続 |

※ herdr は自身の使い方をエージェントに教えるスキルを同梱している（`herdr --skill`）。Claude Code に herdr を操作させたい場合に読み込ませる。

### 8.3 スクロールバックとレビュー

- `cmd+f` — **スクロールバック全文検索**（Ghostty 1.3 ネイティブ機能）。エージェントログからエラーメッセージや特定ファイル名を直接探す
- `cmd+up` / `cmd+down` — プロンプト間ジャンプ（長出力を一瞬で遡る)
- `cmd+shift+s` — 画面全体をファイルに書き出してエディタでレビュー
- scrollback 100MB 化により、数時間分のエージェントログが遡れる

### 8.4 Claude Code 側の細かい調整

| 症状 | 対処 |
|---|---|
| Shift+Enter で改行できない（`[27;2;13~` が入力される） | 現行の Claude Code + Ghostty はセットアップ不要で動作するのが公式見解。古い CC で発生した場合のみ `keybind = shift+enter=text:\n` を keybinds.conf に追加 |
| 画面のチラつき | Claude Code 内で `/tui fullscreen`、または環境変数 `CLAUDE_CODE_NO_FLICKER=1` |
| Alt 系ショートカット（Option+Enter 等）が効かない | `macos-option-as-alt = left` が入っているか確認（4.2） |

---

## 9. 導入計画

### Phase 1 — Ghostty config v2（即日 / 30分 / リスク小)✅ **実施済み 2026-08-28**

```bash
# 1. バックアップ
cp ~/.config/ghostty/config ~/.config/ghostty/config.v1.backup

# 2. 4章の config / theme.conf / keybinds.conf を配置

# 3. Geist Mono Nerd Font を導入
brew install --cask font-geist-mono-nerd-font
ghostty +list-fonts | grep -i geist   # 実際のファミリー名を確認

# 4. 設定検証 → リロード (cmd+shift+,)
ghostty +validate-config
```

**実施結果**

| 項目 | 結果 |
|---|---|
| バックアップ | `~/.config/ghostty/config.v1.backup`（7.2KB) |
| 配置 | `config` / `theme.conf` / `keybinds.conf` の3点 |
| フォント | Geist Mono Nerd Font 導入完了 → `GeistMono Nerd Font Mono` で適用 |
| 検証 | `ghostty +validate-config` → **exit 0**（行末コメント4件を修正後) |
| 実効値 | scrollback 100MB / option-as-alt=left / notify=unfocused,no-bell,notify / keybind 100件 |

**残タスク**: 起動中の Ghostty は設定を自動再読込しないため、**`cmd+shift+,` でリロード（または再起動）が必要**。リロード後に 10 章の検証を実施する。

### Phase 2 — Herdr + zsh 配線 + Git 道具（当週 / 1時間)✅ **実施済み 2026-08-28**

```bash
# インストーラは中身を確認してから実行する（curl | sh を直接パイプしない）
curl -fsSL https://herdr.dev/install.sh -o /tmp/herdr-install.sh
less /tmp/herdr-install.sh          # 内容を確認
sh /tmp/herdr-install.sh
brew install lazygit git-delta
```

**実施結果**

| 項目 | 結果 |
|---|---|
| herdr | **v0.8.2 / Mach-O arm64 ネイティブ** — `~/.local/bin/herdr`。インストーラは146行・難読化なし・sudo 不要・**SHA-256 検証あり**を確認した上で実行 |
| lazygit / delta | 0.64.1（amd64・Intel brew 由来）/ 0.19.2。delta を git pager に設定（`navigate` `line-numbers` `syntax-theme=Nord`）、`merge.conflictstyle=zdiff3` も併せて設定 |
| zsh 配線 | `tools.zsh` 新規作成（fzf / eza / bat / lazygit）＋ `.zshrc` に fpath・nodenv ガード・source 行 |
| fzf | `^R` 履歴 / `^T` ファイル / `^[c` (Alt+C) ディレクトリ移動 のバインドを確認。エンジンは fd、配色は KG-Nocturne パレット |
| herdr 補完 | `completions/_herdr` を生成し `_comps[herdr]` に登録済み（zcompdump キャッシュ削除が必要だった） |
| **起動時間** | **0.30s → 0.22s（約27%短縮）** |
| 回帰確認 | 実 TTY での起動エラーなし / node v22.6.0 がログインシェル・サブシェル双方で動作 |

**バックアップ**: `~/.zshrc.kg-backup-20260828`

**残タスク**: 1 プロジェクトで herdr 運用を試し、5.4 のルールを確立。デタッチ→Ghostty 完全終了→再起動→再アタッチでエージェント生存を確認する。

### Phase 3 — 任意の最適化（余裕のあるとき)

| 項目 | 効果 | コスト |
|---|---|---|
| ARM Homebrew (/opt/homebrew) へ移行 | 全 CLI がネイティブ化 | 高（全ツール再インストール） |
| mise へランタイム統一 | zsh 起動短縮・ツール一元化 | 中 |
| atuin 導入 | 履歴の永続DB・マシン間同期 | 低 |
| `background-opacity = 1` | 描画コスト最小化 | 好みとのトレード |

### ロールバック手順

```bash
# Ghostty (Phase 1)
cp ~/.config/ghostty/config.v1.backup ~/.config/ghostty/config
rm ~/.config/ghostty/theme.conf ~/.config/ghostty/keybinds.conf
# Ghostty で cmd+shift+, （設定リロード)

# zsh (Phase 2)
cp ~/.zshrc.kg-backup-20260828 ~/.zshrc
rm ~/.config/kg-nocturne/tools.zsh

# herdr (Phase 2)
herdr server stop && rm ~/.local/bin/herdr

# delta (Phase 2)
git config --global --unset core.pager
git config --global --unset interactive.diffFilter
```

---

## 10. 検証・計測

| 項目 | 方法 | 合格基準 |
|---|---|---|
| config 妥当性 | `ghostty +validate-config` | エラー 0 |
| zsh 起動時間 | `for i in 1 2 3; do /usr/bin/time zsh -i -c exit; done` | 平均 0.20s 以下（現状 0.30s) |
| キー返却 | シェルで ctrl+d / ctrl+w / ctrl+l が本来の動作をする | すべて readline 動作 |
| scrollback | `yes \| head -100000` 後に先頭まで遡れる | 遡れる |
| Herdr 永続化 | claude 起動→デタッチ→Ghostty 終了→再起動→アタッチ | セッション生存 |
| エージェント検出 | ペインで `claude` 起動 | サイドバーに working 表示 |
| プロンプトジャンプ | cmd+up | 直前のプロンプトへ移動 |
| スクロールバック検索 | cmd+f で過去ログ内のキーワード検索 | ヒットして移動できる |
| 通知 | 非フォーカスで `sleep 6` 実行 / CC プラグインの Stop フック | macOS 通知が届く |

---

## 11. リスクと対応

| リスク | 影響 | 対応 |
|---|---|---|
| Herdr が新しいツール（2026年登場）で成熟途上 | 不具合・仕様変更の可能性 | stable チャンネル固定。Ghostty ネイティブ分割 (cmd+d) を補助線として維持し、Herdr 障害時も作業継続可能な設計 (D1) |
| ccmux 風キーの筋肉記憶 | 数日間の操作ミス | 4.3 の移行対応表を手元に。旧設定は backup から即復元可 |
| `fzf --zsh` が古い fzf で失敗 | 起動時エラー | `brew upgrade fzf`、または `command -v fzf >/dev/null && source <(fzf --zsh)` でガード |
| Quick Terminal のグローバルキーが他アプリと衝突 | cmd+` が奪われる | Ghostty 側キーは変更可能。衝突時は `global:cmd+shift+grave_accent` 等へ |

---

## 12. 参考資料

**公式**
- Ghostty 設定リファレンス: https://ghostty.org/docs/config/reference
- Ghostty リリースノート 1.2.0 / 1.3.0: https://ghostty.org/docs/install/release-notes
- Claude Code ターミナル設定ガイド: https://code.claude.com/docs/en/terminal-config
- Herdr ドキュメント: https://herdr.dev/docs/ （インストール: /docs/install/ ・クイックスタート: /docs/quick-start/）

**実例・エンジニアの構成**
- Mitchell Hashimoto（Ghostty 作者）の config: https://github.com/mitchellh/nixos-config/blob/main/users/mitchellh/ghostty.linux
- 同・Claude Code 起因メモリリーク修正解説: https://mitchellh.com/writing/ghostty-memory-leak-fix
- walterra "Ghostty macOS config": https://walterra.dev/blog/2025-09-22-ghostty-macos-config
- Fredrik Averpil "Ghostty on macOS": https://fredrikaverpil.github.io/blog/2024/12/04/ghostty-on-macos/
- Daniel Miessler "Claude Code + Neovim + Ghostty": https://danielmiessler.com/blog/claude-code-neovim-ghostty-integration
- Claude Code → Ghostty 通知プラグイン: https://github.com/ishtartec/claude-code-ghostty

**その他**
- zsh プラグインマネージャベンチマーク: https://github.com/rossmacarthur/zsh-plugin-manager-benchmark
- 本設計の実機検証: `ghostty +show-config --default --docs` / `+list-actions` / `+list-fonts`（Ghostty 1.3.1 stable, 2026-08-28 実施)
