# ═══════════════════════════════════════════════════════════════
#   KG-Terminal v2  ─  モダン CLI ツールの配線
#   $HOME/.config/kg-nocturne/tools.zsh
#
#   設計書: dev/ghostty/ghostty-custom-design.md §6.1 / §7
#   撤去したい場合: このファイルを削除し、.zshrc の source 行を消すだけ。
# ═══════════════════════════════════════════════════════════════

# ─── fzf: あいまい検索 ─────────────────────────────────────────
#   ctrl+r  履歴をあいまい検索
#   ctrl+t  カレント以下のファイルを選んでコマンドラインに挿入
#   alt+c   ディレクトリを選んで cd
#           (Ghostty の macos-option-as-alt = left により左 Option で入力)
if command -v fzf &>/dev/null; then
  source <(fzf --zsh)

  # 探索エンジンを fd に。.gitignore を尊重するので巨大リポジトリでも速い
  export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
  export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
  export FZF_ALT_C_COMMAND='fd --type d --hidden --follow --exclude .git'

  # KG-Nocturne パレットに合わせた配色
  export FZF_DEFAULT_OPTS="
    --height=40% --layout=reverse --border=rounded --info=inline
    --color=bg+:#131829,fg+:#E8E6E3,hl:#00D9FF,hl+:#00D9FF
    --color=info:#A78BFA,prompt:#FF6B9D,pointer:#FFB454
    --color=marker:#4ADE80,spinner:#67E8F9,header:#4A5575,border:#1F2940"
fi

# ─── eza: ls の置き換え ────────────────────────────────────────
if command -v eza &>/dev/null; then
  alias ls='eza --icons --group-directories-first'
  alias ll='eza -la --icons --git --group-directories-first'
  alias la='eza -a --icons --group-directories-first'
  alias lt='eza --tree --level=2 --icons --git-ignore'
fi

# ─── bat: cat の置き換え ───────────────────────────────────────
# bat は出力がパイプ/リダイレクトのとき自動で素の cat 相当に切り替わる。
# 素の cat を明示的に使いたいときは \cat とバックスラッシュを付ける。
command -v bat &>/dev/null && alias cat='bat --paging=never'

# ─── lazygit ───────────────────────────────────────────────────
command -v lazygit &>/dev/null && alias lg='lazygit'

# 注: herdr の補完は compinit より前に fpath へ追加する必要があるため、
#     .zshrc の先頭（prezto 読み込み前）で設定している。

# ─── 意図的にやらないこと ──────────────────────────────────────
# grep は rg に alias しない:
#   rg は既定で .gitignore を無視し隠しファイルも探さない。-r/-E などの
#   フラグ体系も grep と異なるため、alias にすると「grep のつもりで打った
#   コマンドが黙って別の結果を返す」事故になる。rg は rg として使う。

# ─── fzf ナビゲーション（cdi / ops / kgh など）─────────────────
# 一覧は `kgh`（Alt+H）。中身は同じフォルダの nav.zsh。
[[ -f ${${(%):-%x}:A:h}/nav.zsh ]] && source ${${(%):-%x}:A:h}/nav.zsh
