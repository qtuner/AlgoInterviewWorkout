## The problem: the shortest stretch
You have a list of positive numbers and a target, and you want the shortest run of consecutive elements whose sum reaches the target. A run of consecutive elements is a **window** (a contiguous subarray, or a substring when the data is text).

The obvious approach tries every start with every end: n * (n + 1) / 2 windows. That is 36 for 8 elements and about 5 billion for 100,000, so O(n^2) even when each sum is extended in O(1).

Most of that is wasted. If the window from index 2 to 3 already reaches the target, then 2 to 4 and 2 to 5 reach it too, but they are longer and cannot be the answer. And if 3 to 4 falls short, so does 4 to 4. The technique below skips both kinds.

## Grow until it is enough, then shrink
Keep two indices, `l` and `r`, both starting at 0 and both only ever moving right. The window is `a[l..r]`, both ends included, and its **state** is its sum. Call a window **valid** when it reaches the target. Each step does two things:

- Grow: move `r` one place right and add the new element.
- Shrink: **while** the window is valid, record its length, then subtract `a[l]` and move `l` right.

Recording comes first, because the window is valid now and the removal may break it.

```fig
a = [2, 1, 5, 4, 1, 1, 3, 2], target 9

r  in  sum  while sum >= 9        best
0  2   2
1  1   3
2  5   8
3  4   12   len 4, drop 2 -> 10  4
            len 3, drop 1 -> 9   3
            len 2, drop 5 -> 4   2
4  1   5
5  1   6
6  3   9    len 4, drop 4 -> 5   2
7  2   7
```

The answer is 2, the window `[5, 4]`. What the window means at every moment: between steps it always falls **short** of the target. It is a not-yet-enough window waiting for its next element, and every start to the left of `l` is finished.

## Why no window is skipped
Each move retires one start or one end for good, with a reason.

**Shrink.** The window `a[l..r]` is valid and has been recorded. Before `a[r]` arrived the window fell short, and so did every piece of it, so `r` is the earliest end that works for start `l`. Any other valid window starting at `l` ends later and is longer. Start `l` has given its best: move `l`.

**Grow.** The window `a[l..r]` falls short. Any window that ends at `r` and starts further right is a piece of it, and with positive numbers a piece has a smaller sum. End `r` has nothing more to offer: move `r`.

In the trace, at `r = 3` the start 0 was recorded with length 4 and retired: pairing it with ends 4, 5, 6 or 7 only gives longer windows. After that step the window `a[3..3]` holds just 4, so no window ending at 3 remains to be found.

The rule must be **monotone**: a valid window stays valid when it grows, and an invalid one stays invalid when it shrinks. Sums of positive numbers behave that way, and so does "contains all the required letters".

## Why the nested loop is still O(n)
A `while` inside a `for` looks like O(n^2). Count how many times `l` moved in the trace:

```fig
r        0  1  2  3  4  5  6  7
l moves  0  0  0  3  0  0  1  0

total l moves = 4
```

`l` only moves right and never passes `r + 1`, so over the **whole run** it moves at most n times. Each element is added once, when `r` reaches it, and removed at most once, when `l` passes it: at most 2n updates. Here it was 8 additions and 4 removals, against 36 windows for the brute force.

The same picture shows why the inner loop must be a `while` and not an `if`. At `r = 3` one new element allowed three removals. With an `if`, only one removal happens per step, the window `[5, 4]` is never measured, and the result is 4, not 2.

## The loop in C#
Questions often want the window itself, not only its length, so this version remembers where the best window starts.

```cs
(int start, int len) ShortestAtLeast(
        int[] a, int target) {
    int bestLen = int.MaxValue, bestL = -1;
    int sum = 0, l = 0;
    for (int r = 0; r < a.Length; r++) {
        sum += a[r];
        while (sum >= target) {
            if (r - l + 1 < bestLen) {
                bestLen = r - l + 1;
                bestL = l;
            }
            sum -= a[l];
            l++;
        }
    }
    if (bestL == -1) return (-1, 0);
    return (bestL, bestLen);
}
```

For the trace above it returns `(2, 2)`: start index 2, length 2.

- `bestLen` starts at `int.MaxValue`, so the first valid window always wins. Starting at 0 would mean nothing is ever shorter.
- The `while` condition is the **valid** test. Read it as "while it is enough, record and squeeze".
- The order inside the loop is record, remove, advance.
- A valid window may never appear. Convert the untouched sentinel into the "not found" value before returning.

The code assumes positive values and a target of at least 1. The lesson's template is this loop returning only the length.

## Pattern: covering a set of letters
The classic hard version: the shortest substring of `s` that contains every letter of `t`. The valid test must be O(1), so keep two things. `need[c]` is how many more copies of `c` the window requires, and it goes **negative** when the window holds spare copies. `missing` is how many required letters are still absent. The window is valid when `missing == 0`.

```fig
s = "abxcbca", t = "abc"
start: need a:1 b:1 c:1, missing 3

r  in  need a  b  c  missing
0  a        0  1  1  2
1  b        0  0  1  1
2  x        0  0  1  1
3  c        0  0  0  0
   abxc    len 4, drop a, missing 1
4  b        1 -1  0  1
5  c        1 -1 -1  1
6  a        0 -1 -1  0
   bxcbca  len 6, drop b (spare)
   xcbca   len 5, drop x (ignored)
   cbca    len 4, drop c (spare)
   bca     len 3, drop b, missing 1
```

At `r = 6` the window holds one spare `b` and one spare `c`. Dropping a spare letter raises its `need` from -1 to 0, which is not a shortage, so `missing` stays 0 and the shrinking goes on. Dropping the last `b` raises `need` to 1: now a letter is missing and the loop stops. The answer is `bca`.

A letter entering lowers `missing` only if `need` was above 0. A letter leaving raises `missing` only if `need` ends above 0. Letters that `t` does not contain, like `x`, are skipped. The lesson's last problem is this loop in full.

## Counting windows that reach the target
When the shrink loop stops, `l` is the first start that falls short for this `r`. Every start before it works, because a longer window only has a larger sum. So exactly `l` windows ending at `r` are valid: add `l` at each step.

```fig
a = [2, 1, 5, 4], target 6

r  sum  shrink          l  adds
0  2                    0  0
1  3                    0  0
2  8    drop 2, 1 -> 5  2  2
3  9    drop 5 -> 4     3  3

total = 5 subarrays with sum >= 6
```

## When the window breaks
Negative numbers break the sum version. Take `[4, -2, 5]` with target 5. At `r = 2` the sum is 7: the loop records length 3, drops the 4, sees the sum fall to 3 and stops. It returns 3. The right answer is 1, the window `[5]`.

The shrinking stopped at -2 because the window fell short, but dropping the -2 as well would have raised the sum again. The loop assumes that removing from the left can only lower the sum, which is false once negatives are allowed. For that case use prefix sums (the running total up to each index, taught in {{prefix-sum}}) together with a monotonic deque (a queue, open at both ends, that is kept in sorted order, taught in {{mono-stack}}). For a sum of **exactly** k use prefix sums with a dictionary that remembers earlier totals, which the Prefix Sum lesson also teaches.

## Telling it apart from its siblings
The cue for this variant: **shortest**, smallest or minimum length applied to a contiguous run, together with a lower bound: at least, reaches, contains all of.

The longest-window variant ({{sliding-window-longest}}) is the mirror image, and mixing the two up is the classic mistake:

```fig
              longest      shortest
rule          at most      at least
shrink while  invalid      valid
record        after loop   inside loop
best starts   0            int.MaxValue
```

A way to remember it: for the longest you **repair, then measure**. For the shortest you **measure, then squeeze**.

Only these two pairings need a window. Growing a window can only help a lower bound, so the longest run that meets one is the whole input (if any run does). Shrinking can only help an upper limit, so the shortest run within one is a single element.

- **Fixed window**: the length k is given. One index, no `while`. See {{sliding-window-fixed}}.
- **Two pointers, opposite ends**: a pair of values from sorted data. What lies between the pointers is ignored. See {{two-pointers-opposite}}.
- **Two pointers, same direction**: an in-place rewrite. What lies between the pointers is scrap, not a candidate answer. See {{two-pointers-same}}.

## Costs to know by heart
```fig
state               time      space
sum or counter      O(n)      O(1)
need and missing    O(n + m)  O(m)
Substring per step  O(n^2)    O(n)
brute force         O(n^2)    O(1)
```

Here n is the length of the scanned input and m the length of `t`. Each index enters once and leaves at most once, which gives the O(n). Building `need` costs O(m), and it has one entry per distinct letter of `t`. Copying the window every time it improves can cost O(n) per copy, so store the start and length and call `Substring` once at the end.
