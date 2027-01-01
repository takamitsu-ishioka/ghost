"""The Ghost with the shelf, with a make-believe API: what it may do, and where it stops. Costs nothing. Called by ghost_shelf_answer_test.sh. Argument: an empty directory."""
import re, json, os, shutil, subprocess, sys

t, here = sys.argv[1], os.path.dirname(os.path.abspath(__file__))
server = os.path.join(t, "bin")  # copies, beside a stand-in for the public program
for d in ("_pylib/anthropic", "m", "conv", "bin", "persona/llint_bin"):
    os.makedirs(os.path.join(t, d))
put = lambda n, s: open(os.path.join(t, n), "w", encoding="utf-8").write(s)
for n in ("ghost_language.py", "ghost_shelf.py", "ghost_shelf_answer.py", "ghost_shelf_answer.sh", "ghost_shelf_rules.md", "ghost_precedents.md"):
    shutil.copy(os.path.join(here, "..", "bin", n), server)
put("persona/llint_issue.json", "{}"); put("persona/llint_bin/llint_cache_check.sh", "#!/bin/sh\n[ ! -e \"$1/broken\" ]\n"); os.chmod(t + "/persona/llint_bin/llint_cache_check.sh", 0o755)
put("bin/ghost_public_answer.py", 'INSTRUCTIONS = "あなたは Ghost"\nPRICES = {"x": {"input": 2.0, "cache_write": 2.5, "cache_read": 0.1, "output": 10.0}}\nraise SystemExit("must not run")\n')
put("persona/CLAUDE.md", "憲法"); put("m/index.md", "資料"); put(".env", "OTHER=1\nANTHROPIC_API_KEY=not-a-real-key\n")
put("shelf.jsonl", "".join(json.dumps(dict(id=i, kind="記事", title=n, date=d, url="https://example.com/" + i, text=x), ensure_ascii=False) + "\n" for i, n, d, x in [
    ("a/new", "新しい記事", "2026-12-30", "ライフレコーダーを作った。" + "あ" * 7000 + "終わりの言葉"), ("a/old", "古い記事", "2026-01-01", "ライフレコーダーを作った。"), ("a/other", "別の記事", "2026-06-01", "ｌｌｉｎｔの話")]))
put("_pylib/anthropic/__init__.py", '''
import json, os
class APIStatusError(Exception):
    status_code, message = 400, "your credit balance is too low"
class APIConnectionError(Exception): pass
class BadRequestError(APIStatusError): pass
class EnforcedSpendLimitReachedError(APIStatusError): pass
class ContractSpendLimitReachedError(APIStatusError): pass
class O:
    def __init__(s, **k): s.__dict__.update(k)
class Anthropic:
    def __init__(s, **k): s.beta = s.messages = s; s.n = 0
    def create(s, **k):
        script = json.load(open(os.environ["SCRIPT"])); step = script[min(s.n, len(script) - 1)]; s.n += 1
        with open(os.environ["SEEN"], "a") as f: f.write(json.dumps(k, ensure_ascii=False, default=lambda o: o.__dict__) + "\\n")
        if step == "broke": raise BadRequestError()
        if k["tool_choice"]["type"] == "none": step = "answered at last"
        u = O(input_tokens=10, cache_creation_input_tokens=100, cache_read_input_tokens=1000, output_tokens=20)
        if isinstance(step, str): return O(content=[O(type="text", text=step)] if step != "refused" else [], stop_reason="refusal" if step == "refused" else "end_turn", usage=u, model="x")
        return O(content=[O(type="thinking", thinking="", signature="s")] + [O(type="tool_use", id=f"t{s.n}{i}", name=n, input=g) for i, (n, g) in enumerate(step)], stop_reason="tool_use", usage=u, model="x")
''')


def run(name, script, question="なぜ作ったの"):
    put("script", json.dumps(script)); put("seen", "")
    r = subprocess.run([server + "/ghost_shelf_answer.sh", *(os.path.join(t, n) for n in ("persona", "m", "shelf.jsonl")), "x", t + "/conv", "ext-" + name * 16, "訪問者"],
                       input=question, capture_output=True, text=True, env={"PATH": os.environ["PATH"], "SCRIPT": t + "/script", "SEEN": t + "/seen"})
    return r, [json.loads(l) for l in open(t + "/seen", encoding="utf-8")]


def results(sent):
    return [b["content"] for m in sent[-1]["messages"] if m["role"] == "user" and isinstance(m["content"], list) for b in m["content"] if b["type"] == "tool_result"]


def is_(what, got, want=True):
    print(("ok   " if got == want else "NG   ") + "shelf: " + what + ("" if got == want else f": {got!r}, expected {want!r}"))
    if got != want:
        sys.exit(1)


r, s = run("a", ["知っています"])
is_("what it knows, it answers without looking", (r.returncode, r.stdout, len(s)), (0, "知っています\n", 1))
r, s = run("6", ["refused", "答えます"])
is_("it ended without a word: asked once more", (r.returncode, r.stdout, len(s)), (0, "答えます\n", 2))
r, s = run("5", ["refused"])
is_("without a word twice: no answer, and no third time", (r.returncode, r.stdout, len(s)), (5, "", 2))
r, s = run("b", [[("search_shelf", {"words": "ライフレコーダー　作った"})], [("read_shelf", {"id": "a/new", "part": 2})], "答え"])
found, part = results(s)
is_("it looks, reads, and answers", (r.returncode, r.stdout), (0, "答え\n"))
is_("the newer one comes first, with date and address", found.index("a/new") < found.index("a/old") and "2026-12-30" in found and "https://example.com/a/new" in found and "a/other" not in found)
is_("a long document is read part by part", part.endswith("終わりの言葉") and "部分: 2/2" in part)
is_("what was sent before is sent again unchanged, thinking too", s[2]["messages"][:3] == s[1]["messages"] and s[1]["messages"][1]["content"][0]["type"] == "thinking")
is_("what it looked at and what it cost are told", "looked=2 " in r.stderr and "cost_usd~0.0017" in r.stderr and "not-a-real-key" not in r.stderr + json.dumps(s))
r, s = run("b", ["続き"], "ほかには？")
is_("the next question brings the talk so far, in words only", [re.sub(r"^<today>[^<]*</today>\n", "", m["content"]) for m in s[0]["messages"]][1:], ["答え", "ほかには？"])
is_("it is told what day it is, beside the question", bool(re.fullmatch(r"<today>20\d\d年\d+月\d+日（[月火水木金土日]）\d+時\d+分</today>\nほかには？", s[0]["messages"][-1]["content"])), True)
is_("it knows what it was once fooled by", "判例" in s[0]["system"][2]["text"], True)
put("conv/ext-" + "9" * 16 + ".jsonl", "".join(json.dumps({"question": f"q{i}", "answer": "あ" * 5000}, ensure_ascii=False) + "\n" for i in range(9)))
r, s = run("9", ["短く"])
is_("a long talk is sent again only in part, the newest", [m["content"] for m in s[0]["messages"] if m["role"] == "user"][:-1], ["q7", "q8"])
r, s = run("c", [[("read_shelf", {"id": i, "part": 1}) for i in ("../.env", t + "/.env", "/etc/passwd", "a/none")], "無い"])
is_("nothing outside the shelf can be read", set(results(s)), {"その id の文書は、公開の棚にありません。"})
r, s = run("d", [[("run", {"command": "ls"}), ("read_shelf", {"id": "a/old", "part": "1"}), ("read_shelf", {"id": "a/old", "part": 0}), ("search_shelf", {"words": " "})], "だめ"])
is_("only the two things, asked for rightly", [x[:6] for x in results(s)], ["その道具か、", "その道具か、", "部分は 1 ", "言葉がありま"])
r, s = run("e", [[("search_shelf", {"words": "ＬＬＩＮＴ"})] * 4])
is_("it looks 6 times at most, then has to answer", (r.stdout, len(s), s[-1]["tool_choice"]["type"], sum("上限" in x for x in results(s)), "looked=6 " in r.stderr), ("answered at last\n", 4, "none", 6, True))
is_("wide and narrow letters are the same", "別の記事" in results(s)[0])
r, s = run("f", [[("search_shelf", {"words": "作った"})], "broke"])
is_("no money left: said so, and what was used is told", (r.returncode, r.stdout, "turns=1 looked=1" in r.stderr), (3, "", True))
r, s = run("0", ["refused"])
is_("a refusal is not an answer, and is not kept", (r.returncode, r.stdout, os.path.exists(t + "/conv/ext-" + "0" * 16 + ".jsonl")), (5, "", False))
r, s = run("1", ["答え"])
is_("the entrance finds the cost in its log", [l for l in r.stderr.splitlines() if "usage: input=" in l and "cost_usd~" in l] != [])
is_("the rules for the public are given, nothing of the trial", "案内先" in json.dumps(s[0]["system"], ensure_ascii=False) and "ask_author" not in json.dumps(s[0]["system"]))
def told(s):
    last = s[0]["system"][-1]["text"]
    return "other" if "does not write in Japanese" in last else "same" if "latest question" in last else ""
got = []
for who, q in (("3", "Is it free?"), ("3", "日本語でお願いします"), ("3", "OK?"), ("4", "这个免费吗？"), ("6", "無料ですか？")):
    got.append(told(run(who, ["答え"], q)[1]))
is_("the language: not Japanese; Japanese; a talk that changes; Chinese; Japanese", got, ["other", "", "same", "same", ""])
put("persona/broken", "")
r, s = run("2", ["答え"])
is_("a constitution that does not pass LLint: no answer, no cost", (r.returncode, r.stdout, len(s)), (4, "", 0))
