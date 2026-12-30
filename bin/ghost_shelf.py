"""The two things the Ghost can do with the shelf: look for words, and read one document. It only reads, and only what is in the one shelf file."""
import json, re, unicodedata

PART = 6000      # characters of a document given at a time
FOUND = 8        # documents shown for one search
TOOLS = [
    {"name": "search_shelf", "strict": True,
     "description": "作者の公開済みの記事と文書（公開の棚）を、言葉で探す。空白で区切った言葉のうち、多くを含む物から順に、id・日付・題・URL・前後の文を返す。意味ではなく文字の一致で探すので、短い名詞を 1〜4 個並べる（例: ライフレコーダー 作った きっかけ）。見つからなければ、別の言い方で探し直す。",
     "input_schema": {"type": "object", "properties": {"words": {"type": "string", "description": "探す言葉。空白で区切る"}}, "required": ["words"], "additionalProperties": False}},
    {"name": "read_shelf", "strict": True,
     "description": "公開の棚の文書を 1 つ読む。長い文書は部分に分かれている。part には search_shelf が示した部分の番号（分からなければ 1）を渡す。",
     "input_schema": {"type": "object", "properties": {"id": {"type": "string", "description": "search_shelf が返した id"}, "part": {"type": "integer", "description": "1 から始まる部分の番号"}}, "required": ["id", "part"], "additionalProperties": False}},
]


def flat(s):
    return unicodedata.normalize("NFKC", s).lower()


def documents(path):
    with open(path, encoding="utf-8") as f:
        for line in f:
            yield json.loads(line)


def head(d):
    return f'id: {d["id"]}\n種類: {d["kind"]}\n日付: {d["date"]}\n題: {d["title"]}\nURL: {d["url"]}'


def search(path, words):
    words = list(dict.fromkeys(flat(words).split()))[:8]
    if not words:
        return "言葉がありません。"
    hits = []
    for n, d in enumerate(documents(path)):  # one at a time: the server is small
        text, title = d["text"], flat(d["title"])
        low = flat(text)
        have = [w for w in words if w in low or w in title]
        if not have:
            continue
        # where the most of the words stand close together
        best, at = 0, 0
        for w in have:
            for m in list(re.finditer(re.escape(w), low))[:40]:
                near = low[max(0, m.start() - 150):m.start() + 250]
                k = sum(x in near for x in have)
                if k > best:
                    best, at = k, m.start()
        at = min(int(at * len(text) / max(1, len(low))), len(text) - 1)  # NFKC can change the length a little
        score = (len(have), sum(w in title for w in have), best)
        hits.append((score, -n, {k: d[k] for k in ("id", "kind", "date", "title", "url")}, at // PART + 1, -(-len(text) // PART), " ".join(text[max(0, at - 120):at + 240].split()), have))
        hits.sort(key=lambda h: h[:2], reverse=True)  # the same score: the newer one first
        del hits[FOUND:]
    if not hits:
        return "見つかりません。別の言葉で探してください。"
    return "\n\n".join(f"{head(d)}\n含む言葉: {' '.join(have)}\n部分: {part}/{parts}\n前後の文: …{near}…" for _, _, d, part, parts, near, have in hits)


def read(path, id_, part):
    for d in documents(path):
        if d["id"] == id_:
            parts = -(-len(d["text"]) // PART)
            if not 1 <= part <= parts:
                return f"部分は 1 から {parts} までです。"
            return f"{head(d)}\n部分: {part}/{parts}\n\n{d['text'][(part - 1) * PART:part * PART]}"
    return "その id の文書は、公開の棚にありません。"


def use(path, name, given):
    """Returns (text, is_error)."""
    if name == "search_shelf" and set(given) == {"words"} and isinstance(given["words"], str):
        return search(path, given["words"][:200]), False
    if name == "read_shelf" and set(given) == {"id", "part"} and isinstance(given["id"], str) and type(given["part"]) is int:
        return read(path, given["id"], given["part"]), False
    return "その道具か、渡し方が正しくありません。", True
