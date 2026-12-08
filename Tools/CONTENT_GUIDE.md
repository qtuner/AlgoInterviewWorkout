# Content authoring guide

Each topic is one JSON file: `Interviewer/Resources/Content/<topic-id>.json`.
Track membership and ordering live in `Interviewer/Resources/Content/tracks.json`.
Adding a topic = add the file + add its id to a track.

Validate with `python3 Tools/validate_content.py [files...]` (no args = all topics).
A file is done only when the validator prints `0 errors` for it.

Other tools: `Tools/blind_export.py` writes answer-free copies for an independent
solver, `Tools/blind_diff.py` compares their answers with the keys, and
`Tools/patch_question.py` applies a one-off edit to a single question.

## Audience

An experienced engineer preparing for a big-tech coding loop. They will write **C#** in
the interview and may be out of practice at writing code by hand, so the content must
rebuild fluency: precise code, precise reasoning about boundaries, and being able to
produce the pattern from memory. They study on an
iPhone in 2-minute bursts, so everything must read well on a narrow screen and be
answerable by tapping. They asked for **hard** questions and explanations that teach.

## Rules for every string

- All code is **C#** (modern .NET: `List<T>`, `Dictionary<K,V>`, `HashSet<T>`, `Queue<T>`,
  `Stack<T>`, `PriorityQueue<TElement,TPriority>`, `Array.Sort`, tuples, `Math.Max`).
- Code lines **<= 50 characters** (hard limit 60). 4-space indent, opening brace on the
  same line (K&R style; saves vertical space on a phone). Short names are fine
  (`l`, `r`, `res`). No tabs. Break long statements across lines.
- Shared type conventions (use without redefining):
  `class TreeNode { public int val; public TreeNode left, right; }`
  `class ListNode { public int val; public ListNode next; }`
  Graphs: `List<int>[] g` (adjacency list, nodes `0..n-1`) unless the problem needs otherwise.
  Grids: `int[][] grid` or `char[][] grid`, `rows = grid.Length`, `cols = grid[0].Length`.
- Prose fields support only inline `` `code` `` and `**bold**`. Paragraph break = `\n\n`.
  No headings, bullets, tables, links or fenced code inside strings (use array fields).
- Write original text and code. Do not copy from LeetCode, prep sites or anywhere else.
  Describe problems in your own words (naming the classic is fine: "Two Sum II").
- Code must be correct. The .NET SDK is now installed (`dotnet run file.cs`): compile and
  test every snippet, including edge cases (empty, one element, duplicates, all equal).
  Where that is impractical, trace it by hand on a small input.
  Only use .NET APIs you are certain exist with that exact signature.
- Options are **shuffled by the app**. Never write "A", "B", "all of the above",
  "none of the above", "both of these", or refer to option positions.
- Exactly one option may be defensibly correct in a `choice` question. Distractors must
  be plausible mistakes a real candidate makes (off-by-one, wrong structure, wrong
  bound), never jokes. Keep options similar in length so the long one isn't a giveaway.
- Every `explanation` says why the right answer is right **and** why the most tempting
  wrong answers are wrong. 2-6 sentences. It is shown immediately after answering, so
  it must stand alone (do not say "as above" or refer to option order).

## Topic file shape

```json
{
  "id": "sliding-window-fixed",
  "title": "Sliding Window (Fixed Size)",
  "tagline": "One sentence: what it does and the cost it buys you.",
  "lesson": {
    "idea": "2-4 short paragraphs. The core insight and the invariant, in plain words.",
    "whenToUse": ["4-6 recognition signals in a problem statement"],
    "notWhen": ["2-4 look-alikes: 'If ..., use <other algorithm> because ...'"],
    "template": "C# template code, 12-30 lines",
    "templateNotes": ["3-6 notes on the key lines / invariants / what to customise"],
    "walkthrough": "Trace the template on one tiny concrete input, step by step.",
    "time": "O(n)",
    "space": "O(1)",
    "complexityWhy": "Why those bounds hold, and what changes them.",
    "pitfalls": ["3-6 classic bugs"],
    "csharpTips": ["2-4 C#-specific API tips relevant to this pattern"]
  },
  "problems": [
    {
      "id": "sliding-window-fixed-p1",
      "title": "Max sum of k consecutive elements",
      "difficulty": "Easy",
      "prompt": "Problem statement in your own words, with a small example.",
      "insight": "Why this pattern fits and the key trick.",
      "code": "Full C# solution (a method), <= 35 lines",
      "time": "O(n)",
      "space": "O(1)",
      "complexityWhy": "Derivation for THIS problem, naming what n/k/etc. are."
    }
  ],
  "questions": [ ... ]
}
```

- The template is the thing the learner must be able to reproduce from memory (the app
  has a line-by-line recall drill over it), so make it canonical, minimal and complete:
  a real method with real types, not pseudo-code.
- `problems`: exactly **4** per topic, ids `<topic-id>-p1..p4`, ordered easy to hard,
  at least 2 Medium or harder, each a different variation of the pattern.
  `difficulty` is `"Easy" | "Medium" | "Hard"`.

## Questions

Exactly **30** per topic, ids `<topic-id>-q01` .. `-q30`.

Common fields: `id`, `kind`, `skill`, `difficulty` (1 easy, 2 medium, 3 hard),
`prompt`, optional `code`, `explanation`.
Difficulty spread: about **7 at 1, 12 at 2, 11 at 3**. Level 1 is a warm-up for someone
rusty (read this code, complete the obvious line, basic recognition) but still not
trivia. Level 3 should make a strong candidate stop and think.

`skill` is what is being tested (drives the gap analysis):

| skill | meaning |
|---|---|
| `recognize` | Given a problem statement, which algorithm/approach fits (or why this one does not). |
| `complexity` | Time/space of the algorithm or of a specific problem's solution. |
| `implement` | Getting the code right: completion, ordering, choosing the right solution. |
| `debug` | Finding a bug. |
| `trace` | Predicting what code returns / the state after k steps. |
| `concept` | Invariants, why it works, trade-offs, edge cases. |

### Required mix per topic (30)

| count | kind | skill | notes |
|---|---|---|---|
| 6 | `choice` | `recognize` | A problem statement; options are algorithm names/approaches. In at least 2 of the 6 the correct answer is a **different** algorithm (a look-alike trap); say why in the explanation. |
| 6 | `choice` | `complexity` | At least 4 about a **specific problem's** solution (not the bare template): space, worst-case inputs, hidden factors, what dominates. |
| 5 | `cloze` | `implement` | Code completion with 1-3 blanks. |
| 3 | `order` | `implement` | Arrange lines. |
| 3 | `bugline` | `debug` | Tap the buggy line. |
| 3 | `choice` | `implement` | "Select the correct solution": `optionsAreCode: true`, 3-4 short snippets differing in subtle ways. |
| 2 | `choice` | `trace` | What does this return / what is the state after iteration k. |
| 2 | `multi` or `choice` | `concept` | At least one `multi`. |

For the C# fluency topics the same mix applies: `recognize` = "which collection / API
fits this need", `complexity` = cost of operations (e.g. `List.Insert(0, x)`, string
concatenation in a loop, `PriorityQueue.Enqueue`, `Array.Sort`).

### kind: `choice`

```json
{
  "id": "binary-search-q07", "kind": "choice", "skill": "complexity", "difficulty": 3,
  "prompt": "You binary search the answer `k` in `[1, max(piles)]` and each feasibility check scans all `n` piles. Total time?",
  "options": ["O(n log max(piles))", "O(n log n)", "O(log n)", "O(n * max(piles))"],
  "answer": 0,
  "explanation": "The search space is the **value range**, not the array, so there are log(max) iterations, each costing O(n). O(n log n) is the trap: nothing is sorted and the halving is over values, not indices."
}
```

- 4 options (5 allowed). `answer` is the 0-based index of the single correct option.
- `"optionsAreCode": true` renders options as code blocks; keep each <= 8 lines.
- `code` (optional) is shown under the prompt.
- Vary the position of the correct option in the file (don't always use 0).

### kind: `multi`

Same as `choice` but `"answers": [0, 2]` (1 or more correct; 4-6 options).
The prompt must contain "Select all that apply".

### kind: `cloze`

```json
{
  "id": "binary-search-q13", "kind": "cloze", "skill": "implement", "difficulty": 2,
  "prompt": "Complete the search for the first index whose value is >= target.",
  "code": "int l = 0, r = a.Length - 1, ans = a.Length;\nwhile ([[1]]) {\n    int m = l + (r - l) / 2;\n    if (a[m] >= target) {\n        ans = m;\n        [[2]];\n    } else {\n        l = m + 1;\n    }\n}\nreturn ans;",
  "blanks": [
    { "options": ["l <= r", "l < r", "l + 1 < r"], "answer": 0 },
    { "options": ["r = m - 1", "r = m", "l = m + 1"], "answer": 0 }
  ],
  "explanation": "..."
}
```

- Placeholders `[[1]]`, `[[2]]`, ... appear exactly once each, numbered in reading order.
- `blanks[i]` is for `[[i+1]]`; 3-4 short options each (<= 28 chars), exactly one correct
  **given the rest of the code** (no other option may also yield a correct program;
  beware pairs like `l <= r` / `l < r` that both work with some templates).
- Blank the lines that matter (loop condition, pointer move, state update, base case).

### kind: `order`

```json
{
  "id": "bfs-tree-q20", "kind": "order", "skill": "implement", "difficulty": 2,
  "prompt": "Arrange the body of the level-order loop that collects one level into `level`.",
  "lines": [
    "int n = q.Count;",
    "for (int i = 0; i < n; i++) {",
    "    var node = q.Dequeue();",
    "    level.Add(node.val);",
    "    if (node.left != null) q.Enqueue(node.left);",
    "}"
  ],
  "explanation": "..."
}
```

- `lines` is the **correct order**, 4-7 lines; the app shuffles them. Keep indentation.
- The order must be **unique**: no two different lines may be swappable while keeping
  the code correct. If two statements commute, put them on one line or choose different
  code. Check every adjacent pair, and check that no line can move into or out of a
  block and still give a working program.
- The app grades by line text with indentation ignored, so identical lines, and closing
  braces that differ only in depth, are interchangeable and need no special care.

### kind: `bugline`

```json
{
  "id": "prefix-sum-q24", "kind": "bugline", "skill": "debug", "difficulty": 2,
  "prompt": "This should return the sum of a[i..j] inclusive. Tap the buggy line.",
  "code": "int[] pre = new int[a.Length + 1];\nfor (int k = 0; k < a.Length; k++) {\n    pre[k + 1] = pre[k] + a[k];\n}\nint lo = pre[i];\nreturn pre[j] - lo;",
  "bugLine": 6,
  "fix": "return pre[j + 1] - lo;",
  "explanation": "..."
}
```

- 6-14 lines, exactly **one** wrong line; `bugLine` is its 1-based line number; `fix` is
  the corrected line. Every other line must be correct, and the bug must be real and
  subtle (boundary, wrong update, missing visited mark, wrong order, wrong comparison).
- No blank lines and no comment-only lines in `code`. The prompt must state what the
  code is supposed to do, precisely enough that the bug is unambiguous.

## Quality bar

- Hard means it needs thought, not that it is obscure. Favour the mistakes people make
  under interview pressure and the decision "which pattern, and why not its neighbour".
- Complexity questions should include problem-level analysis: hidden factors (substring
  and hashing cost, the sort dominating, recursion stack depth, output size), amortised
  arguments (each element pushed/popped once), and worst-case inputs.
- No near-duplicates. Vary scenarios, data shapes and what is being asked.
- Trace questions use small inputs that can be done in the head on a phone.
- Before finishing, re-read every question as a test taker: is exactly one answer
  right? Is the `answer` index / `bugLine` / blank answer pointing at it?

## Lesson deep dive (`lesson.deepDive`)

The eleven lesson fields above are a dense reference written for someone who already
half-knows the pattern. Feedback from the learner: that is **not enough** for topics they
never learned properly ("I'm not familiar with priority queue, heap", "I had to ask
Claude additional questions about dynamic programming"). The deep dive is the missing
from-scratch explanation. In the app it appears right after "The idea" under the heading
"Step by step".

Sources live in `Tools/deepdive/<topic-id>.md`; `python3 Tools/set_deep_dive.py <topic-id>`
converts one into `lesson.deepDive` in the topic file (never hand-edit that JSON). Then run
the validator. `Tools/deepdive/heap.md` is the reference example: read it before writing.

Source format (nothing else is understood):

- `## Title` starts a section (title <= 48 chars, plain words: "What a heap looks like").
- Paragraphs of prose separated by blank lines. Inline `` `code` `` and `**bold**` only.
  Lines may be hard-wrapped; they are joined with spaces.
- ```` ```cs ```` fenced block: C# code, same rules as all other code (<= 50 chars a line).
- ```` ```fig ```` fenced block: plain monospace text for traces, tables, array and tree
  pictures. Shown without highlighting and never wrapped, so keep lines **<= 40 chars**
  (hard limit 46). No backticks, no `**`, no tabs.
- Lines starting with `- ` are bullets, one line each.

What a deep dive must do:

- Assume the reader has **never seen** the technique, or forgot it completely. Define every
  term the first time it appears (root, sift, in-degree, prefix, state, recurrence...).
  They are an experienced engineer, so do not explain what a loop or an array is.
- Build up in this order, adapting titles to the topic: the problem it solves and why the
  obvious approach is too slow -> what the structure/technique is, with a picture -> how it
  works mechanically, traced on a tiny input in a `fig` block -> the C# types and calls
  needed, with a small runnable-looking snippet and what each call returns -> the main
  problem patterns built on it, each with its own small trace -> how to recognise it and
  what it gets confused with -> costs, each with a one-line reason.
- Explain **why**, not only what. "Sweep backwards" is a rule; "sweep backwards because the
  cell you read must not already include this item" is an explanation.
- Prefer one concrete small example carried through a trace over abstract description.
  Show the state after every step, like the heap example does.
- Complement the existing lesson; do not paste from it. A different example than the
  lesson's walkthrough is better. It must not contradict the lesson, template or problems.
- Short paragraphs (<= 500 chars). 6-12 sections. Aim for 4,500-9,000 characters in total; going over is fine when the questions or problems need the material.
- Plain direct language. No filler, no "simply", no "as we all know".
- **Every trace, table and number must be verified by running code**, not by eye: port the
  snippet to Python and print the states, then compare with what you wrote. Every C#
  snippet must be traced against the Python port's results. Only use .NET APIs you are
  certain exist with that exact signature.

## How a lesson is read (review checklist)

The lesson screen shows, in this order: **The idea**, **Step by step** (the deep dive),
then the quick reference: Reach for it when, Look-alikes, Template (with notes),
Walkthrough, Complexity, Pitfalls, C# notes. The worked problems are on a second tab.

- **The idea is read first, cold.** It must make sense to someone who does not know the
  technique yet: what problem it solves, the one insight, what it costs. Any term it uses
  that the deep dive defines later is either explained in a few words or left for later.
- The **reference sections are read after the deep dive** and may rely on its terms. They
  stay short and scannable: they are what the learner re-reads the night before.
- The **walkthrough** traces the template itself (the deep dive uses other examples). One
  step per line is easier to follow on a phone than one long paragraph: a single `\n`
  inside a prose string starts a new line, `\n\n` a new paragraph.
- Everything must agree: the same names, the same conventions (0- or 1-based levels,
  half-open or closed ranges) and the same complexity claims across the idea, deep dive,
  template notes, walkthrough, pitfalls and problems.
- `Tools/patch_lesson.py` edits lesson and problem text fields; deep dives are edited in
  `Tools/deepdive/<topic-id>.md` and installed with `Tools/set_deep_dive.py`.
- A worked problem may carry an optional `trace`: plain monospace text (same rules as a
  `fig` block, <= 40 chars a line) shown under its insight. Use it when the solution's key
  idea is easier to see as a state table than to read as prose, and say in the insight
  what the columns are. Set it with `patch_lesson.py <id> 'problems[3]["trace"] = "..."'`.
- A lesson may likewise carry an optional `walkthroughTrace` (plain monospace, <= 40 chars
  a line) shown under the walkthrough, for a state table the prose refers to. Set it with
  `patch_lesson.py <id> 'lesson["walkthroughTrace"] = "..."'`.

## Foundation and design topics (added 2026-11)

Why these exist. Many learners never took computer science classes, so the content
can't assume a CS degree. Candidate reports of
Microsoft senior loops (LeetCode Discuss, Glassdoor, 2024-2026; anonymous and anecdotal)
keep naming things the original 27 topics did not teach: an LRU cache (often with a TTL
and "now make it thread-safe"), LFU, linked-list problems, an object-oriented / low-level
design round with working code (parking lot, snake and ladder, message queue, job
scheduler) where "multithreading and design patterns" are probed, producer-consumer,
"implement a min-heap without the library", and direct questions such as "explain each
SOLID principle" or "thread versus process". System design (distributed systems) is out
of scope for now; keep to what is written and reasoned about **in code**.

These topics use the same file shape, deep dive, 4 worked problems and 30 questions.
Differences:

- Assume **no CS coursework**. Every term is new: define it, show it in C#, say why an
  interviewer cares, and give the sentence the learner can say out loud.
- `lesson.template` is still the code to reproduce from memory in the recall drill, so
  choose the one piece of code an interviewer is most likely to ask for (a hand-written
  LRU cache, a bounded producer-consumer queue, reversing a list, a partition step).
- `problems` are worked examples: for design topics the "problem" is a design prompt and
  `code` is a compact, complete C# answer (<= 40 lines); `time`/`space` give the cost of
  the main operation, or `"n/a"` where cost is not the point.
- Standard question mix: `hash-tables`, `sorting-algorithms`, `linked-list`, `caches`
  (`recognize` = which structure, policy or technique fits; `complexity` = cost of an
  operation or approach).
- Concept-led topics (`big-o`, `memory-model`, `oop-solid`, `design-patterns`,
  `concurrency`, `ood-round`) need, out of 30: at least 5 `choice`/`recognize` (which
  principle is violated, which pattern fits, which tool is right), at least 5 concept
  questions (`choice`/`concept` or `multi`, with at least one `multi`), at least 4 `cloze`,
  2 `order`, 3 `bugline`, 2 code-option `choice`/`implement`, 2 `choice`/`trace` (what does
  this print, what is the value after). Fill the rest with whatever tests the topic best.
  Questions must be answerable from reasoning about code or a concrete scenario, never
  "which book defined X" trivia. A definition question is fine only when candidates are
  really asked to explain that term.
- Interview framing: where a term is something candidates report being asked to explain,
  the lesson gives a 2-3 sentence spoken answer and a small C# example of doing it wrong
  and doing it right.
- Do not present guesses about Microsoft's process as fact; reports vary by team.

## References must not dangle (added after learner feedback)

The learner read, in the Greedy lesson, "best value per weight fails on 0/1 knapsack
(items with a weight and a value that cannot be split). Both need dynamic programming",
and asked: "What does the knapsack refer to? It seems to be a reference to another
problem." A bracketed gloss was not enough. A reader with no CS background cannot tell a
named classic from ordinary words, and has no way to follow it up.

A **dangling reference** is any mention of a named problem, algorithm, data structure,
theorem or technique that the reader is expected to already know and that is not
explained at that spot: "0/1 knapsack", "Dijkstra", "Kadane", "word ladder", "the Dutch
flag", "quickselect", "a monotonic deque", "Floyd", "CAP", "meet in the middle",
"bucket sort", "a segment tree". The same goes for a bare problem name used as if it
were familiar ("as in Course Schedule").

Every such mention must be made to stand on its own, in one of three ways:

1. **Link it**, when another lesson in this app teaches it. Write `{{topic-id}}` in the
   prose: the app shows that lesson's title as a tappable link that opens the lesson.
   `{{topic-id|some words}}` shows your own words as the link instead. Say what the
   thing is in a few plain words as well, so the sentence reads without tapping:
   "...fails on the knapsack problem (fill a bag of limited weight with the most
   valuable items, each taken whole or not at all), which the {{dp-knapsack}} lesson
   solves." Run `python3 Tools/topic_index.py` to see what each lesson teaches. Links
   work in every prose field (lesson text, deep-dive paragraphs and bullets, problem
   prompt/insight/complexityWhy, question explanations). They do not work inside
   `` `code` ``, code blocks, `fig` blocks, traces, question prompts or options; never
   put one there. A lesson must not link to itself.
   When the **correct answer** of a question is a technique another lesson teaches (a
   "which approach fits?" question whose point is that this lesson's pattern does not
   apply), also set `"uses": "<that-topic-id>"` on the question. The app's Lesson and
   Template buttons under the explanation then open that lesson, not this one, and the
   caption names both. Leave `uses` out when the answer is this lesson's own technique
   or something no lesson teaches.
2. **Explain it in place**, when no lesson teaches it and the reader needs it: one or
   two sentences with a concrete example, enough that no follow-up question is needed.
3. **Remove it**, when it adds nothing the sentence needs. A name dropped for
   completeness is noise.

Not dangling: a term the same lesson has already defined above that point; the options
of a "which approach fits" question (naming approaches is the question; link them in the
**explanation** instead); plain C# type and method names.

Keep links useful, not decorative: link the first mention in a section, not every one,
and do not link a lesson for a word used in its everyday sense.

## Lesson cards and card checks (teach, then test)

Why. The learner's first three days of use: 27 answers, 41% right, code completion 0 of
8. The app was quizzing topics whose lessons had not been read, and the lessons (a median
of 18 minutes each) did not fit two-minute study spurts. The app now teaches a lesson one
**card** at a time and only asks a question once the card that teaches it has been read.

Cards (`python3 Tools/cards.py <topic-id>` prints them with their indices):
card 0 is "The idea"; cards 1..D are the deep-dive sections; then three reference cards:
D+1 "when to use it and look-alikes", D+2 "template, notes and walkthrough", D+3 "costs,
pitfalls and C# notes"; then **one card per worked problem** (D+4, D+5, ...), showing its
prompt, insight, trace, solution and cost. A question that relies on a worked problem
(its code, its trick, its numbers) is tagged to that problem's card. A question that
needs something no card of the lesson teaches goes on the final card, as a stretch
question. The card's own questions are asked right after it is read, easiest first, so
every card needs at least one question of difficulty 1 or 2.

Every question carries `"after": <card index>`: the **earliest** card after which a
learner who has read cards 0..after in order, and nothing else of this lesson, can
fairly be asked it. Guidance:

- Judge by what the question needs, not by where its topic word first appears. A cloze
  on the template's loop is fair after the deep-dive section that shows and explains that
  loop; if no section does, it is the template card (D+2).
- "Which technique fits" questions need the recognition material: usually the card that
  tells this pattern apart from its look-alikes (a deep-dive "recognising it" section if
  there is one, otherwise D+1).
- Complexity questions need the card that derives the cost (a costs section or D+3).
- When in doubt choose the later card. Asking too early is the failure being fixed.

**Card checks.** After tagging, every card must have at least one question tagged to it,
so reading is always followed by retrieval. Where a card has none, write one or two
**card checks**: short questions answerable from that card (and earlier ones) alone.
They live at the end of `questions` with ids `<topic-id>-c01`, `-c02`, ... in card order
(use `Tools/set_cards.py`, which numbers them).

- A check tests the card's main point: the thing a reader who skimmed would get wrong.
  Never trivia about the example ("which number was pushed third"), never a definition
  quiz when the card teaches a mechanism: ask them to apply the mechanism to a new tiny
  input instead.
- Same schema and rules as any question (kinds `choice`, `multi`, `cloze`, `order`,
  `bugline`; one defensible answer; explanation of 2-4 sentences that says why the
  tempting wrong answer is wrong). Mostly `choice`; use `cloze` or a trace when the card's
  point is a line of code or a state change. `difficulty` 1, or 2 for a code-heavy card.
  `skill` as fits (`concept`, `trace`, `implement`, `complexity`, `recognize`).
- Do not repeat an existing question. Do not test anything a later card teaches.
- Cards that carry a mechanism or code deserve two checks; one is enough for a short
  framing card. Do not write checks for cards that already have two or more questions.
- Verify every check the same way as other questions (Python port for anything computed)
  and have an independent solver answer them blind:
  `python3 Tools/blind_export.py --checks OUT_DIR <topic-id>` and
  `python3 Tools/blind_diff.py --checks ANSWERS_DIR <topic-id>`.

If deep-dive sections are later added, removed or reordered, the `after` values of that
topic must be revisited.

## Practice problems (`Content/practice.json`)

Extra problems for the Write tab, where the learner sketches an approach, studies the
solution and types it from memory. They are not lesson cards and are not quizzed. Shape:
`{ "<topic-id>": [problem, ...] }`, each problem shaped like a worked problem plus
`"source"` (for example `"LeetCode 560"`), with ids `<topic-id>-x01`, `-x02`, ... in list
order. They are well-known classics that candidates often report from Microsoft loops,
written in our own words.

- Write the solution in the shape and naming of the topic's template, because typing it
  should reinforce the template.
- Do not repeat a worked problem of the same topic (the validator checks titles).
- Every solution is compiled and tested with `dotnet run file.cs` (the .NET SDK is installed
  on this Mac): the example, edge cases, and a randomised comparison against brute force
  where feasible. Test the exact `code` string that ships.
