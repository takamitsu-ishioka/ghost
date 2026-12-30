#!/bin/bash
# 道具つきの公開用 Ghost（bin/ghost_shelf_answer.sh）の試験。作り物の API を使うので、鍵も費用も要らない。
set -euo pipefail
if [ "$#" -ne 0 ]; then
  { echo "$(basename "$0"): Too many arguments"; echo "usage: $(basename "$0")"; echo "example: $(basename "$0")"; } >&2
  exit 1
fi
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
python3 "$(dirname "$0")/ghost_shelf_answer_test.py" "$T"
echo "$(basename "$0"): all ok"
