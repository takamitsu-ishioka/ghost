#!/bin/bash
# 公開用の Ghost（道具つき）: 外部の質問 1 件に、作者の公開済みの記事と文書（公開の棚）を自分で探して読み、答える。
# ghost_public_answer.sh と同じ役で、入口（PLATON の platon_web_serve.sh）から同じように呼べる。違いは <shelf_file> だけ。
# 質問は stdin、答えは stdout。使ったトークンと費用の概算は stderr。
# 道具は 2 つ（探す・読む）で、どちらも読むだけ。読めるのは <shelf_file> の中だけ。1 問で合わせて 6 回まで。
#   <shelf_file> は JSON Lines（id・kind・title・date・url・text）。公開した物だけを入れる。作者のほかの記録は、サーバーに置かない。
# 規則は <persona_dir>/CLAUDE.md（LLint が発行した憲法の写しに限る）、初めに渡す資料は <material_dir> の *.md 全部。入口になる短い文書だけを置く。
# 会話は <conversation_dir>/<conversation_id>.jsonl に 1 問答 1 行で残す（ghost_public_answer.sh と同じ形なので、行き来できる）。
# 小さなサーバーのため、答えるのは 1 度に 1 件。前の質問が終わるのを 20 秒まで待つ。メモリーが足りなくなれば、入口ではなくこれが止まる。
# 終了コード: 0 = 答えた、2 = 引数・入力の誤り、3 = 残高不足、4 = 写しが LLint を通らない、5 = そのほかの失敗、6 = 前の質問が終わらず、始めなかった
set -euo pipefail

BASENAME="$(basename "$0")"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME <persona_dir> <material_dir> <shelf_file> <model> <conversation_dir> <conversation_id> <asker_name>"
    echo "example: echo 'なぜライフレコーダーを作ったのですか？' | $BASENAME ~/constitution ~/material_first ~/shelf.jsonl claude-sonnet-5-5 ~/conversations ext-0123456789abcdef taro"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

[ "$#" -eq 7 ] || { usage "Wrong number of arguments"; exit 2; }
persona_dir="$1"; material_dir="$2"; shelf="$3"; model="$4"; conv_dir="$5"; conv_id="$6"; asker_name="$7"
[ -r "$persona_dir/CLAUDE.md" ] || { usage "Cannot read CLAUDE.md in persona_dir: $persona_dir"; exit 2; }
[ -d "$material_dir" ] || { usage "Not a directory: $material_dir"; exit 2; }
[ -s "$shelf" ] || { usage "No shelf: $shelf"; exit 2; }
[ -d "$conv_dir" ] || { usage "Not a directory: $conv_dir"; exit 2; }
if [ ! -r "$REPO_DIR/.env" ]; then
  echo "$BASENAME: no $REPO_DIR/.env" >&2
  echo "Next: copy .env.template to .env and write ANTHROPIC_API_KEY (a human does this)" >&2
  exit 2
fi

# 憲法は必ず LLint を通る（ghost_public_answer.sh と同じ確かめ方）
llint="$persona_dir/llint_bin"
if [ ! -e "$persona_dir/llint_issue.json" ] || [ ! -x "$llint/llint_cache_check.sh" ] \
   || ! "$llint/llint_cache_check.sh" "$persona_dir" >&2; then
  echo "$BASENAME: the constitution copy does not pass LLint; no answer is given: $persona_dir" >&2
  echo "Next: issue the copy again with llint_cache_issue.sh" >&2
  exit 4
fi

echo 1000 >/proc/self/oom_score_adj 2>/dev/null || true
exec 9>"$conv_dir/lock"
flock -w 20 9 || { echo "$BASENAME: another question is still being answered" >&2; exit 6; }
exec python3 -I "$SCRIPT_DIR/ghost_shelf_answer.py" \
  "$persona_dir/CLAUDE.md" "$material_dir" "$shelf" "$model" "$REPO_DIR/.env" "$REPO_DIR/_pylib" \
  "$conv_dir" "$conv_id" "$asker_name"
