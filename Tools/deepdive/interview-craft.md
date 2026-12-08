## What a coding round is
One interviewer, one problem (sometimes a second, or a harder follow-up), usually 45 to 60 minutes, in a shared editor or on a whiteboard. Often the editor cannot compile or run anything. The details vary by company and team, so ask your recruiter how long the round is and whether code gets run. This page assumes 45 minutes and no compiler.

Afterwards the interviewer writes up the round, and they can only report what they saw and heard. So treat the round as producing evidence, of several kinds:

```fig
evidence that you      comes from
understand the ask     clarify, examples
choose on purpose      approach
write working code     code
check your own work    verify
know what it costs     wrap up
are easy to work with  every minute
```

Working code is one row of six. Finishing it in silence leaves the other rows empty, which is why the script spends time on things that are not typing.

## The 45 minutes on a clock
```fig
min    phase     you produce
0-4    hello     nothing yet
4-7    clarify   inputs, outputs, limits
7-9    examples  2 or 3 written cases
9-14   approach  brute force, plan, cost
14-32  code      the method
32-37  verify    a trace, edge cases
37-40  wrap up   complexity, trade-off
40-45  your turn your questions
```

The numbers are a budget, not a rule. Two checkpoints matter. By about minute 14 you have said an approach and heard a yes. By about minute 25 you are well into code you believe in. If at 25 you still have no approach you can finish, switch to the brute force and say so (part 9).

Use the first minutes to ask one practical thing: "Can I run code here, or should I test by hand?"

After the hello, ten more minutes pass before the first line of code (minute 4 to minute 14), and it feels slow. It is cheap: a misunderstanding found at minute 6 costs a sentence, and at minute 30 it costs the round.

The next parts run the script on one small problem. The interviewer says: "Given a string, find the first character that does not repeat."

## Clarify: turn the prompt into a spec
First say it back in your own words: "So I return the first character that occurs exactly once in the whole string?" Then ask only questions whose answer would change the code:

- "Do you want the character or its index?" The index. That fixes the return type.
- "What if every character repeats, or the string is empty?" Return -1.
- "Is `A` the same as `a`?" No, compare exactly.
- "Which characters can appear, and how long can it get?" Any, up to 100,000. That rules out an O(n^2) solution, one whose work grows with the square of the length (the notation is taught in {{big-o}}), and a 26-slot array.

Finish by writing the signature, `int FirstUnique(string s)`, and reading it out. Three to five questions is enough. If the answer is "your call", choose, say what you chose, and note it in a comment.

## Examples: your future test cases
Write two or three cases into the editor as comments and confirm the expected results with the interviewer:

```cs
// "swiss" -> 1   's' repeats, 'w' is first
// "aabb"  -> -1  everything repeats
// ""      -> -1  empty
```

Pick them on purpose: a normal case where the answer is not at position 0, one for each special return value, one empty or tiny. Keep them short, because you will run the code on them by hand later. "swiss" is seven steps. A realistic string would be fifty.

## Brute force first, then the plan
Say the obvious solution and its cost in a sentence, even when you already see a better one: "The direct way is, for each character, to scan the whole string and count it. That is O(n^2), about 10^10 steps at 100,000 characters."

Then say where the waste is and how you remove it: "The waste is recounting. I will count every character once into a dictionary, then walk the string again and return the first index whose count is 1. Two passes, O(n) time, one dictionary entry per distinct character. Shall I go ahead?"

Wait for the answer: this is the cheapest moment to be redirected. The brute force did three jobs. It showed you understand the problem, it gave the number you are improving on, and it is your fallback if the better idea fails.

## Code while saying why
```cs
int FirstUnique(string s) {
    var count = new Dictionary<char, int>();
    foreach (char c in s) {
        count.TryGetValue(c, out int n);
        count[c] = n + 1;
    }
    for (int i = 0; i < s.Length; i++) {
        if (count[s[i]] == 1) return i;
    }
    return -1;
}
```

Say one sentence of intent per block, before or while you type it:

- "First pass counts. `TryGetValue` leaves `n` at 0 for a new character, so one line covers new and repeated."
- "The second pass walks the string, not the dictionary, because I need the first position in the original order."
- "If no count is 1 the loop ends and I return -1. That covers the empty string too."

Do not read tokens aloud. If an API name escapes you, say what you need ("a lookup that gives 0 for a missing key"), write your best guess and keep going.

## Verify: trace it like a machine
"I think that works" is not a test. Run the first example by hand and write down each value as it changes:

```fig
s = "swiss"

pass 1  c  count after
        s  s:1
        w  s:1 w:1
        i  s:1 w:1 i:1
        s  s:2 w:1 i:1
        s  s:3 w:1 i:1

pass 2  i  s[i]  count  result
        0  s     3      go on
        1  w     1      return 1
```

Expected 1, got 1. Then the edge cases, faster. "aabb" gives counts a:2 b:2, no index passes the test, return -1. The empty string runs neither loop and returns -1.

The method: one column per variable, one row each time something changes, and every value read off the row above, never from memory. Read what is on the screen, not what you meant to write. Most bugs found here sit on a boundary: a loop that stops one early, a wrong start value, a missing return.

## Finish: say the cost
Use the same four-part sentence every time: what `n` is, the time and its reason, the space and its reason, one trade-off.

"Time is O(n), where n is the length of the string: two passes with constant work per character. Extra space is O(k) for the dictionary, where k is the number of distinct characters, at most n. If the input were only lowercase letters I would use an `int[26]` and the space would be O(1)."

Cost the code on the screen, not the pattern you had in mind: if you sorted, the sort is in the answer.

"Can you do better?" does not always mean yes. Name what dominates and whether anything could remove it: "Every character has to be read at least once, so O(n) time is the floor. I could only save space."

Also expect a follow-up that changes one constraint, such as "what if `A` and `a` should count as the same letter?". Treat it as a small new round: restate it, say the change and its cost ("lower-case each character before counting and before the lookup, still O(n)"), and code only if asked.

## When you are stuck
Silence is the one wrong move, because nothing can be credited or hinted from it. Work through these out loud, in order:

- Say exactly where you are stuck: "The brute force is O(n^2) because of the inner scan. I want a way not to rescan."
- Solve your example by hand and watch yourself. Your own shortcut ("I remember seeing that letter") usually names the data structure.
- Ask the standard questions. Would sorting help? A dictionary or a set? Two pointers, meaning two indices that walk the array together ({{two-pointers-opposite}})? A simpler version of the problem?
- If a hint comes, repeat it in your own words and follow it. Do not argue with it.
- Still nothing after a few minutes: "I will get the brute force working first, then improve it." Finished simple code beats half of a clever idea.

Running short of time is the same problem. With five minutes left and the code unfinished, stop and say what works, what is missing and how you would finish it. That is worth more than typing in silence until the end.

## When a bug turns up
Suppose the trace returns `'w'` where your example says 1: the second loop was written `foreach (char c in s)` with `return c`. C# converts a `char` to an `int` silently, so even a compiler would not have complained.

Say it, do not hide it: "This returns the character, and I promised the index. I will make it an index loop." Fix the smallest thing that is wrong, then re-trace only the lines you changed. Do not start again from scratch.

A bug you find and fix yourself counts for you: it shows that your checking works. If the interviewer points at a line or offers an input, do not defend the code. Trace their input the same way and let the trace decide.

If the flaw is in the approach, not in a line, stop typing. Say what breaks and why, propose the replacement and its cost, get a yes, then adapt what you have.

## What senior candidates report
This section is second-hand: it summarises anonymous candidate write-ups of Microsoft senior loops (levels 63 and 64) posted on LeetCode Discuss and Glassdoor between 2024 and 2026. Loops differ by team and country, and nothing here is official. Use it to decide what to practise, and ask your recruiter what your own loop contains.

```fig
round               what was reported
coding (1 or 2)     one medium problem,
                    then follow-ups
low-level design    classes and working
                    code for a small system
system design       a service at scale
hiring manager      past projects,
                    behavioural questions
```

**Coding.** Reported problems are mostly medium: an LRU cache, a store of limited size that throws out the entry unused for longest ({{caches}}; several reports, some adding "give entries a time to live" and "now make it thread-safe"), ordering packages by their dependencies ({{topological-sort}}), a prefix search that returns the three smallest matches ({{trie}}), rotting oranges on a grid (rot spreads to neighbouring cells each minute; how long until no orange is fresh? Worked in {{bfs-matrix}}), the best root-to-leaf path in a tree ({{dfs-tree}}).

Interviewers asked for "brute force, then better, then optimal", then changed a constraint: what if duplicates are allowed, what if values can be negative.

**Low-level design.** Reported prompts: a car park, a Snake and Ladder game (the interviewer ran the code), a message queue, a job scheduler. One candidate wrote that "the focus was on multithreading and design patterns".

**Direct questions.** Explain each SOLID principle (five rules for arranging classes). The difference between a thread and a process. Write a producer and a consumer (two threads that share a queue). Implement a min-heap, the structure behind a priority queue ({{heap}}), without the library. Review a short piece of code and say what is wrong with it.

Two things follow for this app. The follow-up matters as much as the first answer, so practise saying what would change if a constraint moved. And the vocabulary is fair game: the lessons {{caches}}, {{linked-list}}, {{oop-solid}}, {{design-patterns}}, {{concurrency}} and {{ood-round}} exist because of these reports.
