#!/usr/bin/env python3
"""Export questions with the answer keys removed, for an independent blind-solve pass.

Usage: blind_export.py [--checks] OUT_DIR [topic-id ...]

--checks exports only the card-check questions (ids ending -cNN).

Writes OUT_DIR/<topic-id>.json. Options, blank choices and order lines are shuffled
with a seed derived from the question id, so blind_diff.py can map answers back.
"""
import json
import os
import random
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTENT = os.path.join(ROOT, "Interviewer", "Resources", "Content")


def is_check(qid):
    """Card-check questions have ids like heap-c03 (the 30 base questions are -qNN)."""
    tail = qid.rsplit("-", 1)[-1]
    return tail[:1] == "c" and tail[1:].isdigit()


def perm(qid, salt, n):
    order = list(range(n))
    random.Random(f"{qid}|{salt}").shuffle(order)
    return order  # order[display position] = original index


def blind(q):
    out = {k: q[k] for k in ("id", "kind", "prompt") if k in q}
    if "code" in q:
        out["code"] = q["code"]
    kind = q["kind"]
    if kind in ("choice", "multi"):
        order = perm(q["id"], "options", len(q["options"]))
        out["options"] = [q["options"][i] for i in order]
    elif kind == "cloze":
        out["blanks"] = []
        for b, blank in enumerate(q["blanks"]):
            order = perm(q["id"], f"blank{b}", len(blank["options"]))
            out["blanks"].append([blank["options"][i] for i in order])
    elif kind == "order":
        order = perm(q["id"], "lines", len(q["lines"]))
        out["shuffledLines"] = [q["lines"][i] for i in order]
    return out


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    only_checks = "--checks" in sys.argv
    sys.argv = [a for a in sys.argv if a != "--checks"]
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    ids = sys.argv[2:] or sorted(
        f[:-5] for f in os.listdir(CONTENT) if f.endswith(".json") and f not in ("tracks.json", "plan.json"))
    for tid in ids:
        with open(os.path.join(CONTENT, tid + ".json"), encoding="utf-8") as f:
            topic = json.load(f)
        blind_topic = {"id": tid, "title": topic["title"],
                       "questions": [blind(q) for q in topic["questions"]
                                     if not only_checks or is_check(q["id"])]}
        with open(os.path.join(out_dir, tid + ".json"), "w", encoding="utf-8") as f:
            json.dump(blind_topic, f, indent=1, ensure_ascii=False)
        print(f"{tid}: {len(blind_topic['questions'])} questions")
    return 0


if __name__ == "__main__":
    sys.exit(main())
