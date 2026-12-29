#!/bin/bash
# ghost_ask.sh を、偽の claude で試験する(LAN の入口の試験は PLATON にある)(通信も LLM も使わない)。引数なし。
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

# LLint の発行した写し。LLint は偽物で、ここで試すのは Ghost の側のつなぎ方だけ
mkdir "$T/llint"; echo '{}' > "$T/persona/llint_issue.json"; ln -s "$T/llint" "$T/persona/llint_bin"
printf '#!/bin/bash\nexit "${FAKE_CACHE:-0}"\n' > "$T/llint/llint_cache_check.sh"
cat > "$T/llint/llint_answer_check.sh" <<'F'
#!/bin/bash
cat > "$FAKE_LOG.qa"; [ "${FAKE_CHECK:-0}" = 1 ] && printf '%s\n' '{"verdict": "conflict", "rule": "規則 X", "models": ["a", "b"]}' '{"verdict": "split", "rule": "規則 Y", "models": ["a"]}'
exit "${FAKE_CHECK:-0}"
F
chmod +x "$T/llint/"*.sh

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

ok "taught: nothing taught, nothing said" '! grep -q "教えた答え" "$T/log"'
printf '%s\n' '{"question":"酒は","answer":"日本酒"}' '{"question":"酒は","answer":"泡盛"}' '' '{"question":"年は","answer":"秘密"}' '{"question":"年は","answer":""}' | "$ROOT/bin/ghost_taught_print.sh" > "$T/persona/taught.md"
ok "taught: the last answer counts, a taken-back one is gone" 'grep -q 泡盛 "$T/persona/taught.md" && ! grep -qE "日本酒|秘密|年は" "$T/persona/taught.md"'
ok "taught: a broken record is refused" '! echo "{" | "$ROOT/bin/ghost_taught_print.sh" >/dev/null 2>&1'
ok "taught: Ghost is given it after the rules" 'echo q | ask ext-yamada >/dev/null && [ "$(grep -nx rules "$T/log" | cut -d: -f1)" -lt "$(grep -n 泡盛 "$T/log" | cut -d: -f1)" ]'
ok "taught: an old conversation is told to read it again" 'echo q | ask "$me" >/dev/null && grep -q "taught.md も読み直す" "$T/log.question"'
rm "$T/persona/taught.md"

has() { case "$2" in *"$1"*) return 0 ;; *) return 1 ;; esac; }   # grep -q だと、書く側が途中で切られて失敗に見える
err() { "$ROOT/bin/ghost_ask.sh" "$1" "$T/target" sonnet "$T/persona" 2>&1 >/dev/null; }
ok "llint: a changed copy gives no answer" '! echo q | FAKE_CACHE=1 ask ext-yamada | grep -q . && ! echo q | FAKE_CACHE=1 ask ext-yamada'
ok "llint: question and answer reach the check unchanged" '[ "$(printf %s "$q" | ask ext-yamada)" = answer ] && Q="$q" python3 -c "import json,os; d=json.load(open(os.environ[\"FAKE_LOG\"]+\".qa\")); assert d==dict(question=os.environ[\"Q\"],answer=\"answer\\n\"), d"'
ok "llint: a finding goes to stderr, the answer and exit code stay" '[ "$(echo q | FAKE_CHECK=1 ask ext-yamada)" = answer ] && e="$(echo q | FAKE_CHECK=1 err ext-yamada)" && has "食い違うかもしれません: 規則 X" "$e" && has "割れた行が 1 件" "$e" && ! has "規則 Y" "$e"'
ok "llint: external cases are not kept" '[ ! -e "$HOME/.ghost_ask/cases.jsonl" ]'
ok "llint: internal cases are kept, for the owner only" 'echo q | FAKE_CHECK=1 ask "$me" >/dev/null && grep -q "規則 X" "$HOME/.ghost_ask/cases.jsonl" && grep -q "規則 Y" "$HOME/.ghost_ask/cases.jsonl" && [ "$(stat -c %a "$HOME/.ghost_ask/cases.jsonl")" = 600 ]'
ok "llint: a failed check is said, and the answer stays" 'has "照らせませんでした" "$(echo q | FAKE_CHECK=2 err ext-yamada)" && [ "$(echo q | FAKE_CHECK=2 ask ext-yamada)" = answer ]'
rm "$T/llint/llint_cache_check.sh"
ok "llint: a missing LLint gives no answer" '! echo q | ask ext-yamada >/dev/null'
rm "$T/persona/llint_issue.json" "$T/persona/llint_bin" "$T/log"
ok "llint: an unissued copy gives no answer, and the model is not called" '! echo q | ask ext-yamada | grep -q . && ! echo q | ask "$me" >/dev/null && has "not issued by LLint" "$(echo q | err ext-yamada)" && [ ! -e "$T/log" ]'
[ "$fails" -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
