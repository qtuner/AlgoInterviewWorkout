## The problem: every block of k
You have a list of numbers, say one per day, and want the best total over any 4 days in a row. A block of consecutive elements is called a **window**. An array of n elements has n - k + 1 windows of length k.

The obvious approach adds up each window from scratch: k additions per window, (n - k + 1) * k in total. For 7 days and k = 4 that is 4 windows and 16 additions. For n = 100,000 and k = 50,000 it is about 2.5 billion. That is O(n * k), and it becomes O(n^2) when k grows with n.

The waste is easy to see once you look at two windows side by side.

## Neighbours share almost everything
```fig
index:   0  1  2  3  4  5  6
value:   6  2  9  1  4  8  3

a[0..3]  6  2  9  1            = 18
a[1..4]     2  9  1  4         = 16
```

The two windows share 2, 9 and 1. Moving one step to the right changes exactly two things: 4 **enters** on the right and 6 **leaves** on the left. So the new sum is the old sum plus 4 minus 6: 18 + 4 - 6 = 16. Two operations, whatever k is.

That is the whole technique. Keep a small summary of the current window, called the **state** (here, the sum). At each step update it for the one element that enters and the one that leaves. Never look again at the k - 1 elements the two windows share.

## The slide, step by step
One index `r` walks the array. It is the **right edge**: the newest element in the window.

```fig
a = [6, 2, 9, 1, 4, 8, 3], k = 4

r  in  out  sum  window    best
0  6        6    not full
1  2        8    not full
2  9        17   not full
3  1        18   a[0..3]   18
4  4   6    16   a[1..4]   18
5  8   2    22   a[2..5]   22
6  3   9    16   a[3..6]   22
```

Seven additions and three subtractions replaced 16 additions, and the gap widens as n and k grow.

For the first k - 1 steps the window is still filling up. Its sum is a partial sum and must not be read as an answer. From `r = k - 1` on, the sum describes exactly the last k elements, ending at `r`.

## The index arithmetic
There is no left pointer variable. The left edge is always computed from `r`, and this is where the off-by-one bugs live.

```fig
k = 4, r = 5

index:   0  1  2  3  4  5  6
              [----------]

right edge       r          = 5
left edge        r - k + 1  = 2
leaving index    r - k      = 1
first full at    r = k - 1  = 3
windows in all   n - k + 1  = 4
```

Check the left edge by counting: from `r - k + 1` to `r` inclusive is k elements. The element that leaves is the one just **outside** the new window, `a[r - k]`. Subtracting `a[r - k + 1]` instead removes an element that is still inside.

The first full window ends at index `k - 1`, not `k`, because indices start at 0. Testing `r >= k` before reading an answer silently skips the first window.

## The loop in C#
The same skeleton with a different state: the most vowels in any k consecutive letters. The state is a counter.

```cs
int MaxVowels(string s, int k) {
    int cnt = 0, best = 0;
    for (int r = 0; r < s.Length; r++) {
        if (IsVowel(s[r])) cnt++;
        if (r >= k && IsVowel(s[r - k])) cnt--;
        if (r >= k - 1) {
            best = Math.Max(best, cnt);
        }
    }
    return best;
}

bool IsVowel(char c) {
    return "aeiou".IndexOf(c) >= 0;
}
```

Three lines carry the pattern: **enter** (`s[r]`), **leave** (`s[r - k]`, only once something exists to leave), **read** (only when the window is full). For `queueing` with k = 4 the count reaches 4 at the window `ueue`.

There is no inner loop: each step does one enter and at most one leave, so the scan is O(n) however large k is. The lesson's template is this loop with a sum. Some solutions build the first window in its own loop and slide from `r = k`; that is the same idea in two loops.

## State 2: a table of counts
When the question is about **which** values are in the window (how many distinct, do the letters match), one number is not enough. Keep a count per value.

```cs
var cnt = new Dictionary<int, int>();
cnt[7] = cnt.GetValueOrDefault(7) + 1; // 7:1
cnt[7] = cnt.GetValueOrDefault(7) + 1; // 7:2
cnt[5] = cnt.GetValueOrDefault(5) + 1; // 5:1
int distinct = cnt.Count;              // 2
if (--cnt[5] == 0) cnt.Remove(5);
distinct = cnt.Count;                  // 1
```

`GetValueOrDefault(x)` returns 0 for a missing key, where `cnt[x]` would throw. Removing a key when its count hits 0 keeps `cnt.Count` equal to the number of distinct values inside the window.

Why counts and not a `HashSet`? When a 7 leaves the window, another 7 may still be inside. A set cannot tell; a count of 2 dropping to 1 can. For lowercase letters an `int[26]` indexed by `c - 'a'` does the same job faster.

## State 3: need and missing
Finding every anagram of `p` inside `s` is a fixed window of length `p.Length`. Comparing two count tables at every step works but costs 26 operations each time. Two small pieces of state avoid that.

`need[c]` is how many more copies of `c` the window still requires. It goes **negative** for letters the window has too many of. `missing` is how many required letters are still absent in total.

```cs
// the letter at s[r] enters
int c = s[r] - 'a';
if (need[c] > 0) missing--;
need[c]--;

// the letter at s[r - m] leaves
int d = s[r - m] - 'a';
need[d]++;
if (need[d] > 0) missing++;
```

Here `need` is an `int[26]` and `m` is `p.Length`. The lesson's anagram problem folds each pair into one line, such as `if (need[c]-- > 0) missing--;`, where the comparison sees the value **before** the decrement.

```fig
p = "aab", s = "caabab"
start: need a:2 b:1 c:0, missing 3

r  in out  need a  b  c  missing
0  c            2  1 -1  3
1  a            1  1 -1  2
2  a            0  1 -1  1
3  b  c         0  0  0  0  match at 1
4  a  a         0  0  0  0  match at 2
5  b  a         1 -1  0  1
```

At `r = 0` the `c` is not wanted, so `need` goes to -1 and `missing` does not move. At `r = 5` a second `b` enters as surplus (-1) while a needed `a` leaves, so one letter is missing again. `missing == 0` means the window is an anagram, and its start is `r - p.Length + 1`.

## What cannot slide
The trick depends on **undoing** the element that leaves. A sum undoes by subtracting, a count by decrementing.

A maximum cannot be undone. The window `[9, 2, 3]` has max 9. When 9 leaves, the new max is somewhere among the survivors, and a single variable holding 9 does not say where. Rescanning the window costs O(k) per step and brings back O(n * k).

Window maximum or minimum needs a **monotonic deque**: a queue, open at both ends, that keeps only the values that could still become the maximum. The {{mono-stack}} lesson teaches it. Window median needs two heaps, one holding the smaller half of the window and one the larger half (see {{heap}}), or a structure that keeps the window sorted. The test to apply: can I update my state in O(1) when one element leaves?

## Telling it apart from its siblings
The cue for this variant: **the window length is known before the scan starts**. It is stated ("k consecutive", "of size k"), implied by another input (an anagram of `p` has length `p.Length`), or counted from the data first (a block holding all the 1s).

- **Fixed window** (this one): one index `r`, the left edge is `r - k + 1`, no `while` loop.
- **Longest window**: the length is the unknown and you want it large. The left edge is its own variable, moved by a `while` when the window breaks a limit. See {{sliding-window-longest}}.
- **Shortest window**: the length is the unknown and you want it small. The left edge moves while the window still meets the goal. See {{sliding-window-shortest}}.
- **Two pointers**: the answer is a pair of positions ({{two-pointers-opposite}}) or an in-place rewrite ({{two-pointers-same}}), and no summary of the elements in between is kept.

A concrete trio: "largest sum of any 3 consecutive values" is fixed. "Longest subarray with sum at most 10" is the longest window. "Shortest subarray with sum at least 10" is the shortest window.

## Costs to know by heart
```fig
state               time      space
sum or counter      O(n)      O(1)
int[26] counts      O(n)      O(1)
dictionary counts   O(n)      O(k)
Substring per step  O(n * k)  O(k)
brute force         O(n * k)  O(1)
```

Each index enters once and leaves at most once, with O(1) work each time: that is the O(n). With zero counts removed, a dictionary holds at most k keys once each step is done. Anything that touches the whole window at each step, such as `Substring`, a sort or a fresh scan, puts the factor k back. Comparing two 26-entry count arrays at each step stays O(n), but with a constant of 26.
