#!/usr/bin/env python3
"""Tag a topic's questions with lesson cards and install its card-check questions.

Usage: set_cards.py TOPIC_ID FILE.json

FILE.json:
{
  "after":  { "q01": 13, "q02": 4, ... },      one entry per base question (-qNN)
  "checks": [ { "after": 0, "kind": "choice", "skill": "concept", "difficulty": 1,
                "prompt": "...", "options": [...], "answer": 2,
                "explanation": "..." }, ... ]
}

`after` is a card index from `cards.py TOPIC_ID`. Checks are written without ids; they
are sorted by card and numbered TOPIC_ID-c01, -c02, ... Any checks already in the file
are replaced. Either key may be omitted to leave that part unchanged.

Two more keys make small changes without restating everything:
  "retag":     { "q07": 18, "c03": 5 }   move some questions (base or check) to another card
  "addChecks": [ {...}, ... ]            add checks to the ones already there
After any change the checks are re-sorted by card and renumbered, so a check's id can
change; refer to checks by the ids the file has when you start.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTENT = os.path.join(ROOT, "Interviewer", "Resources", "Content")


def is_check(qid):
    tail = qid.rsplit("-", 1)[-1]
    return tail[:1] == "c" and tail[1:].isdigit()


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    tid, src = sys.argv[1], sys.argv[2]
    path = os.path.join(CONTENT, tid + ".json")
    with open(path, encoding="utf-8") as f:
        topic = json.load(f)
    with open(src, encoding="utf-8") as f:
        spec = json.load(f)
    base = [q for q in topic["questions"] if not is_check(q["id"])]
    checks = [q for q in topic["questions"] if is_check(q["id"])]
    if "after" in spec:
        tags = spec["after"]
        want = {q["id"].rsplit("-", 1)[-1] for q in base}
        if set(tags) != want:
            sys.exit(f"after must have exactly these keys: missing {sorted(want - set(tags))}, "
                     f"unknown {sorted(set(tags) - want)}")
        for q in base:
            q["after"] = tags[q["id"].rsplit("-", 1)[-1]]
    if "checks" in spec:
        new = sorted(spec["checks"], key=lambda q: q["after"])  # stable: keeps author order per card
        checks = []
        for i, q in enumerate(new, 1):
            q = dict(q)
            q.pop("id", None)
            checks.append({"id": f"{tid}-c{i:02d}", **q})
    if "retag" in spec:
        by_tail = {q["id"].rsplit("-", 1)[-1]: q for q in base + checks}
        unknown = sorted(set(spec["retag"]) - set(by_tail))
        if unknown:
            sys.exit(f"retag: no such questions {unknown}")
        for tail, card in spec["retag"].items():
            by_tail[tail]["after"] = card
    if "addChecks" in spec:
        checks = checks + [dict(q) for q in spec["addChecks"]]
    if "retag" in spec or "addChecks" in spec:
        ordered = sorted(checks, key=lambda q: q["after"])
        checks = []
        for i, q in enumerate(ordered, 1):
            q = dict(q)
            q.pop("id", None)
            checks.append({"id": f"{tid}-c{i:02d}", **q})
    topic["questions"] = base + checks
    with open(path, "w", encoding="utf-8") as f:
        json.dump(topic, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print(f"{tid}: {len(base)} base questions tagged, {len(checks)} card checks")


if __name__ == "__main__":
    main()
