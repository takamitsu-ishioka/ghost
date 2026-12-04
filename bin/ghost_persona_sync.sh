#!/bin/bash
# 設計者の ~/.claude から CLAUDE.md と knowledge/*.md を写し、伏せ字表を当てて <persona_dir>(ghost ask が読む写し)を更新する。
# <redactions_tsv> は1行1件の TSV: <path(src からの相対)> <TAB> <伏せる文字列> <TAB> <置き換える文字列>。# で始まる行は注釈。
# 伏せる文字列そのものを含むので、git の外(ファイル名の先頭に _、権限 600)に置く。
# 伏せる文字列が1つでも見つからなければ、何も書かずに失敗する(元が変わって伏せ字が外れるのを防ぐ)。
# 何を伏せるかは人間が決める: 新しく出る文と変わる文を stderr に出し、credential らしい行に CHECK を付けるので、
# まず --dry-run で読み、必要なら伏せ字表に足してから --confirm で書く。
# stdout には <status>\t<path>(new|changed|removed|same)を出す。
set -euo pipefail

BASENAME="$(basename "$0")"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

usage() {
  {
    echo "$BASENAME: $1"
    echo "usage: $BASENAME <src_claude_dir> <redactions_tsv> <persona_dir> [--dry-run|--confirm]"
    echo "example: $BASENAME ~/.claude ~/.claude/_ghostdemo_redactions.tsv /srv/ghost_shares/claude_home --dry-run"
    echo
    awk 'NR>1 && /^#/{sub(/^# ?/,""); print; next} NR>1{exit}' "$0"
  } >&2
}

mode="write"
args=()
for arg in "$@"; do
  case "$arg" in
    --dry-run) [ "$mode" = "write" ] || { usage "Use only one of --dry-run and --confirm"; exit 1; }; mode="dry-run" ;;
    --confirm) [ "$mode" = "write" ] || { usage "Use only one of --dry-run and --confirm"; exit 1; }; mode="confirm" ;;
    -*) usage "Unknown option: $arg"; exit 1 ;;
    *) args+=("$arg") ;;
  esac
done
if [ "${#args[@]}" -ne 3 ]; then
  usage "Wrong number of arguments"
  exit 1
fi
src="${args[0]}"
redactions="${args[1]}"
dest="${args[2]}"

if [ ! -r "$src/CLAUDE.md" ]; then
  usage "Cannot read CLAUDE.md in src_claude_dir: $src"
  exit 1
fi
if [ ! -r "$redactions" ]; then
  usage "Cannot read redactions_tsv: $redactions"
  exit 1
fi
if [ ! -d "$dest" ] || [ ! -w "$dest" ]; then
  usage "persona_dir must be an existing writable directory: $dest"
  exit 1
fi
if [ "$(stat -c %a "$redactions")" != "600" ]; then
  echo "$BASENAME: warning: $redactions holds the hidden text; chmod 600 it" >&2
fi

GHOST_PERSONA_SYNC_BASENAME="$BASENAME" exec python3 -I "$SCRIPT_DIR/ghost_persona_sync.py" "$src" "$redactions" "$dest" "$mode"
