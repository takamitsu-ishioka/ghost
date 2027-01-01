"""Used by ghost_public_answer.py and ghost_shelf_answer.py. What the Ghost reads is in Japanese, and Japanese slips into its answers in other languages:
asking in the rules did not stop it (6 of 11, 2027-01-02). So the program looks at the letters, and says it last, after the cached text."""
import re

UNLESS = " If the visitor has asked for an answer in a certain language, use that language instead."
OTHER = ("The visitor does not write in Japanese. Write the whole answer, from the first line to the last, in the language of the visitor's question. "
         "Do not use Japanese sentences, and translate what you take from the Japanese documents." + UNLESS)
SAME = ("Write the whole answer in the language of the visitor's latest question, whatever the language of the documents and of the talk so far. "
        "If that question is too short to tell its language, keep to the language the visitor has used so far." + UNLESS)


def blocks(earlier, question):
    """What to add to the end of the system text. earlier: the visitor's questions before this one."""
    kana, kanji = "[\u3041-\u30ff]", "[\u3041-\u30ff\u4e00-\u9fff]"
    if re.search(kana, question):
        return []  # Japanese
    unsure = re.search(kanji, question) or any(re.search(kanji, q) for q in earlier)  # Chinese, or a talk that changes its language
    return [{"type": "text", "text": SAME if unsure else OTHER}]
