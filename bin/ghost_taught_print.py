"""単独では実行しない。ghost_taught_print.sh から呼ぶ。"""
import json
import sys

got = {}
for number, line in enumerate(sys.stdin, 1):
    if not line.strip():
        continue
    try:
        o = json.loads(line)
        question, answer = " ".join(o["question"].split()), o["answer"].strip()
        kind = "approach" if o.get("type") == "approach" else "answer"
    except (ValueError, KeyError, TypeError, AttributeError) as e:
        sys.exit(f"ghost_taught_print.sh: line {number}: {type(e).__name__}. Next: fix that line of the record")
    got.pop(question, None)
    if answer:
        got[question] = (answer, kind)
answers = [(q, a) for q, (a, k) in got.items() if k == "answer"]
ways = [(q, a) for q, (a, k) in got.items() if k == "approach"]
print("# 設計者が Ghost に教えたこと\n")
print("設計者（ヒト）が、Ghost の答えを見て教えた記録。まだ憲法・判例・知識に移していないもの。")
print("- 憲法と食い違ったら、憲法を採り、食い違っていると伝える。憲法のほかの資料と食い違ったら、教えたことを採る\n")
print("## 教えた答え（事実）\n")
print("同じ意味の質問には、言い方が違っても、この答えで答える。\n")
if answers:
    for question, answer in answers:
        print(f"### 質問: {question}\n\n{answer}\n")
else:
    print("（まだ無い）\n")
print("## 教えた答え方（方針）\n")
print("答えそのものではなく、答え方の指図。読み上げず、指図のとおりに答える。似た場面にも当てはめる。\n")
if ways:
    for question, way in ways:
        print(f"### こんな質問には: {question}\n\n{way}\n")
else:
    print("（まだ無い）")
