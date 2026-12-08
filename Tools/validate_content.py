#!/usr/bin/env python3
"""Validate topic content files. Usage: validate_content.py [files...] (default: all)."""
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTENT = os.path.join(ROOT, "Interviewer", "Resources", "Content")

KINDS = {"choice", "multi", "cloze", "order", "bugline"}
SKILLS = {"recognize", "complexity", "implement", "debug", "trace", "concept"}
LESSON_STR = ["idea", "template", "walkthrough", "time", "space", "complexityWhy"]
LESSON_LIST = ["whenToUse", "notWhen", "templateNotes", "pitfalls", "csharpTips"]
BANNED = [
    "all of the above", "none of the above", "both of the above", "both a and b",
    "a and b", "neither of the above", "all of these", "none of these",
]
# topics with a relaxed shape (no code template mix): id -> expected question count
RELAXED = {"interview-craft": 15, "csharp-basics": 12}
# Concept-led topics: 30 questions and 4 worked examples as usual, but a looser mix
# (see "Foundation and design topics" in the guide).
CONCEPT_TOPICS = {"big-o", "memory-model", "oop-solid", "design-patterns",
                  "concurrency", "ood-round"}
SOFT_WIDTH, HARD_WIDTH = 50, 60
PLACEHOLDER = re.compile(r"\[\[(\d+)\]\]")
LINK = re.compile(r"\{\{([a-z0-9-]+)(\|[^{}]*)?\}\}")
NOT_TOPICS = {"tracks.json", "plan.json", "practice.json"}
TOPIC_IDS = {os.path.basename(p)[:-5] for p in glob.glob(os.path.join(CONTENT, "*.json"))
             if os.path.basename(p) not in NOT_TOPICS}
CURRENT = {"id": None}


class Report:
    def __init__(self, name):
        self.name = name
        self.errors = []
        self.warnings = []

    def err(self, where, msg):
        self.errors.append(f"  ERROR {where}: {msg}")

    def warn(self, where, msg):
        self.warnings.append(f"  warn  {where}: {msg}")


def is_str(v):
    return isinstance(v, str) and v.strip() != ""


def check_code(rep, where, code, allow_placeholders=False):
    if not is_str(code):
        rep.err(where, "code missing or empty")
        return []
    if "\t" in code:
        rep.err(where, "code contains a tab")
    if "```" in code:
        rep.err(where, "code contains a markdown fence")
    lines = code.split("\n")
    for i, line in enumerate(lines, 1):
        shown = PLACEHOLDER.sub("________", line)
        if len(shown) > HARD_WIDTH:
            rep.err(where, f"code line {i} is {len(shown)} chars (max {HARD_WIDTH})")
        elif len(shown) > SOFT_WIDTH:
            rep.warn(where, f"code line {i} is {len(shown)} chars (aim <= {SOFT_WIDTH})")
        if line != line.rstrip():
            rep.warn(where, f"code line {i} has trailing whitespace")
    if not allow_placeholders and PLACEHOLDER.search(code):
        rep.err(where, "placeholder [[n]] outside a cloze question")
    return lines


def balanced(code):
    # crude: ignore string/char literal contents
    stripped = re.sub(r'"(\\.|[^"\\])*"', '""', code)
    stripped = re.sub(r"'(\\.|[^'\\])'", "''", stripped)
    return all(stripped.count(a) == stripped.count(b) for a, b in ("{}", "()", "[]"))


def check_prose(rep, where, text, min_len=1):
    if not is_str(text):
        rep.err(where, "missing or empty")
        return
    if len(text) < min_len:
        rep.err(where, f"too short ({len(text)} chars, need {min_len})")
    if "```" in text:
        rep.err(where, "fenced code block in prose")
    for para in text.split("\n"):
        if re.match(r"\s*(#{1,6} |[-*] |\d+\. )", para):
            rep.warn(where, "looks like a markdown heading/list (not rendered)")
            break
    if text.count("`") % 2:
        rep.err(where, "unbalanced backticks")
    if text.count("**") % 2:
        rep.err(where, "unbalanced ** bold markers")
    # Lesson links: {{topic-id}} or {{topic-id|label}}, outside inline code.
    outside = "".join(text.split("`")[0::2])
    links = LINK.findall(outside)
    if outside.count("{{") != len(links) or outside.count("}}") != len(links):
        rep.err(where, "malformed {{topic-id}} lesson link")
    for tid, label in links:
        if tid not in TOPIC_IDS:
            rep.err(where, f"lesson link to unknown topic {tid!r}")
        elif tid == CURRENT["id"]:
            rep.err(where, f"lesson link to its own topic {tid!r}")
        if label.startswith("|") and not label[1:].strip():
            rep.err(where, "lesson link with an empty label")


def check_options(rep, where, opts, lo, hi, code_opts=False):
    if not isinstance(opts, list) or not all(is_str(o) for o in opts):
        rep.err(where, "options must be a list of non-empty strings")
        return False
    if not lo <= len(opts) <= hi:
        rep.err(where, f"{len(opts)} options (need {lo}-{hi})")
    if len(set(o.strip() for o in opts)) != len(opts):
        rep.err(where, "duplicate options")
    for o in opts:
        low = o.lower()
        for b in BANNED:
            if b in low and not code_opts:
                rep.err(where, f"banned phrase in option: '{b}'")
        if re.match(r"^\(?[a-eA-E][).:]\s", o) and not code_opts:
            rep.err(where, f"option starts with a letter label: {o[:20]!r}")
    if code_opts:
        for i, o in enumerate(opts):
            lines = check_code(rep, f"{where} option {i}", o)
            if len(lines) > 9:
                rep.warn(where, f"code option {i} has {len(lines)} lines (aim <= 8)")
    return True


def check_question(rep, q, expected, seen_ids, cards=0):
    qid = q.get("id", f"<question {expected}>")
    w = qid
    if qid != expected:
        rep.err(w, f"id should be {expected}")
    if qid in seen_ids:
        rep.err(w, "duplicate id")
    seen_ids.add(qid)

    kind, skill, diff = q.get("kind"), q.get("skill"), q.get("difficulty")
    if kind not in KINDS:
        rep.err(w, f"bad kind {kind!r}")
        return
    if skill not in SKILLS:
        rep.err(w, f"bad skill {skill!r}")
    if diff not in (1, 2, 3):
        rep.err(w, f"difficulty must be 1, 2 or 3 (got {diff!r})")
    check_prose(rep, f"{w} prompt", q.get("prompt"), 15)
    check_prose(rep, f"{w} explanation", q.get("explanation"), 80)

    allowed = {"id", "kind", "skill", "difficulty", "prompt", "code", "explanation", "after", "uses", "deskPractice"}
    if "deskPractice" in q:
        practice = q["deskPractice"]
        if not isinstance(practice, dict) or set(practice) != {"problemID", "prompt"}:
            rep.err(w, "deskPractice must include problemID and prompt")
        elif not all(isinstance(v, str) and v.strip() for v in practice.values()):
            rep.err(w, "deskPractice problemID and prompt must be non-empty strings")
    if "uses" in q:
        u = q["uses"]
        if u not in TOPIC_IDS:
            rep.err(w, f"uses names an unknown topic {u!r}")
        elif u == CURRENT["id"]:
            rep.err(w, "uses must name another topic; leave it out when the answer is this lesson's own technique")
    if "after" in q:
        a = q["after"]
        if not isinstance(a, int) or isinstance(a, bool) or not 0 <= a < cards:
            rep.err(w, f"after must be a lesson card index 0..{cards - 1} (got {a!r})")
    if kind == "choice":
        allowed |= {"options", "answer", "optionsAreCode"}
        code_opts = q.get("optionsAreCode") is True
        if check_options(rep, w, q.get("options"), 3 if code_opts else 4, 5, code_opts):
            a = q.get("answer")
            if not isinstance(a, int) or isinstance(a, bool) or not 0 <= a < len(q["options"]):
                rep.err(w, f"answer index {a!r} out of range")
        if "code" in q:
            check_code(rep, w, q["code"])
    elif kind == "multi":
        allowed |= {"options", "answers", "optionsAreCode"}
        if check_options(rep, w, q.get("options"), 4, 6, q.get("optionsAreCode") is True):
            a = q.get("answers")
            ok = (isinstance(a, list) and a and len(set(a)) == len(a)
                  and all(isinstance(i, int) and 0 <= i < len(q["options"]) for i in a))
            if not ok:
                rep.err(w, f"answers {a!r} invalid")
        if "select all" not in str(q.get("prompt", "")).lower():
            rep.err(w, "multi prompt must contain 'Select all that apply'")
        if "code" in q:
            check_code(rep, w, q["code"])
    elif kind == "cloze":
        allowed |= {"blanks"}
        code = q.get("code")
        check_code(rep, w, code, allow_placeholders=True)
        blanks = q.get("blanks")
        if not isinstance(blanks, list) or not 1 <= len(blanks) <= 3:
            rep.err(w, "blanks must be a list of 1-3 entries")
            return
        found = [int(n) for n in PLACEHOLDER.findall(code or "")]
        if found != list(range(1, len(blanks) + 1)):
            rep.err(w, f"placeholders {found} must be [[1]]..[[{len(blanks)}]] once each, in order")
        filled = code or ""
        for i, b in enumerate(blanks, 1):
            bw = f"{w} blank {i}"
            if not isinstance(b, dict):
                rep.err(bw, "blank must be an object")
                continue
            if check_options(rep, bw, b.get("options"), 3, 4, False):
                a = b.get("answer")
                if not isinstance(a, int) or not 0 <= a < len(b["options"]):
                    rep.err(bw, f"answer index {a!r} out of range")
                else:
                    filled = filled.replace(f"[[{i}]]", b["options"][a])
                for o in b["options"]:
                    if len(o) > 30:
                        rep.err(bw, f"option too long ({len(o)} chars): {o!r}")
                    if "\n" in o:
                        rep.err(bw, "option contains a newline")
        if not balanced(filled):
            rep.warn(w, "brackets unbalanced after filling the correct answers")
    elif kind == "order":
        allowed |= {"lines"}
        lines = q.get("lines")
        if not isinstance(lines, list) or not all(is_str(l) for l in lines):
            rep.err(w, "lines must be a list of non-empty strings")
        else:
            if not 4 <= len(lines) <= 7:
                rep.err(w, f"{len(lines)} lines (need 4-7)")
            if len(set(lines)) < 3:
                rep.err(w, "lines are nearly all identical")
            check_code(rep, w, "\n".join(lines))
            if any("\n" in l for l in lines):
                rep.err(w, "a line contains a newline")
        if "code" in q:
            check_code(rep, w, q["code"])
    elif kind == "bugline":
        allowed |= {"bugLine", "fix"}
        lines = check_code(rep, w, q.get("code"))
        if lines:
            if not 6 <= len(lines) <= 14:
                rep.err(w, f"{len(lines)} code lines (need 6-14)")
            if any(l.strip() == "" for l in lines):
                rep.err(w, "blank line in bugline code")
            if any(l.strip().startswith("//") for l in lines):
                rep.err(w, "comment-only line in bugline code")
            bl = q.get("bugLine")
            if not isinstance(bl, int) or not 1 <= bl <= len(lines):
                rep.err(w, f"bugLine {bl!r} out of range 1..{len(lines)}")
            elif not is_str(q.get("fix")):
                rep.err(w, "fix missing")
            elif q["fix"].strip() == lines[bl - 1].strip():
                rep.err(w, "fix is identical to the buggy line")
            elif len(q["fix"]) > HARD_WIDTH:
                rep.err(w, "fix line too long")
    extra = set(q) - allowed
    if extra:
        rep.err(w, f"unexpected fields: {sorted(extra)}")


FIG_SOFT, FIG_HARD = 40, 46
BLOCK_KEYS = {"text", "code", "figure", "bullets"}


def is_check_id(qid):
    tail = str(qid).rsplit("-", 1)[-1]
    return tail[:1] == "c" and tail[1:].isdigit()


def check_figure(rep, where, v):
    """Plain monospace text shown unwrapped: traces, tables, pictures."""
    if not is_str(v):
        rep.err(where, "figure empty")
        return False
    if "\t" in v or "`" in v or "**" in v:
        rep.err(where, "figure is plain monospace text: no tabs, backticks or **")
    for i, line in enumerate(v.split("\n"), 1):
        if len(line) > FIG_HARD:
            rep.err(where, f"figure line {i} is {len(line)} chars (max {FIG_HARD})")
        elif len(line) > FIG_SOFT:
            rep.warn(where, f"figure line {i} is {len(line)} chars (aim <= {FIG_SOFT})")
        if line != line.rstrip():
            rep.warn(where, f"figure line {i} has trailing whitespace")
    return True


def check_deep_dive(rep, dd):
    """Optional from-scratch explanation: sections of text/code/figure/bullets blocks."""
    if dd is None:
        return
    if not isinstance(dd, list) or not 4 <= len(dd) <= 12:
        rep.err("lesson.deepDive", "must be a list of 4-12 sections")
        return
    total = 0
    for si, sec in enumerate(dd, 1):
        w = f"lesson.deepDive[{si}]"
        if not isinstance(sec, dict) or set(sec) != {"title", "blocks"}:
            rep.err(w, "section must be {title, blocks}")
            continue
        if not is_str(sec["title"]) or len(sec["title"]) > 48:
            rep.err(w, "title missing or longer than 48 chars")
        blocks = sec["blocks"]
        if not isinstance(blocks, list) or not 1 <= len(blocks) <= 10:
            rep.err(w, "needs 1-10 blocks")
            continue
        for bi, b in enumerate(blocks, 1):
            bw = f"{w} block {bi}"
            if not isinstance(b, dict) or len(b) != 1 or not set(b) <= BLOCK_KEYS:
                rep.err(bw, "block must have exactly one of text|code|figure|bullets")
                continue
            kind, v = next(iter(b.items()))
            if kind == "text":
                check_prose(rep, bw, v, 30)
                if is_str(v):
                    total += len(v)
                    longest = max(len(p) for p in v.split("\n\n"))
                    if longest > 650:
                        rep.warn(bw, f"a paragraph is {longest} chars (aim <= 500; split it)")
            elif kind == "code":
                lines = check_code(rep, bw, v)
                total += len(v) if is_str(v) else 0
                if len(lines) > 26:
                    rep.warn(bw, f"code block is {len(lines)} lines (aim <= 22)")
            elif kind == "figure":
                if check_figure(rep, bw, v):
                    total += len(v)
            else:
                if not isinstance(v, list) or len(v) < 2 or not all(is_str(x) for x in v):
                    rep.err(bw, "bullets must be a list of 2+ non-empty strings")
                else:
                    for i, x in enumerate(v):
                        check_prose(rep, f"{bw}[{i}]", x)
                        total += len(x)
    if total < 3500:
        rep.warn("lesson.deepDive", f"only {total} chars in total (aim 4500-9000)")


def check_topic(path):
    name = os.path.basename(path)
    rep = Report(name)
    try:
        with open(path, encoding="utf-8") as f:
            t = json.load(f)
    except (OSError, json.JSONDecodeError) as e:
        rep.err("file", f"cannot parse JSON: {e}")
        return rep, None

    CURRENT["id"] = name[:-5]
    tid = t.get("id")
    if tid != name[:-5]:
        rep.err("id", f"id {tid!r} must match file name")
        tid = name[:-5]
    relaxed = tid in RELAXED
    for k in ("title", "tagline"):
        if not is_str(t.get(k)):
            rep.err(k, "missing")

    lesson = t.get("lesson")
    if not isinstance(lesson, dict):
        rep.err("lesson", "missing")
        lesson = {}
    for k in LESSON_STR:
        if k == "template":
            lines = check_code(rep, "lesson.template", lesson.get(k))
            if lines and not relaxed and not 8 <= len(lines) <= 40:
                rep.warn("lesson.template", f"{len(lines)} lines (aim 12-30)")
            if lines and not balanced(lesson[k]):
                rep.warn("lesson.template", "brackets look unbalanced")
        elif k in ("time", "space"):
            if not is_str(lesson.get(k)):
                rep.err(f"lesson.{k}", "missing")
        else:
            check_prose(rep, f"lesson.{k}", lesson.get(k), 60)
    for k in LESSON_LIST:
        v = lesson.get(k)
        if not isinstance(v, list) or len(v) < 2 or not all(is_str(x) for x in v):
            rep.err(f"lesson.{k}", "must be a list of 2+ non-empty strings")
        else:
            for i, x in enumerate(v):
                check_prose(rep, f"lesson.{k}[{i}]", x)

    check_deep_dive(rep, lesson.get("deepDive"))
    if "walkthroughTrace" in lesson:
        check_figure(rep, "lesson.walkthroughTrace", lesson["walkthroughTrace"])

    problems = t.get("problems")
    want_p = 0 if relaxed else 4
    if not isinstance(problems, list) or (len(problems) != want_p and not relaxed):
        rep.err("problems", f"need exactly {want_p} problems")
        problems = problems if isinstance(problems, list) else []
    for i, p in enumerate(problems, 1):
        w = p.get("id", f"<problem #{i}>")
        if p.get("id") != f"{tid}-p{i}":
            rep.err(w, f"id should be {tid}-p{i}")
        if p.get("difficulty") not in ("Easy", "Medium", "Hard"):
            rep.err(w, "difficulty must be Easy | Medium | Hard")
        if not is_str(p.get("title")):
            rep.err(w, "title missing")
        check_prose(rep, f"{w} prompt", p.get("prompt"), 60)
        check_prose(rep, f"{w} insight", p.get("insight"), 40)
        check_prose(rep, f"{w} complexityWhy", p.get("complexityWhy"), 40)
        for k in ("time", "space"):
            if not is_str(p.get(k)):
                rep.err(w, f"{k} missing")
        if "trace" in p:
            check_figure(rep, f"{w} trace", p["trace"])
        lines = check_code(rep, w, p.get("code"))
        if len(lines) > 40:
            rep.warn(w, f"solution is {len(lines)} lines (aim <= 35)")
        if lines and not balanced(p["code"]):
            rep.warn(w, "brackets look unbalanced")

    all_questions = t.get("questions")
    want_q = RELAXED.get(tid, 30)
    if not isinstance(all_questions, list):
        rep.err("questions", "missing")
        all_questions = []
    # The base set (ids -qNN) follows the mix below. Card checks (ids -cNN) are short
    # comprehension questions tied to one lesson card; they come after the base set.
    questions = [q for q in all_questions if not (isinstance(q, dict) and is_check_id(q.get("id")))]
    checks = [q for q in all_questions if isinstance(q, dict) and is_check_id(q.get("id"))]
    if all_questions[:len(questions)] != questions:
        rep.err("questions", "card checks (-cNN) must come after the base questions")
    if len(questions) != want_q:
        rep.err("questions", f"{len(questions)} base questions (need exactly {want_q})")
    cards = len(lesson.get("deepDive") or []) + 4 + len(problems)
    seen = set()
    for i, q in enumerate(questions, 1):
        if isinstance(q, dict):
            check_question(rep, q, f"{tid}-q{i:02d}", seen, cards)
        else:
            rep.err(f"question #{i}", "not an object")
    for i, q in enumerate(checks, 1):
        check_question(rep, q, f"{tid}-c{i:02d}", seen, cards)
        if q.get("difficulty") not in (1, 2):
            rep.err(q.get("id", "check"), "a card check must be difficulty 1 or 2")
        if "after" not in q:
            rep.err(q.get("id", "check"), "a card check needs `after`")
    tagged = [q for q in questions + checks if isinstance(q, dict) and "after" in q]
    if tagged and len(tagged) != len(questions) + len(checks):
        rep.err("questions", f"only {len(tagged)} of {len(questions) + len(checks)} questions have `after`")
    elif tagged:
        per_card = {}
        for q in tagged:
            per_card[q["after"]] = per_card.get(q["after"], 0) + 1
        empty = [c for c in range(cards) if c not in per_card]
        if empty:
            rep.err("cards", f"lesson cards with no question tagged to them: {empty}")
        easiest = {}
        for q in tagged:
            if isinstance(q.get("difficulty"), int):
                easiest[q["after"]] = min(easiest.get(q["after"], 9), q["difficulty"])
        steep = sorted(c for c, d in easiest.items() if d >= 3)
        if steep:
            rep.err("cards", f"cards whose easiest question is difficulty 3 (add an easier check): {steep}")
        afters = [q["after"] for q in checks if isinstance(q.get("after"), int)]
        if afters != sorted(afters):
            rep.err("checks", "card checks must be listed in card order")
    else:
        rep.warn("questions", "questions are not tagged with lesson cards yet (`after`)")

    if not relaxed and questions:
        mix = {}
        for q in questions:
            if isinstance(q, dict):
                key = (q.get("kind"), q.get("skill"))
                mix[key] = mix.get(key, 0) + 1
        def n(kind, skill=None):
            return sum(c for (k, s), c in mix.items()
                       if k == kind and (skill is None or s == skill))
        if tid in CONCEPT_TOPICS:
            minimums = [
                ("choice/recognize", n("choice", "recognize"), 5),
                ("concept (choice or multi)", n("choice", "concept") + n("multi"), 5),
                ("cloze", n("cloze"), 4),
                ("order", n("order"), 2),
                ("bugline", n("bugline"), 3),
                ("choice/implement", n("choice", "implement"), 2),
                ("choice/trace", n("choice", "trace"), 2),
                ("multi", n("multi"), 1),
            ]
            for label, got, want in minimums:
                if got < want:
                    rep.err("mix", f"{label}: {got} (need at least {want})")
            wants = []
        else:
          wants = [
            ("choice/recognize", n("choice", "recognize"), 6),
            ("choice/complexity", n("choice", "complexity"), 6),
            ("cloze", n("cloze"), 5),
            ("order", n("order"), 3),
            ("bugline", n("bugline"), 3),
            ("choice/implement", n("choice", "implement"), 3),
            ("choice/trace", n("choice", "trace"), 2),
            ("multi", n("multi"), 1),
          ]
        for label, got, want in wants:
            if label == "multi":
                if got < 1:
                    rep.err("mix", "need at least 1 multi question")
            elif abs(got - want) > 1:
                rep.err("mix", f"{label}: {got} (want {want})")
            elif got != want:
                rep.warn("mix", f"{label}: {got} (want {want})")
        diffs = [q.get("difficulty") for q in questions if isinstance(q, dict)]
        d1, d3 = diffs.count(1), diffs.count(3)
        if d1 < 5:
            rep.err("mix", f"only {d1} difficulty-1 questions (need >= 5, aim 7)")
        if d3 < 8:
            rep.err("mix", f"only {d3} difficulty-3 questions (need >= 8, aim 11)")
        answers = [q["answer"] for q in questions
                   if isinstance(q, dict) and q.get("kind") == "choice"
                   and isinstance(q.get("answer"), int)]
        if answers and max(answers.count(i) for i in set(answers)) > 0.6 * len(answers):
            rep.warn("mix", "correct option is at the same index in most choice questions")
    return rep, t


PRACTICE_KEYS = {"id", "title", "difficulty", "source", "prompt", "insight", "code", "time",
                 "space", "complexityWhy", "trace"}


def check_practice(path):
    """Content/practice.json: extra Write-drill problems, {topic-id: [problem, ...]}."""
    rep = Report("practice.json")
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, json.JSONDecodeError) as e:
        rep.err("file", f"cannot parse JSON: {e}")
        return rep, 0
    count = 0
    titles = {}
    for tid in TOPIC_IDS:
        with open(os.path.join(CONTENT, tid + ".json"), encoding="utf-8") as f:
            titles[tid] = {p.get("title", "").lower() for p in json.load(f).get("problems", [])}
    seen = set()
    for tid, problems in data.items():
        CURRENT["id"] = tid
        if tid not in TOPIC_IDS:
            rep.err(tid, "unknown topic")
            continue
        if not isinstance(problems, list) or not problems:
            rep.err(tid, "needs a non-empty list of problems")
            continue
        for i, p in enumerate(problems, 1):
            where = f"{tid}[{i}]"
            if not isinstance(p, dict):
                rep.err(where, "not an object")
                continue
            count += 1
            pid = p.get("id")
            if pid != f"{tid}-x{i:02d}":
                rep.err(where, f"id {pid!r} should be {tid}-x{i:02d}")
            if pid in seen:
                rep.err(where, f"duplicate id {pid}")
            seen.add(pid)
            extra = set(p) - PRACTICE_KEYS
            if extra:
                rep.err(where, f"unknown keys {sorted(extra)}")
            for k in ("title", "source", "time", "space"):
                if not is_str(p.get(k)):
                    rep.err(where, f"{k} missing")
            if p.get("difficulty") not in ("Easy", "Medium", "Hard"):
                rep.err(where, "difficulty must be Easy, Medium or Hard")
            if str(p.get("title", "")).lower() in titles[tid]:
                rep.err(where, f"repeats a worked problem of the lesson: {p.get('title')}")
            for k in ("prompt", "insight", "complexityWhy"):
                check_prose(rep, f"{where}.{k}", p.get(k), min_len=20)
            lines = check_code(rep, f"{where}.code", p.get("code"))
            if lines and not balanced(p["code"]):
                rep.err(f"{where}.code", "unbalanced brackets")
            if "trace" in p:
                check_figure(rep, f"{where}.trace", p["trace"])
    return rep, count


def main():
    args = sys.argv[1:]
    paths = args or sorted(
        p for p in glob.glob(os.path.join(CONTENT, "*.json"))
        if os.path.basename(p) not in NOT_TOPICS)
    if not paths:
        print("no content files found")
        return 1
    total_err = 0
    all_ids = set()
    for path in paths:
        rep, topic = check_topic(path)
        nq = len(topic.get("questions", [])) if topic else 0
        print(f"{rep.name}: {nq} questions, {len(rep.errors)} errors, "
              f"{len(rep.warnings)} warnings")
        for line in rep.errors + rep.warnings:
            print(line)
        total_err += len(rep.errors)
        if topic:
            for q in topic.get("questions", []):
                if isinstance(q, dict) and q.get("id") in all_ids:
                    print(f"  ERROR duplicate question id across files: {q['id']}")
                    total_err += 1
                all_ids.add(q.get("id") if isinstance(q, dict) else None)

    tracks_path = os.path.join(CONTENT, "tracks.json")
    if not args and os.path.exists(tracks_path):
        with open(tracks_path, encoding="utf-8") as f:
            tracks = json.load(f)
        listed = [tid for tr in tracks["tracks"] for tid in tr["topics"]]
        have = {os.path.basename(p)[:-5] for p in paths}
        for tid in listed:
            if tid not in have:
                print(f"  ERROR tracks.json lists missing topic file: {tid}")
                total_err += 1
        for tid in sorted(have - set(listed)):
            print(f"  ERROR topic file not listed in tracks.json: {tid}")
            total_err += 1
    plan_path = os.path.join(CONTENT, "plan.json")
    if not args and os.path.exists(plan_path):
        with open(plan_path, encoding="utf-8") as f:
            plan = json.load(f)
        ids = [e.get("id") for e in plan.get("order", [])]
        have = {os.path.basename(p)[:-5] for p in paths}
        if sorted(ids) != sorted(have):
            print(f"  ERROR plan.json order must list every topic once: missing "
                  f"{sorted(have - set(ids))}, unknown {sorted(set(ids) - have)}, "
                  f"{len(ids) - len(set(ids))} repeated")
            total_err += 1
        for e in plan.get("order", []):
            if e.get("tier") not in (1, 2, 3) or not is_str(e.get("why")):
                print(f"  ERROR plan.json entry {e.get('id')}: needs tier 1-3 and a reason")
                total_err += 1
    practice_path = os.path.join(CONTENT, "practice.json")
    if not args and os.path.exists(practice_path):
        rep, count = check_practice(practice_path)
        print(f"practice.json: {count} problems, {len(rep.errors)} errors, "
              f"{len(rep.warnings)} warnings")
        for line in rep.errors + rep.warnings:
            print(line)
        total_err += len(rep.errors)
    print(f"\n{len(paths)} file(s), {total_err} errors")
    return 1 if total_err else 0


if __name__ == "__main__":
    sys.exit(main())
