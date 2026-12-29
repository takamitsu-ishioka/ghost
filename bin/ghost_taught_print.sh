#!/bin/bash
# 設計者が Ghost に教えた記録（stdin、1 行 1 件の JSON）を、Ghost が読む文書（Markdown）にして stdout に出す。
# 記録は足すだけで、書き換えない: {"time": "...", "question": "...", "answer": "..."}
# 同じ質問は最後の行が有効。answer が空なら、取り消し。
# 標準の Ghost（ghost_ask.sh）には、写しのフォルダーに taught.md として置く。公開用の Ghost には、資料の 1 つとして渡す。
set -euo pipefail
BASENAME="$(basename "$0")"
if [ "$#" -ne 0 ] || [ -t 0 ]; then
  { echo "$BASENAME: Takes no arguments; give the record on stdin"
    echo "usage: $BASENAME < <taught.jsonl>"
    echo "example: $BASENAME < ~/_taught/taught.jsonl > ~/.ghost_constitution/taught.md"
    echo; awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"; } >&2
  exit 2
fi
exec python3 -I "$(dirname "${BASH_SOURCE[0]}")/ghost_taught_print.py"
