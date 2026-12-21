#!/bin/bash
# 公開用の Ghost: 外部の質問 1 件に、Claude API を 1 回だけ呼んで答える。道具は持たない（質疑応答だけ）。
# 質問は stdin、答えは stdout。使ったトークンと費用の概算は stderr。
# 規則は <persona_dir>/CLAUDE.md（LLint が発行した憲法の写しに限る）、資料は <material_dir> の *.md 全部（名前の順）。
# 資料は毎回同じ順で渡すので、5 分以内の次の質問ではキャッシュが効き、安くなる。
# 会話は <conversation_dir>/<conversation_id>.jsonl に 1 問答 1 行で残し、次の質問に前の問答（新しい 10 件まで）を添える。
#   この記録は、作者が資料を直すのにも使う（2026-12-21 山田が決定。ページにそう書く）。IP アドレスは持たない。
#   <conversation_id> は ext-<16 桁の 16 進数>。名前と、訪問者のブラウザーだけが知る合言葉から、入口が作る。
# 回数の上限は、呼び出す側（PLATON の入口）が数える。
# API の鍵は、このリポジトリの .env の ANTHROPIC_API_KEY から読む（.env.template をコピーして、ヒトが書く）。
# 終了コード: 0 = 答えた、2 = 引数・入力の誤り、3 = 残高不足（受け付けを止め、作者に知らせる）、
#             4 = 写しが LLint を通らない、5 = そのほかの失敗（API の誤り・断り）
set -euo pipefail

BASENAME="$(basename "$0")"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME <persona_dir> <material_dir> <model> <conversation_dir> <conversation_id> <asker_name>"
    echo "example: echo 'JibunDev は Mac で使えますか？' | $BASENAME ~/.ghost_constitution ~/ghost_material claude-sonnet-5-5 ~/ghost_conversations ext-0123456789abcdef taro"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

if [ "$#" -ne 6 ]; then
  usage "Wrong number of arguments"
  exit 2
fi
persona_dir="$1"; material_dir="$2"; model="$3"; conv_dir="$4"; conv_id="$5"; asker_name="$6"

if [ ! -r "$persona_dir/CLAUDE.md" ]; then
  usage "Cannot read CLAUDE.md in persona_dir: $persona_dir"
  exit 2
fi
if [ ! -d "$material_dir" ]; then
  usage "Not a directory: $material_dir"
  exit 2
fi
if [ ! -d "$conv_dir" ]; then
  usage "Not a directory: $conv_dir"
  exit 2
fi
if [ ! -r "$REPO_DIR/.env" ]; then
  echo "$BASENAME: no $REPO_DIR/.env" >&2
  echo "Next: copy .env.template to .env and write ANTHROPIC_API_KEY (a human does this)" >&2
  exit 2
fi

# 憲法は必ず LLint を通る（ghost_ask.sh と同じ確かめ方）
llint="$persona_dir/llint_bin"
if [ ! -e "$persona_dir/llint_issue.json" ] || [ ! -x "$llint/llint_cache_check.sh" ] \
   || ! "$llint/llint_cache_check.sh" "$persona_dir" >&2; then
  echo "$BASENAME: the constitution copy does not pass LLint; no answer is given: $persona_dir" >&2
  echo "Next: issue the copy again with llint_cache_issue.sh" >&2
  exit 4
fi

exec python3 -I "$SCRIPT_DIR/ghost_public_answer.py" \
  "$persona_dir/CLAUDE.md" "$material_dir" "$model" "$REPO_DIR/.env" "$REPO_DIR/_pylib" \
  "$conv_dir" "$conv_id" "$asker_name"
