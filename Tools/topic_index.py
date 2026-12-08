#!/usr/bin/env python3
"""Print what every topic teaches: id, title, deep-dive section titles, problem titles.
Use it to find the lesson a reference should link to."""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTENT = os.path.join(ROOT, "Interviewer", "Resources", "Content")

with open(os.path.join(CONTENT, "tracks.json"), encoding="utf-8") as f:
    tracks = json.load(f)["tracks"]
for track in tracks:
    print(f"\n## {track['title']}")
    for tid in track["topics"]:
        with open(os.path.join(CONTENT, tid + ".json"), encoding="utf-8") as f:
            t = json.load(f)
        print(f"\n{tid}  =  {t['title']}")
        print("  teaches: " + "; ".join(s["title"] for s in t["lesson"].get("deepDive", [])))
        if t["problems"]:
            print("  worked problems: " + "; ".join(p["title"] for p in t["problems"]))
