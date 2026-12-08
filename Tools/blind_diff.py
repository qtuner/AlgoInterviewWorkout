#!/usr/bin/env python3
"""Compare blind-solve answers with the answer keys.

Usage: blind_diff.py [--checks] ANSWERS_DIR [topic-id ...]

ANSWERS_DIR/<topic-id>.json maps question id -> answer object, using the positions
shown in the blind export:
  choice : {"answer": 2}
  multi  : {"answers": [0, 3]}
  cloze  : {"blanks": [1, 0]}            (one chosen position per blank)
  order  : {"order": [3, 0, 2, 1]}       (positions in shuffledLines, in code order)
  bugline: {"bugLine": 5, "fix": "..."}
Optional on any answer: "flag" (string describing ambiguity or an error in the question).
"""
import json
import os
import sys

from blind_export import CONTENT, is_check, perm


def check(q, a):
    """Returns (agrees, description of the solver's answer in original terms)."""
    kind = q["kind"]
    try:
        if kind == "choice":
            order = perm(q["id"], "options", len(q["options"]))
            got = order[a["answer"]]
            return got == q["answer"], f"picked: {q['options'][got]!r} | key: {q['options'][q['answer']]!r}"
        if kind == "multi":
            order = perm(q["id"], "options", len(q["options"]))
            got = sorted(order[i] for i in a["answers"])
            return got == sorted(q["answers"]), (
                f"picked: {[q['options'][i] for i in got]} | key: {[q['options'][i] for i in sorted(q['answers'])]}")
        if kind == "cloze":
            got = []
            for b, blank in enumerate(q["blanks"]):
                order = perm(q["id"], f"blank{b}", len(blank["options"]))
                got.append(order[a["blanks"][b]])
            key = [b["answer"] for b in q["blanks"]]
            return got == key, (
                f"picked: {[q['blanks'][i]['options'][g] for i, g in enumerate(got)]} | "
                f"key: {[b['options'][b['answer']] for b in q['blanks']]}")
        if kind == "order":
            order = perm(q["id"], "lines", len(q["lines"]))
            got = [q["lines"][order[i]] for i in a["order"]]
            return got == q["lines"], "order differs:\n      " + "\n      ".join(got)
        if kind == "bugline":
            return a["bugLine"] == q["bugLine"], (
                f"picked line {a['bugLine']} (fix {a.get('fix')!r}) | key line {q['bugLine']} (fix {q['fix']!r})")
    except (KeyError, IndexError, TypeError) as e:
        return False, f"malformed answer {a!r}: {e}"
    return False, "unknown kind"


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    only_checks = "--checks" in sys.argv
    sys.argv = [a for a in sys.argv if a != "--checks"]
    answers_dir = sys.argv[1]
    ids = sys.argv[2:] or sorted(f[:-5] for f in os.listdir(answers_dir) if f.endswith(".json"))
    total = disagreements = flags = missing = 0
    for tid in ids:
        with open(os.path.join(CONTENT, tid + ".json"), encoding="utf-8") as f:
            topic = json.load(f)
        path = os.path.join(answers_dir, tid + ".json")
        if not os.path.exists(path):
            print(f"{tid}: no answers file")
            continue
        with open(path, encoding="utf-8") as f:
            answers = json.load(f)
        for q in topic["questions"]:
            if only_checks and not is_check(q["id"]):
                continue
            total += 1
            a = answers.get(q["id"])
            if a is None:
                missing += 1
                print(f"MISSING  {q['id']}")
                continue
            ok, detail = check(q, a)
            if not ok:
                disagreements += 1
                print(f"DISAGREE {q['id']} [{q['kind']}/{q['skill']}]\n    {detail}")
                if a.get("flag"):
                    print(f"    flag: {a['flag']}")
            elif a.get("flag"):
                flags += 1
                print(f"FLAG     {q['id']} [{q['kind']}/{q['skill']}] (answer agrees)\n    {a['flag']}")
    print(f"\n{total} questions: {disagreements} disagreements, {flags} flagged-but-agreeing, {missing} missing")
    return 0


if __name__ == "__main__":
    sys.exit(main())
