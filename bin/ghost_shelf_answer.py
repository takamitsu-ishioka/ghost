"""The public Ghost with two tools that only read (search_shelf, read_shelf). Called only by ghost_shelf_answer.sh.
What it says of itself, and the prices, are taken from ghost_public_answer.py beside this file."""
import ast, datetime, json, os, re, sys, time

constitution_path, material_dir, shelf_path, model, env_path, pylib, conv_dir, conv_id, asker_name = sys.argv[1:10]
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, pylib]
import anthropic  # noqa: E402
import ghost_language  # noqa: E402
import ghost_shelf as shelf  # noqa: E402

MOST = 6             # times it may look, for one question
MOST_USD = 0.30     # after this much for one question it may not look any more, and has to answer
MOST_SECONDS = 150  # the entrance waits 180 seconds, and would then not hear what it has cost
MAX_ANSWER_TOKENS = 8000
MAX_HISTORY_TURNS = 10
MAX_HISTORY_CHARS = 12_000
JST = datetime.timezone(datetime.timedelta(hours=9))


def err(msg):
    print(f"ghost_shelf_answer: {msg}", file=sys.stderr)


def from_public(*names):
    with open(os.path.join(HERE, "ghost_public_answer.py"), encoding="utf-8") as f:
        tree = ast.parse(f.read())
    found = {n.targets[0].id: ast.literal_eval(n.value) for n in tree.body
             if isinstance(n, ast.Assign) and isinstance(n.targets[0], ast.Name) and n.targets[0].id in names}
    return [found[n] for n in names]


def read_key():
    with open(env_path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("ANTHROPIC_API_KEY="):
                return line.split("=", 1)[1].strip().strip("\"'")
    return ""


def material():
    paths = sorted(os.path.join(r, n) for r, _, fs in os.walk(material_dir) for n in fs if n.endswith(".md"))
    return "\n\n".join(f'<document path="{os.path.relpath(p, material_dir)}">\n{open(p, encoding="utf-8").read()}\n</document>' for p in paths)


def history(path):
    turns = []
    if os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            try:
                r = json.loads(line)
                turns.append((r["question"], r["answer"]))
            except (ValueError, KeyError):
                continue
    kept, room = [], MAX_HISTORY_CHARS
    for q, a in reversed(turns[-MAX_HISTORY_TURNS:]):  # the newest first; a long talk must not make every further question dear
        room -= len(q) + len(a)
        if room < 0:
            break
        kept.insert(0, (q, a))
    return kept


def main():
    path = os.path.join(conv_dir, conv_id + ".jsonl")
    question = sys.stdin.read().strip()
    if not re.fullmatch(r"ext-[0-9a-f]{16}", conv_id) or not question or len(question) > 2000:
        err("a bad conversation id, or an empty or too long question")
        return 2
    instructions, prices = from_public("INSTRUCTIONS", "PRICES")
    rules = open(os.path.join(HERE, "ghost_shelf_rules.md"), encoding="utf-8").read().replace("{MOST}", str(MOST))
    rules += "\n" + open(os.path.join(HERE, "ghost_precedents.md"), encoding="utf-8").read()
    system = [{"type": "text", "text": instructions},
              {"type": "text", "text": f"<constitution>\n{open(constitution_path, encoding='utf-8').read()}\n</constitution>"},
              {"type": "text", "text": f"<material>\n{material()}\n</material>\n\n{rules}", "cache_control": {"type": "ephemeral"}}]
    messages, before = [], history(path)
    for q, a in before:
        messages += [{"role": "user", "content": q}, {"role": "assistant", "content": a}]
    system += ghost_language.blocks([q for q, _ in before], question)
    now = datetime.datetime.now(JST)
    today = f"<today>{now.year}年{now.month}月{now.day}日（{'月火水木金土日'[now.weekday()]}）{now.hour}時{now.minute}分</today>\n"  # beside the question, not in the system text: that would have to be paid for in full each time
    messages.append({"role": "user", "content": today + (question if before else f"<asker_name>{asker_name}</asker_name>\n\n{question}")})

    client = anthropic.Anthropic(api_key=read_key(), max_retries=1)
    end = time.monotonic() + MOST_SECONDS
    used, looked, total = 0, [], {"input": 0, "cache_write": 0, "cache_read": 0, "output": 0}
    usd, models, answer, code, enough, again = 0.0, [], None, 0, 0, False  # enough: 1 = told to answer now, 2 = asked to look all the same
    for turn in range(MOST + 4):  # each turn looks at least once, so this always ends
        left = end - time.monotonic()
        if left < 10:
            err("out of time")
            code = 5
            break
        try:
            answer = client.beta.messages.create(
                model=model, max_tokens=MAX_ANSWER_TOKENS, system=system, messages=messages, tools=shelf.TOOLS,
                tool_choice={"type": "none"} if enough > 1 else {"type": "auto"},  # a change here makes all that was read be paid for again, so only at the last
                timeout=min(75.0, left / 2),  # once more after a failure, and still in time
                cache_control={"type": "ephemeral"},  # what it has just read is not paid for in full again on the next turn
                output_config={"effort": "medium"}, betas=["server-side-fallback-2026-07-01"], fallbacks="default")
        except anthropic.BadRequestError as e:
            low = "credit balance" in str(e.message).lower()
            err("credit balance is too low" if low else f"bad request: {e.message}")
            code = 3 if low else 5
        except (anthropic.EnforcedSpendLimitReachedError, anthropic.ContractSpendLimitReachedError) as e:
            err(f"spend limit reached: {e}")
            code = 3
        except anthropic.APIStatusError as e:
            err(f"API error {e.status_code}: {e.message}")
            code = 5
        except anthropic.APIConnectionError:
            err("cannot reach the API")
            code = 5
        if code:
            break
        u = answer.usage
        now = {"input": u.input_tokens, "cache_write": u.cache_creation_input_tokens or 0, "cache_read": u.cache_read_input_tokens or 0, "output": u.output_tokens}
        models.append(answer.model)
        price = prices.get(answer.model) or prices[model]
        for k, v in now.items():
            total[k] += v
            usd += v * price[k] / 1_000_000
        if answer.stop_reason != "tool_use":
            if not again and not any(b.type == "text" and b.text.strip() for b in answer.content):
                again = True  # it sometimes ends without a word; asked once more, it answers (2026-12-31)
                err(f"ended without a word (stop_reason={answer.stop_reason}): once more")
                continue
            break
        messages.append({"role": "assistant", "content": answer.content})  # as it came, thinking too
        stop = enough > 0 or usd > MOST_USD or end - time.monotonic() < 60
        results = []
        for b in answer.content:
            if b.type != "tool_use":
                continue
            if stop or used >= MOST:
                text, bad = "調べる回数の上限です。ここまでに読んだ物で答えてください。", True
            else:
                used += 1
                looked.append(f"{b.name} {json.dumps(b.input, ensure_ascii=False)}")
                text, bad = shelf.use(shelf_path, b.name, b.input)
            results.append({"type": "tool_result", "tool_use_id": b.id, "content": text, "is_error": bad})
        if stop or used >= MOST:
            enough += 1
            results.append({"type": "text", "text": "調べるのはここまでです。もう道具を使わず、ここまでに読んだ物で答えてください。"})
        messages.append({"role": "user", "content": results})

    for line in looked:
        err("looked: " + line)
    err("usage: " + " ".join(f"{k}={v}" for k, v in total.items()) + f" turns={len(models)} looked={used}"  # the entrance keeps lines that begin so
        + f" model={'+'.join(dict.fromkeys(models)) or model} cost_usd~{usd:.4f}")  # also when it failed: what was used is paid for
    if code:
        return code
    text = "".join(b.text for b in answer.content if b.type == "text").strip()
    if answer.stop_reason not in ("end_turn", "stop_sequence", "max_tokens") or not text:
        err(f"no answer (stop_reason={answer.stop_reason})")
        return 5
    print(text)
    with open(path, "a", encoding="utf-8") as f:
        f.write(json.dumps({"time": datetime.datetime.now(JST).isoformat(timespec="seconds"), "name": asker_name, "question": question,
                            "answer": text, "model": answer.model, "looked": looked}, ensure_ascii=False) + "\n")
    return 0


sys.exit(main())
