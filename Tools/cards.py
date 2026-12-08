#!/usr/bin/env python3
"""Show a topic's lesson cards: the units the app teaches one at a time.

Usage: cards.py TOPIC_ID [--brief]

Card 0 is "The idea". Cards 1..D are the deep-dive sections in order. Then the quick
reference: D+1 when to use it and look-alikes, D+2 the template with its notes and
walkthrough, D+3 costs, pitfalls and C# notes. Then one card per worked problem:
D+4, D+5, ... A question's `after` is the index of the card a learner must have read to
be asked it.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTENT = os.path.join(ROOT, "Interviewer", "Resources", "Content")


def cards(topic):
    lesson = topic["lesson"]
    h = lesson.get("headings") or {}
    out = [("The idea", lesson["idea"])]
    for sec in lesson.get("deepDive") or []:
        body = []
        for b in sec["blocks"]:
            kind, val = next(iter(b.items()))
            body.append(val if isinstance(val, str) else "\n".join("- " + x for x in val))
        out.append((sec["title"], "\n\n".join(body)))
    out.append((h.get("when", "Reach for it when") + " / " + h.get("notWhen", "Look-alikes"),
                "\n".join("- " + x for x in lesson["whenToUse"]) + "\n\nNot when:\n"
                + "\n".join("- " + x for x in lesson["notWhen"])))
    out.append((h.get("template", "Template") + " / " + h.get("walkthrough", "Walkthrough"),
                lesson["template"] + "\n\n" + "\n".join("- " + x for x in lesson["templateNotes"])
                + "\n\n" + lesson["walkthrough"] + "\n\n" + lesson.get("walkthroughTrace", "")))
    out.append((h.get("complexity", "Complexity") + " / " + h.get("pitfalls", "Pitfalls")
                + " / " + h.get("csharp", "C# notes"),
                f"{lesson['time']} time, {lesson['space']} space. {lesson['complexityWhy']}\n\n"
                + "\n".join("- " + x for x in lesson["pitfalls"]) + "\n\n"
                + "\n".join("- " + x for x in lesson["csharpTips"])))
    for p in topic["problems"]:
        out.append((f"Worked problem: {p['title']} ({p['difficulty']})",
                    p["prompt"] + "\n\nInsight: " + p["insight"]
                    + ("\n\n" + p["trace"] if p.get("trace") else "")
                    + "\n\n" + p["code"]
                    + f"\n\n{p['time']} time, {p['space']} space. {p['complexityWhy']}"))
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1:
        sys.exit(__doc__)
    brief = "--brief" in sys.argv
    with open(os.path.join(CONTENT, args[0] + ".json"), encoding="utf-8") as f:
        topic = json.load(f)
    per_card = {}
    for q in topic["questions"]:
        if "after" in q:
            per_card.setdefault(q["after"], []).append(q["id"].rsplit("-", 1)[-1])
    levels = {q["id"].rsplit("-", 1)[-1]: q["difficulty"] for q in topic["questions"]}
    for i, (title, body) in enumerate(cards(topic)):
        tagged = " ".join(f"{t}(d{levels[t]})" for t in per_card.get(i, [])) or "none"
        print(f"\n===== CARD {i}: {title}   [questions: {tagged}]")
        if not brief:
            print(body)


if __name__ == "__main__":
    main()
