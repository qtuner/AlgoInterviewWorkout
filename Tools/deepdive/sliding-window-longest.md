## The problem: the longest stretch
You have a list of non-negative numbers and a limit, and you want the longest run of consecutive elements whose sum stays within the limit. A run of consecutive elements is a **window** (a contiguous subarray, or a substring when the data is text).

The obvious approach tries every start with every end. That is n * (n + 1) / 2 windows: 36 for 8 elements, about 5 billion for 100,000. Even if each sum is extended from the previous one in O(1), the total is O(n^2).

Most of those windows are wasted effort. If the window from index 0 to 3 is already over the limit, 0 to 4 will be too. And if 0 to 2 fits, there is no point measuring 1 to 2, which is shorter. The technique below skips both kinds.

## A window with two moving edges
Keep two indices, `l` and `r`, both starting at 0 and both only ever moving right. The window is `a[l..r]`, both ends included. Alongside it keep the window's **state**, here its sum.

```fig
index:   0  1  2  3  4  5  6  7
value:   2  1  4  3  1  1  2  5
                 [----------]
                  l        r
sum = 3 + 1 + 1 + 2 = 7
```

A window is **valid** when it obeys the rule (sum at most the limit) and **invalid** when it breaks it. Each step does three things:

- Grow: move `r` one place right and add the new element to the sum.
- Shrink: **while** the window is invalid, subtract `a[l]` and move `l` right.
- Measure: the window is valid again, so record its length, `r - l + 1`.

```fig
a = [2, 1, 4, 3, 1, 1, 2, 5], limit 7

r  in  sum  shrink         l  len best
0  2   2                   0  1   1
1  1   3                   0  2   2
2  4   7                   0  3   3
3  3   10   drop 2, 1 -> 7 2  2   3
4  1   8    drop 4 -> 4    3  2   3
5  1   5                   3  3   3
6  2   7                   3  4   4
7  5   12   drop 3,1,1 ->7 6  2   4
```

The answer is 4, the window `[3, 1, 1, 2]`. What the window means at every moment: after the shrink, `a[l..r]` is the **longest valid window that ends at r**.

## Why no window is skipped
Only 8 of the 36 windows were measured. Two facts cover the other 28.

First, the shrink loop stops at the first `l` that works. Every start further left has been rejected, at this step or an earlier one, and every start further right gives a valid but shorter window. So one measurement per `r` is enough, and every window ends at some `r`.

Second, an earlier rejection still holds, so `l` never has to move back. At `r = 3` the starts 0 and 1 were rejected with sums 10 and 8. At `r = 4` the same starts would give 11 and 9: adding a non-negative number cannot bring a sum down. A start that is too far left for this `r` is too far left for every later `r`.

This property has a name: validity is **monotone**. Making a valid window smaller keeps it valid, and making an invalid window bigger keeps it invalid. The technique is only correct for rules like that.

## Why the nested loop is still O(n)
A `while` inside a `for` looks like O(n^2), and interviewers ask about it. Count how many times `l` moved in the trace:

```fig
r        0  1  2  3  4  5  6  7
l moves  0  0  0  2  1  0  0  3

total l moves = 6
```

`l` only moves right and never passes `r + 1`, so across the **whole run** it moves at most n times. Some steps shrink three times and most shrink zero times, but the total is capped.

Put differently: every element is added once, when `r` reaches it, and removed at most once, when `l` passes it. That is at most 2n updates. In the trace it was 8 additions and 6 removals. Counting total work over the whole run like this, not the worst single step times n, is called **amortised** analysis.

## The loop in C#
```cs
int LongestWithin(int[] a, int limit) {
    int sum = 0, best = 0, l = 0;
    for (int r = 0; r < a.Length; r++) {
        sum += a[r];
        while (sum > limit) {
            sum -= a[l];
            l++;
        }
        best = Math.Max(best, r - l + 1);
    }
    return best;
}
```

- `r` moves only in the `for` header, exactly once per pass.
- The `while` condition is the **invalid** test. Read it as "while broken, repair".
- Take `a[l]` out of the state first, then `l++`. The other order removes the wrong element.
- Measure **after** the loop. Before it, the window may still be invalid.
- An element larger than the limit empties the window: `l` becomes `r + 1`, the sum is 0 and the length is 0. That is correct.

The code assumes non-negative values and a limit of at least 0.

## Other rules, other state
The skeleton never changes. Only the state and the invalid test do.

```fig
statement              invalid when
sum within a limit     sum > limit
flip at most k zeros   zeros > k
at most k distinct     cnt.Count > k
no repeated letter     letter already in
```

The state is whatever makes the test O(1): an `int` counter, a `Dictionary<char, int>` of counts (remove a key when its count reaches 0, so `Count` is the number of distinct values), or a `HashSet<char>` of the letters inside. The lesson's template is the dictionary version.

Look at the second row. Nobody says "window". The statement says "you may flip at most k zeros, find the longest run of 1s". Translated: the longest window containing at most k zeros. Turning the story into an **at most** rule is the recognition skill for this topic.

## Counting windows
The same loop can count instead of measure. After the shrink, `a[l..r]` is valid, and so is every shorter window ending at `r`. Those are the starts `l, l + 1, ..., r`: exactly `r - l + 1` windows. Add that number at each step.

```fig
a = [2, 1, 4, 3], limit 7

r  l  adds  windows ending at r
0  0  1     [2]
1  0  2     [2,1] [1]
2  0  3     [2,1,4] [1,4] [4]
3  2  2     [4,3] [3]

total = 8 subarrays with sum <= 7
```

"Exactly k" is not monotone, so it cannot be a window rule directly. It is computed as (count with at most k) minus (count with at most k - 1), two runs of this loop.

## When the window breaks
Negative numbers break the sum version. Take `[3, 4, -5, 2]` with limit 4. At `r = 1` the sum is 7, so the loop drops the 3 for good and ends up returning 3. But the whole array sums to 4, so the right answer is 4.

The -5 made a rejected start valid again, which the "too far left stays too far left" argument rules out. With negative values the window is the wrong tool. The form interviews usually ask, the longest subarray with sum **exactly** k, is solved with prefix sums (the running total up to each index) and a dictionary of the first index where each total appears; the {{prefix-sum}} lesson teaches it. (An "at most" limit with negatives is rare in interviews and is not covered here.)

Two other signs that this is the wrong tool: the elements need not be adjacent (a **subsequence**, which belongs to dynamic programming; see {{dp-1d}}), or the rule is an exact value and cannot be rewritten as a difference of two "at most" counts.

## Telling it apart from its siblings
The cue for this variant: the word **longest** (or maximum length, most) applied to a contiguous run, together with an upper limit: at most, no more than, without repeating.

The shortest-window variant ({{sliding-window-shortest}}) is the mirror image, and mixing the two up is the classic mistake:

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
state              time    space
counter or sum     O(n)    O(1)
int[26] counts     O(n)    O(1)
dictionary counts  O(n)    O(k)
set of letters     O(n)    O(alphabet)
brute force        O(n^2)  O(1)
```

The time is O(n) in every row for the same reason: each index enters once and leaves at most once. The dictionary holds at most k + 1 keys, because the loop shrinks as soon as there are more than k. The bound is lost if the invalid test itself scans the window, for example by building a substring at each step.
