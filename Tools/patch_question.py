#!/usr/bin/env python3
"""Apply a small edit to one question: patch_question.py QUESTION_ID 'python-expr over q'.

Example: patch_question.py trie-q20 'q.update(prompt="...")'
The file is rewritten with 2-space JSON indentation.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTENT = os.path.join(ROOT, "Interviewer", "Resources", "Content")


def main():
    qid, code = sys.argv[1], sys.argv[2]
    tid = qid.rsplit("-", 1)[0]
    path = os.path.join(CONTENT, tid + ".json")
    with open(path, encoding="utf-8") as f:
        topic = json.load(f)
    items = topic["questions"] + topic["problems"]
    q = next(x for x in items if x["id"] == qid)
    exec(code, {"q": q, "topic": topic})
    with open(path, "w", encoding="utf-8") as f:
        json.dump(topic, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print("patched", qid)


if __name__ == "__main__":
    main()
