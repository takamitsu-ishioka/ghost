#!/bin/bash
# ghost_ask.sh と ghost_ask_lan_entry.sh を、偽の claude で試験する(通信も LLM も使わない)。引数なし。
# 確かめること: 外部の質問は会話を続けず何も残さない。内部の質問は続く。内部の名前は自己申告できない。質問の文が変わらない。
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
mkdir "$T/bin" "$T/home" "$T/target" "$T/persona"; echo "rules" > "$T/persona/CLAUDE.md"
cat > "$T/bin/claude" <<'F'
#!/bin/bash
printf '%s\n' "$@" > "$FAKE_LOG"
printf '%s' "${!#}" > "$FAKE_LOG.question"
echo "answer"
exit "${FAKE_RC:-0}"
F
chmod +x "$T/bin/claude"
export HOME="$T/home" PATH="$T/bin:$PATH" FAKE_LOG="$T/log"
unset SSH_ORIGINAL_COMMAND GHOST_ASKER
me="$(id -un)"; fails=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
ask() { "$ROOT/bin/ghost_ask.sh" "$1" "$T/target" sonnet "$T/persona" 2>/dev/null; }
entry() { "$ROOT/bin/ghost_ask_lan_entry.sh" "$T/target" sonnet "$T/persona" "$1" 2>/dev/null; }

q=$'1 行目\n  $(id) `id` "\x27\\'
ok "external: answer on stdout" '[ "$(printf %s "$q" | ask ext-yamada)" = answer ]'
ok "external: question unchanged" '[ "$(cat "$T/log.question")" = "$q" ]'
ok "external: not persisted, not resumed" 'grep -qx -- --no-session-persistence "$T/log" && ! grep -qxE -- "--resume|--session-id" "$T/log"'
ok "external: no state left" '[ ! -e "$HOME/.ghost_ask" ]'
ok "external: told that the name is self-declared" 'grep -q "外部の質問者「yamada」" "$T/log"'
ok "internal: first question starts a session" 'echo q | ask "$me" >/dev/null && grep -qx -- --session-id "$T/log"'
ok "internal: second question resumes it" 'echo q | ask "$me" >/dev/null && grep -qx -- --resume "$T/log"'
ok "external: claiming the internal name does not resume" 'echo q | ask "ext-$me" >/dev/null && ! grep -qx -- --resume "$T/log"'
ok "internal: another name is refused" '! echo q | ask "someone-else" >/dev/null'
ok "malformed external names are refused" '! echo q | ask "ext-" >/dev/null && ! echo q | ask "ext-../x" >/dev/null'
ok "empty question is refused" '! printf " \n" | ask ext-yamada >/dev/null'
ok "failure of claude is returned" '! echo q | FAKE_RC=3 ask ext-yamada >/dev/null'
ok "ssh command is not read by ghost_ask" 'echo from-stdin | SSH_ORIGINAL_COMMAND=from-ssh ask ext-yamada >/dev/null && [ "$(cat "$T/log.question")" = from-stdin ]'
export GHOST_ASKER=yamada
ok "entry: ssh command becomes the question" 'SSH_ORIGINAL_COMMAND="$q" entry 2999-12-31 >/dev/null </dev/null && [ "$(cat "$T/log.question")" = "$q" ]'
ok "entry: stdin works, caller is external" 'echo piped | entry 2999-12-31 >/dev/null && [ "$(cat "$T/log.question")" = piped ] && grep -q "外部の質問者「yamada」" "$T/log"'
ok "entry: refused after expiry" '! echo q | entry 2000-01-01 >/dev/null'
[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
