# ═══════════════════════════════════════════════════════════════
#   KG-Nocturne (simple)  ─  zsh extensions for k-Grid / Keigo Ikeda
#   $HOME/.config/kg-nocturne/kg-nocturne.zsh
# ═══════════════════════════════════════════════════════════════
# 設計方針:
#   - 起動爆速 (ccusage呼び出しはキャッシュ + bg更新)
#   - ロゴはアンバー単色 (アニメ・グラデーションなし)
#   - ロボットアイコンなし
#
# 環境変数:
#   KG_NO_SPLASH=1    起動スプラッシュを抑制
#   KG_NO_TOKENS=1    トークン情報の取得・表示を抑制
# ═══════════════════════════════════════════════════════════════

# ─── カラーコード定数 (truecolor) ──────────────────────────────
__KG_CYAN=$'\033[38;2;0;217;255m'
__KG_MAGENTA=$'\033[38;2;255;107;157m'
__KG_AMBER=$'\033[38;2;255;180;84m'
__KG_PURPLE=$'\033[38;2;167;139;250m'
__KG_GREEN=$'\033[38;2;74;222;128m'
__KG_MUTED=$'\033[38;2;139;146;168m'
__KG_FG=$'\033[38;2;232;230;227m'
__KG_DIM=$'\033[2m'
__KG_BOLD=$'\033[1m'
__KG_RESET=$'\033[0m'

# ─── キャッシュファイル ────────────────────────────────────────
__KG_CACHE_DIR="$HOME/.config/kg-nocturne/.cache"
__KG_TOKEN_CACHE="$__KG_CACHE_DIR/today-tokens.txt"
__KG_VERSION_CACHE="$__KG_CACHE_DIR/versions.txt"
mkdir -p "$__KG_CACHE_DIR" 2>/dev/null

# ═══════════════════════════════════════════════════════════════
#   キャッシュ更新 (バックグラウンド・非ブロッキング)
# ═══════════════════════════════════════════════════════════════
__kg_update_caches_bg() {
  (
    # バージョン情報
    {
      printf "node=%s\n"   "$(node --version 2>/dev/null || echo n/a)"
      printf "claude=%s\n" "$(claude --version 2>/dev/null | head -n1 | awk '{print $1}' || echo n/a)"
    } >! "$__KG_VERSION_CACHE.tmp" 2>/dev/null && \
      mv "$__KG_VERSION_CACHE.tmp" "$__KG_VERSION_CACHE" 2>/dev/null

    # トークン情報 (ccusage)
    if [[ -z "$KG_NO_TOKENS" ]] && command -v bunx &>/dev/null; then
      local result
      result=$(bunx --quiet ccusage daily --json 2>/dev/null | \
        node -e "
          let data='';process.stdin.on('data',c=>data+=c).on('end',()=>{
            try{
              const j=JSON.parse(data);
              const today=new Date().toISOString().slice(0,10);
              const d=(j.daily||[]).find(x=>x.date===today);
              if(d){
                const t=(d.totalTokens||0).toLocaleString();
                const c=(d.totalCost||0).toFixed(2);
                process.stdout.write(\`\${t} tokens · \\\$\${c}\`);
              }
            }catch(e){}
          });
        " 2>/dev/null)
      [[ -n "$result" ]] && echo "$result" >! "$__KG_TOKEN_CACHE.tmp" && \
        mv "$__KG_TOKEN_CACHE.tmp" "$__KG_TOKEN_CACHE" 2>/dev/null
    fi
  ) &!
}

# ═══════════════════════════════════════════════════════════════
#   起動スプラッシュ (爆速版・シンプル表示)
# ═══════════════════════════════════════════════════════════════
kg_splash() {
  local hour=$(date +%H)
  local greeting

  if   (( hour >= 5  && hour < 11 )); then greeting="Good morning, Keigo."
  elif (( hour >= 11 && hour < 17 )); then greeting="Good afternoon, Keigo."
  elif (( hour >= 17 && hour < 22 )); then greeting="Good evening, Keigo."
  else                                     greeting="Burning the midnight oil, Keigo?"
  fi

  local quotes=(
    "Ship the round. Win the fight."
    "Float like Next.js, sting like TypeScript."
    "Every commit is a jab. Every deploy is a hook."
    "Pixels over excuses."
    "Move fast. Type safely."
    "k-Grid: precision in every column."
    "The best UI is one nobody notices."
    "Refactor like you'd retape your hands."
    "Code with intention."
    "Don't ship features. Ship moments."
  )
  local quote="${quotes[$((RANDOM % ${#quotes[@]} + 1))]}"

  echo
  # ロゴはシンプルにアンバー単色で表示
  if [[ -f "$HOME/.config/kg-nocturne/logo.txt" ]]; then
    printf "${__KG_AMBER}"
    cat "$HOME/.config/kg-nocturne/logo.txt"
    printf "${__KG_RESET}"
  fi
  echo
  printf "  ${__KG_CYAN}${__KG_BOLD}%s${__KG_RESET}\n" "$greeting"
  printf "  ${__KG_MUTED}${__KG_DIM}%s${__KG_RESET}\n" "$quote"
  echo

  # ─── 情報行: キャッシュから即座に読む ──────────────────────────
  local node_v="n/a"
  local claude_v="n/a"
  if [[ -f "$__KG_VERSION_CACHE" ]]; then
    while IFS='=' read -r k v; do
      case "$k" in
        node)   node_v="$v" ;;
        claude) claude_v="$v" ;;
      esac
    done < "$__KG_VERSION_CACHE"
  fi
  printf "  ${__KG_PURPLE}◢${__KG_RESET} ${__KG_DIM}node:${__KG_RESET} %s   " "$node_v"
  printf "${__KG_PURPLE}◢${__KG_RESET} ${__KG_DIM}claude:${__KG_RESET} %s\n" "$claude_v"

  if [[ -z "$KG_NO_TOKENS" ]] && [[ -f "$__KG_TOKEN_CACHE" ]]; then
    local tokens
    tokens=$(< "$__KG_TOKEN_CACHE")
    [[ -n "$tokens" ]] && \
      printf "  ${__KG_PURPLE}◢${__KG_RESET} ${__KG_DIM}today:${__KG_RESET} %s\n" "$tokens"
  fi
  echo

  # キャッシュをバックグラウンドで更新 (次回起動時に新鮮)
  __kg_update_caches_bg
}

if [[ $- == *i* ]] && [[ -z "$KG_NO_SPLASH" ]]; then
  kg_splash
fi

# ═══════════════════════════════════════════════════════════════
#   kg : Claude Code 起動ラッパー
# ═══════════════════════════════════════════════════════════════
kg() {
  local project_name
  if [[ -f "package.json" ]]; then
    project_name=$(node -p "require('./package.json').name" 2>/dev/null || basename "$PWD")
  else
    project_name=$(basename "$PWD")
  fi

  echo
  printf "  ${__KG_AMBER}◢◣${__KG_RESET} ${__KG_BOLD}${__KG_CYAN}ROUND START${__KG_RESET} ${__KG_AMBER}◢◣${__KG_RESET}\n"
  printf "  ${__KG_MUTED}project:${__KG_RESET} ${__KG_FG}%s${__KG_RESET}\n" "$project_name"
  printf "  ${__KG_MUTED}pwd:${__KG_RESET}     ${__KG_DIM}%s${__KG_RESET}\n" "$PWD"
  printf "  ${__KG_MUTED}time:${__KG_RESET}    ${__KG_DIM}%s${__KG_RESET}\n" "$(date '+%Y-%m-%d %H:%M')"
  echo
  printf "  ${__KG_PURPLE}󱙺${__KG_RESET} ${__KG_DIM}launching claude code...${__KG_RESET}\n"
  echo

  [[ "$OSTYPE" == "darwin"* ]] && afplay /System/Library/Sounds/Tink.aiff &>/dev/null &

  command claude "$@"

  echo
  printf "  ${__KG_GREEN}◢◣${__KG_RESET} ${__KG_BOLD}${__KG_GREEN}ROUND END${__KG_RESET} ${__KG_GREEN}◢◣${__KG_RESET}\n"
  printf "  ${__KG_MUTED}finished:${__KG_RESET} ${__KG_DIM}%s${__KG_RESET}\n" "$(date '+%H:%M')"
  echo
}

# ═══════════════════════════════════════════════════════════════
#   kgr : Round-based Claude Code (タイマー付き)
# ═══════════════════════════════════════════════════════════════
kgr() {
  local minutes="${1:-25}"
  echo
  printf "  ${__KG_AMBER}🥊${__KG_RESET} ${__KG_BOLD}${minutes}-MINUTE ROUND${__KG_RESET}\n"
  printf "  ${__KG_MUTED}round ends at:${__KG_RESET} ${__KG_FG}%s${__KG_RESET}\n" \
    "$(date -v +${minutes}M '+%H:%M' 2>/dev/null || date -d "+${minutes} minutes" '+%H:%M')"
  echo

  (
    sleep $((minutes * 60))
    [[ "$OSTYPE" == "darwin"* ]] && {
      osascript -e "display notification \"Round complete. Take a break.\" with title \"KG-Nocturne 🥊\" sound name \"Glass\""
      afplay /System/Library/Sounds/Glass.aiff &>/dev/null
    }
  ) &
  local timer_pid=$!

  kg "$@"

  kill $timer_pid 2>/dev/null
}

# ═══════════════════════════════════════════════════════════════
#   kgp : Project picker
# ═══════════════════════════════════════════════════════════════
kgp() {
  if ! command -v fzf &>/dev/null; then
    echo "${__KG_MAGENTA}fzf not found.${__KG_RESET} Install: brew install fzf"
    return 1
  fi

  local roots=(
    "$HOME/仕事_Work/クライアント/k-Grid"
    "$HOME/仕事_Work/クライアント"
    "$HOME/projects"
  )

  local selected
  selected=$(
    for root in "${roots[@]}"; do
      [[ -d "$root" ]] && find "$root" -mindepth 1 -maxdepth 3 \
        -type d \( -name "node_modules" -o -name ".next" -o -name ".git" \) -prune \
        -o -type d -name "package.json" -prune \
        -o -type f -name "package.json" -print 2>/dev/null \
        | xargs -I {} dirname {}
    done | sort -u | fzf \
      --prompt "  󱙺 select project › " \
      --header "kg-nocturne project picker" \
      --height 50% --reverse --border=rounded \
      --color "fg:#E8E6E3,bg:-1,hl:#00D9FF,fg+:#FF6B9D,bg+:#1C2238,hl+:#A78BFA,info:#FFB454,prompt:#00D9FF,pointer:#FF6B9D,marker:#4ADE80,border:#4A5575,header:#8B92A8"
  )

  [[ -z "$selected" ]] && return
  cd "$selected" || return
  kg
}

# ═══════════════════════════════════════════════════════════════
#   kg-status : 動作中のClaude Codeセッション一覧
# ═══════════════════════════════════════════════════════════════
kg-status() {
  echo
  printf "  ${__KG_PURPLE}󱙺 active claude sessions${__KG_RESET}\n"
  echo
  local found=0
  while IFS= read -r line; do
    found=1
    local pid=$(echo "$line" | awk '{print $2}')
    local started=$(echo "$line" | awk '{print $9}')
    local cwd=$(lsof -p "$pid" 2>/dev/null | awk '$4=="cwd" {print $9; exit}')
    printf "  ${__KG_CYAN}▸${__KG_RESET} pid=${__KG_AMBER}%s${__KG_RESET} since=${__KG_GREEN}%s${__KG_RESET}\n" "$pid" "$started"
    printf "    ${__KG_DIM}%s${__KG_RESET}\n" "${cwd:-unknown}"
  done < <(ps -axo user,pid,stat,etime,time,command,lstart 2>/dev/null | grep -E "claude(\s|$)" | grep -v grep)

  (( found == 0 )) && printf "  ${__KG_DIM}no active sessions.${__KG_RESET}\n"
  echo
}

# ═══════════════════════════════════════════════════════════════
#   kg-help : コマンド一覧
# ═══════════════════════════════════════════════════════════════
kg-help() {
  cat <<EOF

  ${__KG_AMBER}◢◣${__KG_RESET} ${__KG_BOLD}KG-Nocturne commands${__KG_RESET}

  ${__KG_CYAN}kg${__KG_RESET}             Claude Code起動 (ラウンド演出付き)
  ${__KG_CYAN}kgr [分]${__KG_RESET}       1ラウンド (デフォルト25分) のタイマー付き起動
  ${__KG_CYAN}kgp${__KG_RESET}            fzfでプロジェクト選択→起動
  ${__KG_CYAN}kg-status${__KG_RESET}      動作中のClaude Codeセッション一覧
  ${__KG_CYAN}kg-quad${__KG_RESET}        4分割レイアウト (左上/右上/左下/右下)
  ${__KG_CYAN}kg-tokens${__KG_RESET}      Claude Codeトークン使用状況 (--live で常駐)
  ${__KG_CYAN}kg-help${__KG_RESET}        このヘルプ

  ${__KG_MUTED}env:${__KG_RESET}
    ${__KG_DIM}KG_NO_SPLASH=1${__KG_RESET}    起動スプラッシュを抑制
    ${__KG_DIM}KG_NO_TOKENS=1${__KG_RESET}    トークン情報取得を抑制

  ${__KG_CYAN}kgf${__KG_RESET}            ファイルツリーをトグル表示 (Yazi)
  ${__KG_CYAN}kgf-reset${__KG_RESET}      kgf の状態をリセット

EOF
}

# ═══════════════════════════════════════════════════════════════
#   Aliases  ─  Modern CLI replacements
# ═══════════════════════════════════════════════════════════════
if command -v eza &>/dev/null; then
  alias ls='eza --icons --group-directories-first'
  alias ll='eza -lh --icons --group-directories-first --git'
  alias la='eza -lah --icons --group-directories-first --git'
  alias lt='eza --tree --level=2 --icons --group-directories-first'
fi

command -v bat &>/dev/null && alias cat='bat --style=plain --paging=never'
command -v fd &>/dev/null && alias find='fd'
command -v zoxide &>/dev/null && eval "$(zoxide init zsh)"

# Git
alias gs='git status -sb'
alias gd='git diff'
alias gc='git commit'
alias gp='git push'
alias gl='git log --oneline --graph --decorate -20'

# Next.js / npm
alias dev='npm run dev'
alias build='npm run build'
alias lint='npm run lint'

# Claude
alias cc='claude'

# ═══════════════════════════════════════════════════════════════
#   kg-quad : 4分割レイアウト
# ═══════════════════════════════════════════════════════════════
kg-quad() {
  if [[ "$OSTYPE" != "darwin"* ]]; then
    echo "kg-quad: macOS only" >&2
    return 1
  fi

  echo
  printf "  ${__KG_AMBER}◢◣${__KG_RESET} ${__KG_BOLD}QUAD LAYOUT${__KG_RESET}"
  printf "  ${__KG_DIM}(L-up / R-up / L-down / R-down)${__KG_RESET}\n"
  echo

  osascript <<'APPLESCRIPT'
    tell application "Ghostty" to activate
    delay 0.2
    tell application "System Events"
      tell process "ghostty"
        key code 2 using {control down}
        delay 0.15
        key code 4 using {control down}
        delay 0.1
        key code 14 using {control down}
        delay 0.15
        key code 37 using {control down}
        delay 0.1
        key code 37 using {control down}
        delay 0.1
        key code 14 using {control down}
        delay 0.15
        key code 40 using {control down}
        delay 0.1
        key code 4 using {control down}
      end tell
    end tell
APPLESCRIPT

  echo
  printf "  ${__KG_GREEN}◢◣ ready.${__KG_RESET} ${__KG_DIM}use Ctrl+H/J/K/L to navigate.${__KG_RESET}\n"
  echo
}

# ═══════════════════════════════════════════════════════════════
#   kg-tokens : Claude Code トークン使用状況
# ═══════════════════════════════════════════════════════════════
kg-tokens() {
  if ! command -v bunx &>/dev/null && ! command -v npx &>/dev/null; then
    echo "kg-tokens: bunx or npx required (npm install -g bun)"
    return 1
  fi

  local runner
  if command -v bunx &>/dev/null; then runner=bunx; else runner=npx; fi

  case "${1:-}" in
    --live)    $runner ccusage blocks --live ;;
    --daily)   $runner ccusage daily ;;
    --session) $runner ccusage session ;;
    *)         $runner ccusage blocks ;;
  esac
}

# ═══════════════════════════════════════════════════════════════
#   kgf : Yazi ファイルツリーをトグル表示 (IDE風サイドバー)
# ═══════════════════════════════════════════════════════════════
# 1回目の実行: 左にYaziペインを開く
# 2回目の実行: Yaziペインを閉じる
#
# 状態は ~/.config/kg-nocturne/.cache/kgf-state で管理
# ═══════════════════════════════════════════════════════════════

__KG_KGF_STATE="$__KG_CACHE_DIR/kgf-state"

kgf() {
  if [[ "$OSTYPE" != "darwin"* ]]; then
    echo "kgf: macOS only" >&2
    return 1
  fi

  if ! command -v yazi &>/dev/null; then
    echo "${__KG_MAGENTA}yazi not found.${__KG_RESET} Install: brew install yazi"
    return 1
  fi

  # ─── トグル判定 ─────────────────────────────────────────────
  if [[ -f "$__KG_KGF_STATE" ]]; then
    # すでに開いてる → 閉じる
    __kgf_close
  else
    # 開いてない → 開く
    __kgf_open
  fi
}

# ─── Yaziペインを開く ────────────────────────────────────────
__kgf_open() {
  echo
  printf "  ${__KG_AMBER}◢◣${__KG_RESET} ${__KG_BOLD}OPENING FILE TREE${__KG_RESET}\n"
  echo

  # 状態を先に書く (AppleScript失敗してもクリーンアップできる)
  touch "$__KG_KGF_STATE"

  # AppleScript:
  # 1. Ctrl+D で右に分割 → 新ペインができて、フォーカスはそこ
  # 2. Ctrl+H で左へ → でも元のペインに戻ってしまうので、
  #    代わりに新ペインで直接 yazi を起動する流れにする
  #
  # 実は kg-quad と同じく、AppleScriptで「キーを送る」だけなので
  # 「新ペインで yazi 実行」させるには:
  # - 分割直後の新ペインにテキスト入力 ("yazi\n") を送る
  osascript <<'APPLESCRIPT'
    tell application "Ghostty" to activate
    delay 0.2
    tell application "System Events"
      tell process "ghostty"
        -- 右に分割 (Ctrl+D)
        key code 2 using {control down}
        delay 0.3
        -- 新ペイン (右側) で yazi を入力して Enter
        keystroke "yazi"
        delay 0.1
        key code 36  -- Enter
        delay 0.3
        -- 元のペイン (左側) にフォーカスを戻す
        key code 4 using {control down}  -- Ctrl+H
      end tell
    end tell
APPLESCRIPT

  printf "  ${__KG_GREEN}◢◣ file tree opened${__KG_RESET} ${__KG_DIM}(kgf to close)${__KG_RESET}\n"
}

# ─── Yaziペインを閉じる ───────────────────────────────────────
__kgf_close() {
  echo
  printf "  ${__KG_MUTED}◢◣ closing file tree...${__KG_RESET}\n"

  osascript <<'APPLESCRIPT'
    tell application "Ghostty" to activate
    delay 0.2
    tell application "System Events"
      tell process "ghostty"
        -- 右のyaziペインに移動 (Ctrl+L)
        key code 37 using {control down}
        delay 0.2
        -- yaziを終了 (q を送る)
        keystroke "q"
        delay 0.3
        -- 念のためペインも閉じる (Ctrl+W)
        -- yaziが既に終了してたらシェルが残るので閉じる
        key code 13 using {control down}  -- Ctrl+W
      end tell
    end tell
APPLESCRIPT

  rm -f "$__KG_KGF_STATE"

  echo
  printf "  ${__KG_GREEN}◢◣ closed${__KG_RESET}\n"
}

# ─── 強制リセット (状態がズレた時用) ──────────────────────────
kgf-reset() {
  rm -f "$__KG_KGF_STATE"
  printf "  ${__KG_AMBER}◢◣ kgf state reset.${__KG_RESET} ${__KG_DIM}next kgf will open.${__KG_RESET}\n"
}

# ═══════════════════════════════════════════════════════════════
#   kg-open : 現在のディレクトリで新しいGhosttyを起動
# ═══════════════════════════════════════════════════════════════
# 使い方:
#   kg-open       現在のdirで新しいGhostty起動
#   kg-open --kg  起動と同時に kg (Claude Code) も実行
#   kg-open --quad 起動 + 4分割レイアウト
# ═══════════════════════════════════════════════════════════════
kg-open() {
  local mode="${1:-plain}"
  local dir="$PWD"

  case "$mode" in
    --kg)
      open -na Ghostty --args --working-directory="$dir" -e "kg"
      ;;
    --quad)
      open -na Ghostty --args --working-directory="$dir" -e "kg-quad"
      ;;
    *)
      open -na Ghostty --args --working-directory="$dir"
      ;;
  esac

  printf "  ${__KG_GREEN}◢◣ ghostty launched${__KG_RESET} ${__KG_DIM}%s${__KG_RESET}\n" "$dir"
}
