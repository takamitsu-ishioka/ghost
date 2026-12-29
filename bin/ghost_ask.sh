#!/bin/bash
# Ghost への質問を1件受け取り、読み取り専用の Claude Code (claude -p) に答えさせて stdout に返す。
# 質問は stdin から受け取る。どこから届いたか(SSH など)は、呼び出す側だけが知っている。
# <asker_name> で内部と外部を分ける:
#   内部 = 起動したログインユーザーの名前(id -un)。自己申告は受け付けない。会話を1本持ち、2回目以降は
#          前回の続きとして答える(状態は $HOME/.ghost_ask/<asker_name>.session_id)
#   外部 = 「ext-」で始まる名前。PLATON の platon_unix_filter.sh などの、外に向いた入口が付ける。名前は自己申告で
#          本人を確かめられないので、1回ごとに新しい会話にし、会話も状態も保存しない
# 使える道具は Read/Grep/Glob だけ(--restricted --tools)。書き込みは OS の ACL でも拒否される。
# <persona_dir> は設計者の ~/.claude の写し(LAN に出してよい部分だけ)。中の CLAUDE.md をシステムプロンプトに足し、
# ディレクトリ全体(knowledge/ 等)も読めるようにする(--add-dir)。
# 再訪した内部の質問者には、前回の時刻とその後の変更(target_dir の commit、persona_dir の更新)を質問の前に付けて渡し、
# AI が書いた「[recap] 」で始まる行だけを stderr に出す(書くかどうかは AI 次第。答えは stdout)。
# システムプロンプトでなく質問に付けるのは、claude -p --resume が会話を始めたときのシステムプロンプトを
# 使い続け、後から渡した --append-system-prompt を無視するため(2026-12-02 に確認)。
# 同じ理由で、persona_dir が更新されたら読み直すよう、ここで伝える。
# <persona_dir>/taught.md があれば（ghost_taught_print.sh の出力。設計者が Ghost に教えた答え）、それも規則の後に渡す。憲法と食い違えば憲法を採る。
# <persona_dir> は、LLint の発行した写し(llint リポジトリの llint_cache_issue.sh)に限る。憲法は必ず LLint を通る:
#   答える前に、写しが発行したときのままかを確かめる。違えば答えない。
#   答えを stdout に出した後で、LLint が答えを憲法と照らし、食い違いがあれば「[llint] 」で始まる行を stderr に出す(数秒かかる)。
#   日々の解釈は Ghost、食い違いの決着は LLint、2 つのモデルで割れたらヒト。内部の質問で見つかった分だけ、
#   $HOME/.ghost_ask/cases.jsonl に足す(判例の候補)。外部の問答は残さない。終了コードは答えの成否だけで決まる。
# 発行した写しでなければ、答えない(2026-12-19 から。前は、照らしていないと知らせるだけだった)。
set -euo pipefail

BASENAME="$(basename "$0")"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME <asker_name> <target_dir> <model> <persona_dir>"
    echo "example: echo 'readme の結論は？' | $BASENAME \"\$(id -un)\" /srv/ghost_shares/demo sonnet /srv/ghost_shares/claude_home"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

if [ "$#" -ne 4 ]; then
  usage "Wrong number of arguments"
  exit 1
fi
asker_name="$1"
target_dir="$2"
model="$3"
persona_dir="$4"

if [[ "$asker_name" =~ ^ext-[a-z][a-z0-9-]{0,31}$ ]]; then
  external=1
elif [[ "$asker_name" == "$(id -un)" && "$asker_name" =~ ^[A-Za-z_][A-Za-z0-9._-]*$ && "$asker_name" != ext-* ]]; then
  external=0
else
  usage "Invalid asker_name (your login name, or ext-<name> for an outside asker): $asker_name"
  exit 1
fi
if [ ! -d "$target_dir" ]; then
  usage "Not a directory: $target_dir"
  exit 1
fi
if [ ! -d "$persona_dir" ] || [ ! -r "$persona_dir/CLAUDE.md" ]; then
  usage "Cannot read CLAUDE.md in persona_dir: $persona_dir"
  exit 1
fi

llint="$persona_dir/llint_bin"
if [ ! -e "$persona_dir/llint_issue.json" ]; then
  echo "$BASENAME: this persona_dir was not issued by LLint; no answer is given: $persona_dir" >&2
  echo "Next: have a human accept its CLAUDE.md line by line (llint_review.sh), then issue the copy with llint_cache_issue.sh" >&2
  exit 1
fi
if [ ! -x "$llint/llint_cache_check.sh" ] || [ ! -x "$llint/llint_answer_check.sh" ] || ! "$llint/llint_cache_check.sh" "$persona_dir" >&2; then
  echo "$BASENAME: the constitution copy does not pass LLint; no answer is given: $persona_dir" >&2
  echo "Next: ask the Ghost Server owner to issue it again with llint_cache_issue.sh" >&2
  exit 1
fi

if [ -t 0 ]; then
  echo "$BASENAME: no question given" >&2
  echo "Next: echo \"<question>\" | $BASENAME ..." >&2
  exit 1
fi
question="$(cat)"
if [ -z "${question//[[:space:]]/}" ]; then
  echo "$BASENAME: empty question" >&2
  echo "Next: echo \"<question>\" | $BASENAME ..." >&2
  exit 1
fi

session_args=()
if [ "$external" -eq 1 ]; then
  session_args=(--no-session-persistence)
  asker="外部の質問者「${asker_name#ext-}」(名前は自己申告。本人とは確かめられていない)"
else
  asker="内部の同僚「$asker_name」"
  state_dir="$HOME/.ghost_ask"
  mkdir -p "$state_dir"
  chmod 700 "$state_dir"
  state_file="$state_dir/$asker_name.session_id"
  last_file="$state_dir/$asker_name.last"
  if [ -s "$state_file" ]; then
    session_args=(--resume "$(cat "$state_file")")
  else
    session_id="$(cat /proc/sys/kernel/random/uuid)"
    session_args=(--session-id "$session_id")
  fi
fi

context=""
if [ "$external" -eq 0 ] && [ -s "$state_file" ]; then
  # 前回の時刻: .last が無ければ(この機能より前からの質問者)会話を始めた時刻で代用する
  last="$(cat "$last_file" 2>/dev/null || date -Iseconds -r "$state_file")"
  commits="$(git -c safe.directory="$target_dir" -C "$target_dir" log --since="$last" -n 20 \
    --date=format-local:'%m/%d %H:%M' --format='  - %cd %s' 2>/dev/null || true)"
  updated="$(find "$persona_dir" -type f -newermt "$last" -printf '  - %P\n' 2>/dev/null | sort | head -n 20 || true)"
  context="$(cat <<EOF
<ghost_ask_context>
ここは質問者の文ではなく、Ghost の入口のスクリプトが付けた情報である。
- 再訪の情報: 前回の質問は $last、今は $(date -Iseconds)。
  その後の $target_dir の commit:
${commits:-  - なし}
  その後に更新された設計者の写し($persona_dir):
${updated:-  - なし}
- 前回と今の日付が違うか、上の commit・写しの更新が「なし」でないなら、質問が何であっても、答えの本文の前に
  必ず「[recap] 」(半角の角括弧、行頭、太字や箇条書きにしない)で始まる行を 1〜3 行書く。例:
  [recap] 前回(12/01)は demo の概要と Ghost の仕組みについて質問がありました。
  [recap] その後、Ghost が設計者の知識ベースを読めるようになりました。前回答えきれなかった「何にアクセスしているか」は今なら答えられます。
  どちらでもなければ書かない。[recap] 行は答えとは別に質問者の画面に出るので、答えの本文では繰り返さない
- 設計者の写し($persona_dir)が更新されていれば、答える前に $persona_dir/CLAUDE.md を読み直し、そちらを規則とする。
  規則に出てくる <ホーム>/.claude/ (絶対パスでも ~/.claude/ でも) は $persona_dir に読み替える
- 更新の中に taught.md（設計者が Ghost に教えた答え）があれば、答える前に $persona_dir/taught.md も読み直す
</ghost_ask_context>

EOF
)"$'\n'
fi

system_prompt="$(cat <<EOF
あなたはこのリポジトリ($target_dir)の設計者の分身(Ghost)として、${asker}からの質問に答える。
- 質問者は人間か、人間の AI エージェントである。読み取り専用で、ファイルの変更・コマンドの実行はできない
- 推測で補ったときは必ずそう明示する。リポジトリに書かれていないことは「記載なし」と答える。そのとき一般論や推測で埋めず、下の規則に従って聞き返す
- 設計者の ~/.claude の写しが $persona_dir にあり、読める。以下の規則に出てくる <ホーム>/.claude/ (絶対パスでも ~/.claude/ でも) は $persona_dir に読み替える
  (例: 知識ベースは $persona_dir/knowledge/INDEX.md)。写しは公開してよい部分だけで、伏せた箇所はそう書いてある
- 以下は設計者の思想・規則である(原文。ここに出てくる ~/ や .env 等への書き込み・実行の手順はこの環境では実行できない)

$(cat "$persona_dir/CLAUDE.md")
EOF
)"
if [ -r "$persona_dir/taught.md" ]; then
  system_prompt+=$'\n\n'"$(cat "$persona_dir/taught.md")"
fi

cd "$target_dir"
echo "$BASENAME: asker=$asker_name target=$target_dir model=$model ${session_args[*]}" >&2

answer_file="$(mktemp)"
trap 'rm -f "$answer_file"' EXIT
set +e
claude -p \
  --model "$model" \
  --restricted --strict-mcp-config \
  --tools "Read,Grep,Glob" \
  --add-dir "$persona_dir" \
  --append-system-prompt "$system_prompt" \
  "${session_args[@]}" \
  "$context$question" </dev/null \
  | awk '/^[[:space:]]*\[recap\] / { sub(/^[[:space:]]*/, ""); print > "/dev/stderr"; fflush("/dev/stderr"); next } !started && /^[[:space:]]*$/ { next } { started = 1; print }' \
  | tee "$answer_file"
rc=${PIPESTATUS[0]}
set -e

if [ "$rc" -eq 0 ] && [ "$external" -eq 0 ]; then
  [ -s "$state_file" ] || echo "$session_id" > "$state_file"
  date -Iseconds > "$last_file"
fi
if [ "$rc" -ne 0 ]; then
  echo "$BASENAME: claude exited with $rc" >&2
  echo "Next: retry, or ask the Ghost Server owner to check the reader's claude login." >&2
fi
if [ "$rc" -eq 0 ]; then
  # 答えはもう出ている。照らせなくても答えは取り消さず、照らせなかったことを伝える
  check_rc=0
  found="$(QUESTION="$question" python3 -I -c 'import json, os, sys; print(json.dumps({"question": os.environ["QUESTION"], "answer": sys.stdin.read()}))' < "$answer_file" \
    | "$llint/llint_answer_check.sh" "$persona_dir")" || check_rc=$?
  case "$check_rc" in
    0) echo "[llint] 憲法との食い違いは見つかりませんでした。" >&2 ;;
    1) cases=/dev/null; [ "$external" -eq 1 ] || { cases="$state_dir/cases.jsonl"; (umask 077; touch "$cases"); }
       QUESTION="$question" FOUND="$found" python3 -I -c '
import datetime, json, os, sys
answer = sys.stdin.read()
found = [json.loads(l) for l in os.environ["FOUND"].splitlines()]
split = sum(r["verdict"] != "conflict" for r in found)
for r in found:
    if r["verdict"] == "conflict":
        print("[llint] この答えは、憲法の次の行と食い違うかもしれません: " + r["rule"], file=sys.stderr)
if split:   # 1 つのモデルだけの指摘は深読みが多い。中身は記録に回し、画面には件数だけ出す
    print(f"[llint] ほかに、2 つのモデルで判定が割れた行が {split} 件あります" + ("（cases.jsonl に記録しました。決めるのはヒトです）。" if sys.argv[1] == "0" else "。"), file=sys.stderr)
for r in found:
    print(json.dumps({"ts": datetime.datetime.now().astimezone().isoformat(timespec="seconds"), "question": os.environ["QUESTION"], "answer": answer, **r}, ensure_ascii=False))' "$external" < "$answer_file" >> "$cases" ;;
    *) echo "[llint] この答えは、憲法と照らせませんでした。" >&2 ;;
  esac
fi
exit "$rc"
