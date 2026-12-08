#!/usr/bin/env python3
"""Edit a topic's lesson or problem text in place.

Usage: patch_lesson.py TOPIC_ID 'python statements'

The statements run with `lesson` (the lesson dict), `problems` (the list of problem
dicts) and `topic` in scope, e.g.

    patch_lesson.py heap 'lesson["idea"] = open("/tmp/idea.txt").read().strip()'
    patch_lesson.py heap 'lesson["pitfalls"][2] = "..."'
    patch_lesson.py heap 'problems[0]["insight"] = "..."'

Do not set lesson["deepDive"] here: edit Tools/deepdive/<topic>.md and run
set_deep_dive.py instead.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTENT = os.path.join(ROOT, "Interviewer", "Resources", "Content")


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    topic_id, code = sys.argv[1], sys.argv[2]
    path = os.path.join(CONTENT, topic_id + ".json")
    with open(path, encoding="utf-8") as f:
        topic = json.load(f)
    before = json.dumps(topic.get("lesson", {}).get("deepDive"))
    exec(code, {"lesson": topic["lesson"], "problems": topic["problems"], "topic": topic})
    if json.dumps(topic["lesson"].get("deepDive")) != before:
        sys.exit("deepDive is edited through Tools/deepdive/<topic>.md, not here")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(topic, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print("patched", topic_id)


if __name__ == "__main__":
    main()
