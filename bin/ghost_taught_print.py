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
    except (ValueError, KeyError, TypeError, AttributeError) as e:
        sys.exit(f"ghost_taught_print.sh: line {number}: {type(e).__name__}. Next: fix that line of the record")
    got.pop(question, None)
    if answer:
        got[question] = answer
print("# 設計者が Ghost に教えた答え\n")
print("設計者（ヒト）が、Ghost の答えを見て教えた記録。まだ憲法・判例・知識に移していないもの。")
print("- 同じ意味の質問には、言い方が違っても、この答えで答える")
print("- 教えた文が答えそのものではなく答え方の指図なら、読み上げず、指図のとおりに答える。似た場面にも当てはめる")
print("- 憲法と食い違ったら、憲法を採り、食い違っていると伝える。憲法のほかの資料と食い違ったら、教えた答えを採る\n")
for question, answer in got.items():
    print(f"## 質問: {question}\n\n{answer}\n")
if not got:
    print("（まだ無い）")
