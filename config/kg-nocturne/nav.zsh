# ═══════════════════════════════════════════════════════════════
#   KG-Terminal v2  ─  fzf ナビゲーション（移動 / Orca / 開発）
#   $HOME/.config/kg-nocturne/nav.zsh
#
#   設計書: dev/ghostty/docs/superpowers/specs/2026-12-03-cdi-gco-design.md
#   一覧とキーは `kgh`（または Alt+H）でいつでも確認・実行できる。
#   撤去したい場合: このファイルを削除し、tools.zsh 末尾の source 行を消すだけ。
#
#   このファイルは 2 通りに使われる:
#     1) .zshrc → tools.zsh から source される（対話シェル用の関数・キー）
#     2) fzf の reload / preview から `zsh -f nav.zsh __サブコマンド` で
#        スクリプトとして実行される（fzf からはシェル関数を呼べないため）
# ═══════════════════════════════════════════════════════════════

typeset -g KG_NAV_FILE=${${(%):-%x}:A}
: ${KG_CDI_BOOKMARKS:=$HOME/.config/kg-nocturne/cdi-bookmarks}

# ─── 共通ヘルパー（両モードで使う）─────────────────────────────
_kg_tilde() { print -r -- "${1/#$HOME/~}" }

# 選んだフォルダの中のフォルダ一覧（cdi の Ctrl+O 用）
_kg_cdi_children() {
  local d=${1%/} p
  [[ -d $d ]] || return 0
  print -r -- "📂 $(_kg_tilde $d)  (ここ)"$'\t'"$d"
  [[ $d != / ]] && print -r -- "⬆️  $(_kg_tilde ${d:h})  (親へ)"$'\t'"${d:h}"
  fd --type d --max-depth 1 --hidden --exclude .git --exclude node_modules \
     --absolute-path . "$d" 2>/dev/null | sort | while IFS= read -r p; do
    p=${p%/}
    print -r -- "   $(_kg_tilde $p)"$'\t'"$p"
  done
}

# プレビュー: git の状態 + フォルダの中身
_kg_cdi_preview() {
  local d=$1
  [[ -d $d ]] || return 0
  printf '\e[1;36m%s\e[0m\n' "$(_kg_tilde $d)"
  if git -C "$d" rev-parse --is-inside-work-tree &>/dev/null; then
    git -C "$d" -c color.status=always status -sb 2>/dev/null | head -12
    git -C "$d" log --oneline --color=always -3 2>/dev/null
    print
  fi
  if command -v eza &>/dev/null; then
    eza -1 --icons=always --group-directories-first --color=always "$d" 2>/dev/null | head -60
  else
    ls -1 "$d" | head -60
  fi
}

# プレビュー: Orca ワークスペースの詳細（ops 用）
_kg_ops_preview() {
  local json=$1 id=$2
  jq -r --arg id "$id" '
    .result.worktrees[] | select(.identity.key == $id) |
    "\u001b[1;36m\(.repo)\u001b[0m  \(.displayName)",
    "  \(.path | sub("^" + env.HOME; "~"))",
    "  状態: \(.status) / \(.workspaceStatus // "-")" + (if .unread then "  ✉ 未読あり" else "" end),
    (if .linkedPR then "  PR #\(.linkedPR.number) [\(.linkedPR.state)] \(.linkedPR.title)" else empty end),
    (if (.comment // "") != "" then "  メモ: \(.comment)" else empty end),
    "",
    "\u001b[1;35m── エージェント ──\u001b[0m",
    (if ((.agents // []) | length) == 0 then "  (なし)" else empty end),
    (.agents[]? |
      "  \(.agentType) [\(.state)] \(.conversationName // .taskTitle // .displayName // "")",
      (if .lastAssistantMessage then "    → \(.lastAssistantMessage | tostring | .[0:400])" else empty end)),
    "",
    "\u001b[1;35m── 端末の最新出力 ──\u001b[0m",
    (.preview // "")
  ' "$json" 2>/dev/null
}

# Orca ワークスペースの一覧行（ops 用）。作業中 → 未読 → 最近動いた順
# 行 = 表示 \t identity \t パス \t 種類
_kg_ops_rows() {
  jq -r '
    def pad($n): . + (if ($n - length) > 0 then " " * ($n - length) else "" end);
    [.result.worktrees[] | select(.isArchived | not)]
    | sort_by([(if .status == "working" then 0 elif .unread then 1 else 2 end), -(.lastActivityAt // 0)])
    | .[]
    | (if .status == "working" then "\u001b[32m⚙\u001b[0m"
       elif .status == "active" then "●" else "\u001b[90m○\u001b[0m" end) as $st
    | (if .unread then "\u001b[33m✉\u001b[0m" else " " end) as $u
    | ([.agents[]?.state] | group_by(.) | map("\(.[0])×\(length)") | join(" ")) as $ag
    | (if .linkedPR then "PR#\(.linkedPR.number):\(.linkedPR.state)" else "" end) as $pr
    | "\($st)\($u) \(.repo // "" | pad(16)) \(.displayName // "" | .[0:40] | pad(40)) \u001b[36m\($ag)\u001b[0m \($pr)\t\(.identity.key)\t\(.path)\t\(.workspaceKind)"
  ' "$1" 2>/dev/null
}

# ─── スクリプトとして実行されたとき（fzf から）──────────────────
if [[ $ZSH_EVAL_CONTEXT == toplevel ]]; then
  case $1 in
    __cdi_children) _kg_cdi_children "$2" ;;
    __cdi_preview)  _kg_cdi_preview "$2" ;;
    __ops_preview)  _kg_ops_preview "$2" "$3" ;;
    __ops_rows)     _kg_ops_rows "$2" ;;
    __ops_refresh)  orca worktree ps --json >| "$2" 2>/dev/null; _kg_ops_rows "$2" ;;
  esac
  exit 0
fi

# ═══════════════════════════════════════════════════════════════
#   ここから下は対話シェル用
# ═══════════════════════════════════════════════════════════════

# 自動検出するルート（.zshrc で上書き可: KG_CDI_ROOTS=(~/a ~/b)）
(( ${+KG_CDI_ROOTS} )) || typeset -ga KG_CDI_ROOTS=("$HOME/仕事_Work" "$HOME/dev")

_kg_need() {
  local c
  for c in "$@"; do
    command -v $c &>/dev/null || { print -u2 "⚠ $c が見つかりません（brew install $c）"; return 1 }
  done
}

# ─── cdi: 作業フォルダへ移動 ───────────────────────────────────
# 候補 = ブックマーク(📌) ∪ git リポジトリ自動検出。並びは zoxide の「よく行く順」。
_kg_cdi_list() {
  setopt localoptions extendedglob
  local -A pinned seen
  local -a cands roots
  local line p

  if [[ -r $KG_CDI_BOOKMARKS ]]; then
    while IFS= read -r line; do
      [[ $line == [[:space:]]#(\#*|) ]] && continue
      line=${${line##[[:space:]]#}%%[[:space:]]#}
      p=${${line/#\~/$HOME}%/}
      [[ -d $p ]] || continue
      pinned[$p]=1
      (( ${+seen[$p]} )) || { seen[$p]=1; cands+=$p }
    done < $KG_CDI_BOOKMARKS
  fi

  roots=(${^KG_CDI_ROOTS}(N/))
  if (( $#roots )); then
    fd --type d --hidden --no-ignore --max-depth 6 \
       --exclude node_modules --exclude .claude --exclude vendor --exclude Library \
       '^\.git$' $roots 2>/dev/null | while IFS= read -r line; do
      p=${${line%/}:h}
      (( ${+seen[$p]} )) || { seen[$p]=1; cands+=$p }
    done
  fi

  _kg_cdi_line() {
    local mark='  '
    (( ${+pinned[$1]} )) && mark='📌'
    print -r -- "$mark $(_kg_tilde $1)"$'\t'"$1"
  }

  local -A done_
  if command -v zoxide &>/dev/null; then
    zoxide query --list 2>/dev/null | while IFS= read -r p; do
      (( ${+seen[$p]} && ! ${+done_[$p]} )) || continue
      done_[$p]=1
      _kg_cdi_line $p
    done
  fi
  for p in ${(o)cands}; do
    (( ${+done_[$p]} )) || _kg_cdi_line $p
  done
}

cdi() {
  _kg_need fzf fd || return
  local tmp out key sel dir
  tmp=$(mktemp -t kgcdi) || return
  {
    _kg_cdi_list >| $tmp
    out=$(fzf --delimiter=$'\t' --with-nth=1 --tiebreak=index \
          --height=80% --prompt='作業フォルダ > ' --query="$*" --select-1 --exit-0 \
          --header='Enter:移動  Ctrl+O:中へ  Ctrl+U:一覧に戻る  Alt+O:Orcaで開く' \
          --expect=alt-o \
          --preview="zsh -f ${(qq)KG_NAV_FILE} __cdi_preview {2}" \
          --preview-window='right,50%' \
          --bind="ctrl-o:reload(zsh -f ${(qq)KG_NAV_FILE} __cdi_children {2})+clear-query" \
          --bind="ctrl-u:reload(cat ${(qq)tmp})+clear-query" \
          < $tmp) || return
    key=${out%%$'\n'*}
    sel=${out#*$'\n'}
    dir=${sel##*$'\t'}
    [[ -d $dir ]] || return 1
    if [[ $key == alt-o ]]; then
      oo "$dir"
    else
      cd -- "$dir"
    fi
  } always {
    rm -f -- $tmp
  }
}

# 今いる（指定した）フォルダをブックマークに追加
cdi-add() {
  local p=${${1:-$PWD}:A} t
  t=$(_kg_tilde $p)
  mkdir -p ${KG_CDI_BOOKMARKS:h}
  if [[ -f $KG_CDI_BOOKMARKS ]] && grep -qxF -e "$t" -e "$p" $KG_CDI_BOOKMARKS; then
    print "📌 登録済み: $t"
    return 0
  fi
  print -r -- $t >>| $KG_CDI_BOOKMARKS
  print "📌 追加しました: $t"
}

# ブックマークを選んで削除
cdi-rm() {
  _kg_need fzf || return
  [[ -s $KG_CDI_BOOKMARKS ]] || { print "ブックマークはまだありません（cdi-add で追加）"; return 0 }
  local -a sel
  sel=("${(@f)$(grep -vE '^[[:space:]]*(#|$)' $KG_CDI_BOOKMARKS |
               fzf -m --prompt='削除するブックマーク > ' --header='Tab で複数選択')}")
  [[ -n ${sel[1]} ]] || return 0
  local tmp; tmp=$(mktemp -t kgbm) || return
  grep -vxF -f <(print -rl -- $sel) $KG_CDI_BOOKMARKS >| $tmp
  cat $tmp >| $KG_CDI_BOOKMARKS
  rm -f -- $tmp
  print -l -- "🗑  削除しました:" "  "${^sel}
}

# ─── cdr / up: リポジトリのルート・親フォルダへ ─────────────────
cdr() {
  local r
  r=$(git rev-parse --show-toplevel 2>/dev/null) || { print -u2 "cdr: git リポジトリの中ではありません"; return 1 }
  cd -- "$r"
}

up() {
  if [[ $1 == <-> ]]; then
    local p=; repeat $1 p+=../
    cd -- "$p"
    return
  fi
  _kg_need fzf || return
  local d=${PWD:h} sel
  local -a dirs
  while :; do dirs+=$d; [[ $d == / ]] && break; d=${d:h}; done
  sel=$(for d in $dirs; do print -r -- "$(_kg_tilde $d)"$'\t'"$d"; done |
        fzf --delimiter=$'\t' --with-nth=1 --tiebreak=index --height=60% --prompt='上へ > ' \
            --preview="zsh -f ${(qq)KG_NAV_FILE} __cdi_preview {2}") || return
  cd -- "${sel##*$'\t'}"
}

# ─── gco: ブランチを選んで切り替え ──────────────────────────────
gco() {
  if (( $# )); then git checkout "$@"; return; fi
  _kg_need fzf || return
  git rev-parse --git-dir &>/dev/null || { print -u2 "gco: git リポジトリの中ではありません"; return 1 }
  local sel ref r name
  sel=$(git for-each-ref --sort=-committerdate refs/heads refs/remotes \
          --format=$'%(refname)\t%(HEAD) %(refname:short)\t%(committerdate:relative)\t%(subject)' |
        awk -F'\t' '$1 !~ /\/HEAD$/' |
        fzf --delimiter=$'\t' --with-nth=2,3,4 --tiebreak=index --height=60% \
            --prompt='ブランチ > ' --header='* = 今のブランチ / origin/… はリモート' \
            --preview='git log --oneline --graph --color=always -20 {1}' \
            --preview-window='right,50%') || return
  ref=${sel%%$'\t'*}
  case $ref in
    refs/heads/*)
      git switch "${ref#refs/heads/}" ;;
    refs/remotes/*)
      r=${ref#refs/remotes/}; name=${r#*/}
      if git show-ref --verify --quiet "refs/heads/$name"; then
        git switch "$name"
      else
        git switch --track "$r"
      fi ;;
  esac
}

# ─── npr: package.json の scripts を選んで実行 ──────────────────
npr() {
  _kg_need fzf || return
  local dir=$PWD pm=npm sel s cmd
  while [[ ! -f $dir/package.json && $dir != / ]]; do dir=${dir:h}; done
  [[ -f $dir/package.json ]] || { print -u2 "npr: package.json が見つかりません"; return 1 }
  [[ -f $dir/yarn.lock ]] && pm=yarn
  [[ -f $dir/pnpm-lock.yaml ]] && pm=pnpm
  [[ -f $dir/bun.lockb || -f $dir/bun.lock ]] && pm=bun
  sel=$(
    if command -v jq &>/dev/null; then
      jq -r '.scripts // {} | to_entries[] | "\(.key)\t\(.value)"' $dir/package.json
    else
      node -e 'const s=require(process.argv[1]).scripts||{};for(const k in s)console.log(k+"\t"+s[k])' $dir/package.json
    fi | fzf --delimiter=$'\t' --with-nth=1 --height=50% --prompt="$pm run > " \
             --header="$(_kg_tilde $dir)" --preview='echo {2}' --preview-window='down,3,wrap'
  ) || return
  s=${sel%%$'\t'*}
  cmd="$pm run $s"
  [[ $dir != $PWD ]] && cmd="(cd ${(q)dir} && $cmd)"
  print -s -- "$cmd"
  print -r -- "▶ $cmd"
  eval "$cmd"
}

# ─── fport / fkill: ポートとプロセス ────────────────────────────
fport() {
  _kg_need fzf || return
  local out key sel port pid
  out=$(lsof -nP -iTCP -sTCP:LISTEN 2>/dev/null |
        awk 'NR>1 { n=split($9,a,":"); k=a[n] FS $2; if (!(k in s)) { s[k]=1; printf ":%s\t%s\t%s\n", a[n], $2, $1 } }' |
        sort -t: -k2,2n |
        fzf --delimiter=$'\t' --height=50% --prompt='ポート > ' \
            --header='Enter:ブラウザで開く  Ctrl+X:プロセスを止める' --expect=ctrl-x \
            --preview='ps -o pid=,etime=,command= -p {2}' --preview-window='down,4,wrap') || return
  key=${out%%$'\n'*}
  sel=${out#*$'\n'}
  port=${${sel%%$'\t'*}#:}
  pid=${${sel#*$'\t'}%%$'\t'*}
  if [[ $key == ctrl-x ]]; then
    kill $pid && print "🛑 停止しました: :$port (pid $pid)"
  else
    open "http://localhost:$port"
  fi
}

fkill() {
  _kg_need fzf || return
  local -a pids
  pids=(${(f)"$(ps -u $UID -o pid=,etime=,command= |
               fzf -m --height=60% --prompt='止めるプロセス > ' --header='Tab で複数選択' |
               awk '{print $1}')"})
  (( $#pids )) || return 0
  kill $pids && print "🛑 停止しました: $pids"
}

# ─── Orca 連携 ─────────────────────────────────────────────────
_kg_orca_front() { open -a Orca 2>/dev/null }

# oo [パス]: プロジェクトを Orca で開いて前面に出す（未登録なら登録する）
oo() {
  _kg_need orca || return
  local p=${${1:-$PWD}:A} root main
  [[ -d $p ]] || { print -u2 "oo: フォルダがありません: $p"; return 1 }
  root=$(git -C "$p" rev-parse --show-toplevel 2>/dev/null)

  if [[ -n $root ]]; then
    if ! orca worktree activate --worktree "path:$root" --json &>/dev/null; then
      main=$(git -C "$root" worktree list --porcelain 2>/dev/null | awk 'NR==1 { sub(/^worktree /, ""); print }')
      main=${main:-$root}
      print "🐋 Orca に登録します: $(_kg_tilde $main)"
      orca repo add --path "$main" --json &>/dev/null
      if ! orca worktree activate --worktree "path:$root" --json &>/dev/null; then
        _kg_orca_front
        print -u2 "⚠ Orca で直接開けませんでした。Orca のサイドバーから選んでください: $(_kg_tilde $root)"
        return 1
      fi
    fi
    _kg_orca_front
    print "🐋 Orca で開きました: $(_kg_tilde $root)"
  else
    # git ではないフォルダ: Orca の仕様で CLI から直接は開けない → 登録して前面に出す
    if ! orca repo list --json 2>/dev/null | jq -e --arg p "$p" '.result.repos[] | select(.path == $p)' &>/dev/null; then
      orca repo add --path "$p" --kind folder --json &>/dev/null &&
        print "🐋 Orca にフォルダとして登録しました: $(_kg_tilde $p)"
    fi
    _kg_orca_front
    print "🐋 フォルダは Orca のサイドバーから選んでください: $(_kg_tilde $p)"
  fi
}

# ops: Orca の全ワークスペースの進行状況を一覧 → Orca へジャンプ / cd
ops() {
  _kg_need orca jq fzf || return
  local tmp out key sel id wpath kind
  tmp=$(mktemp -t kgops) || return
  {
    if ! orca worktree ps --json >| $tmp 2>/dev/null; then
      print -u2 "⚠ Orca に接続できません。Orca が起動しているか確認してください（起動: orca open）"
      return 1
    fi
    out=$(_kg_ops_rows $tmp | fzf --ansi --delimiter=$'\t' --with-nth=1 --tiebreak=index --height=80% \
               --prompt='Orca > ' \
               --header=$'Enter:Orcaで開く  Alt+C:ターミナルでそこへcd  Ctrl+R:更新\n⚙ 作業中  ● 開いている  ○ 休止  ✉ 未読' \
               --bind="ctrl-r:reload(zsh -f ${(qq)KG_NAV_FILE} __ops_refresh ${(qq)tmp})" \
               --expect=alt-c \
               --preview="zsh -f ${(qq)KG_NAV_FILE} __ops_preview ${(qq)tmp} {2}" \
               --preview-window='right,50%,wrap') || return
    key=${out%%$'\n'*}
    sel=${out#*$'\n'}
    local -a f; f=("${(@ps:\t:)sel}")
    id=$f[2] wpath=$f[3] kind=$f[4]
    if [[ $key == alt-c ]]; then
      cd -- "$wpath"
    elif [[ $kind == git ]] && orca worktree activate --worktree "identity:$id" --json &>/dev/null; then
      _kg_orca_front
      print "🐋 Orca で開きました: $(_kg_tilde $wpath)"
    else
      _kg_orca_front
      print "🐋 Orca のサイドバーから選んでください: $(_kg_tilde $wpath)"
    fi
  } always {
    rm -f -- $tmp
  }
}

# ─── kgh: ヘルプ（一覧から選んでそのまま実行）───────────────────
# 書式: "分類|名前|キー|説明"。コマンドを足したらここに 1 行足すとヘルプに出る。
# 名前が Ctrl+ / Alt+ で始まるものはキー操作（ヘルプからは実行しない）。
typeset -ga KG_NAV_HELP=(
  "移動|cdi|Alt+J|作業フォルダ一覧から選んで移動。cdi nip で絞り込み / 中で Ctrl+O 中へ・Ctrl+U 戻る・Alt+O Orcaで開く"
  "移動|cdi-add||今いるフォルダを cdi のブックマーク(📌)に追加"
  "移動|cdi-rm||cdi のブックマークを選んで削除"
  "移動|cdr||git リポジトリのルートへ戻る"
  "移動|up||親フォルダを選んで上がる（up 2 で 2 つ上）"
  "移動|z||z キーワード で、よく行くフォルダへジャンプ（zoxide）"
  "移動|zi||zoxide の履歴から選んで移動"
  "移動|Alt+C||今いる場所の下のフォルダを選んで移動（fzf 標準）"
  "Orca|ops|Alt+O|Orca の全ワークスペースの進行状況。Enter で Orca へ / Alt+C でそこへ cd"
  "Orca|oo||今いるプロジェクトを Orca で開く（oo パス も可。未登録なら登録）"
  "Git|gco||ブランチを選んで切り替え（リモートも可）"
  "Git|lg||lazygit を開く"
  "開発|npr||package.json の scripts を選んで実行（bun/pnpm/yarn/npm 自動判別）"
  "開発|fport||LISTEN 中のポート一覧。Enter でブラウザ / Ctrl+X で停止"
  "開発|fkill||プロセスを選んで止める（Tab で複数）"
  "検索|Ctrl+R||コマンド履歴をあいまい検索"
  "検索|Ctrl+T||ファイルを選んでコマンドラインに挿入"
  "ヘルプ|kgh|Alt+H|この一覧。Enter で実行 / Ctrl+E でコマンドラインに入れる"
)

kgh() {
  _kg_need fzf || return
  local out key sel name e
  local -a f
  out=$(for e in $KG_NAV_HELP; do
          f=("${(@s:|:)e}")
          printf '%s\t%s\n' "$(printf '[%s] %-8s %-6s %s' $f[1] $f[2] "$f[3]" $f[4])" $f[2]
        done |
        fzf --delimiter=$'\t' --with-nth=1 --tiebreak=index --height=70% \
            --prompt='コマンド > ' \
            --header='Enter:実行  Ctrl+E:コマンドラインに入れる（引数を足すとき）  Esc:閉じる' \
            --expect=ctrl-e) || return
  key=${out%%$'\n'*}
  sel=${out#*$'\n'}
  name=${sel##*$'\t'}
  if [[ $name == (Ctrl|Alt)+* ]]; then
    print "⌨  $name はキー操作です。プロンプトで $name を押してください。"
    return 0
  fi
  if [[ $key == ctrl-e ]]; then
    print -z -- "$name "
  else
    print -s -- "$name"
    eval "$name"
  fi
}

# ─── キー（左 Option = Alt。Ghostty の macos-option-as-alt = left 前提）──
# 入力途中の文字列は退避して、コマンド終了後のプロンプトに戻す。
_kg_widget_run() {
  [[ -n $BUFFER ]] && zle push-line
  BUFFER=$1
  zle accept-line
}
kg-cdi-widget()  { _kg_widget_run cdi }
kg-ops-widget()  { _kg_widget_run ops }
kg-help-widget() { _kg_widget_run kgh }
zle -N kg-cdi-widget
zle -N kg-ops-widget
zle -N kg-help-widget
() {
  local km
  for km in emacs viins; do
    bindkey -M $km '\ej' kg-cdi-widget
    bindkey -M $km '\eo' kg-ops-widget
    bindkey -M $km '\eh' kg-help-widget
  done
}
