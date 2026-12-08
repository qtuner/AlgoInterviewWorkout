#!/usr/bin/env python3
"""Install lesson deep dives from their sources in Tools/deepdive/<topic-id>.md.

Usage: set_deep_dive.py [TOPIC_ID ...]     (no args = every .md in Tools/deepdive)

Source format (deliberately tiny, nothing else is understood):

    ## Section title
    A paragraph of prose. Inline `code` and **bold** only.

    Another paragraph (blank line between paragraphs).

    ```cs
    // C# code, highlighted in the app
    ```

    ```fig
    plain monospace text: traces, tables, array pictures
    ```

    - a bullet (one line each)
    - another bullet

The topic file is rewritten with only `lesson.deepDive` changed.
"""
import glob
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTENT = os.path.join(ROOT, "Interviewer", "Resources", "Content")
SOURCES = os.path.join(ROOT, "Tools", "deepdive")


def parse(text, name):
    sections, blocks, para, bullets = [], None, [], []

    def flush():
        nonlocal para, bullets
        if para:
            joined = " ".join(para)
            if blocks and "text" in blocks[-1]:
                blocks[-1]["text"] += "\n\n" + joined
            else:
                blocks.append({"text": joined})
            para = []
        if bullets:
            blocks.append({"bullets": bullets})
            bullets = []

    lines = text.split("\n")
    i = 0
    while i < len(lines):
        line = lines[i]
        if line.startswith("## "):
            if blocks is not None:
                flush()
            blocks = []
            sections.append({"title": line[3:].strip(), "blocks": blocks})
        elif blocks is None:
            if line.strip():
                sys.exit(f"{name}: line {i + 1}: text before the first '## ' heading")
        elif line.startswith("```"):
            kind = {"cs": "code", "fig": "figure"}.get(line[3:].strip())
            if kind is None:
                sys.exit(f"{name}: line {i + 1}: fence must be ```cs or ```fig")
            flush()
            body = []
            i += 1
            while i < len(lines) and lines[i].rstrip() != "```":
                body.append(lines[i].rstrip())
                i += 1
            if i == len(lines):
                sys.exit(f"{name}: unterminated fence")
            while body and not body[-1]:
                body.pop()
            blocks.append({kind: "\n".join(body)})
        elif line.startswith("- "):
            if para:
                flush()
            bullets.append(line[2:].strip())
        elif not line.strip():
            flush()
        else:
            if bullets:
                flush()
            para.append(line.strip())
        i += 1
    if blocks is not None:
        flush()
    return sections


def install(topic_id):
    src = os.path.join(SOURCES, topic_id + ".md")
    path = os.path.join(CONTENT, topic_id + ".json")
    with open(src, encoding="utf-8") as f:
        sections = parse(f.read(), topic_id + ".md")
    with open(path, encoding="utf-8") as f:
        topic = json.load(f)
    lesson = topic["lesson"]
    lesson.pop("deepDive", None)
    rebuilt = {}
    for k, v in lesson.items():  # keep deepDive right after `idea` (display order)
        rebuilt[k] = v
        if k == "idea":
            rebuilt["deepDive"] = sections
    topic["lesson"] = rebuilt
    with open(path, "w", encoding="utf-8") as f:
        json.dump(topic, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print(f"{topic_id}: deepDive set ({len(sections)} sections)")


def main():
    ids = sys.argv[1:] or sorted(
        os.path.basename(p)[:-3] for p in glob.glob(os.path.join(SOURCES, "*.md")))
    for topic_id in ids:
        install(topic_id)


if __name__ == "__main__":
    main()
