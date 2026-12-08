## The problem binary search solves
You have a million sorted numbers and need to know where 7,340 sits, or where it would go if it is missing. Checking them one by one is O(n): up to a million comparisons for every lookup.

Sorted order lets a single comparison rule out half of the data. Look at the middle value. If it is too small, everything to its left is too small as well, so the answer can only be in the right half. Repeat on the half that is left.

```fig
items            halvings to reach 1
1,000            10
1,000,000        20
1,000,000,000    30
```

The number of times you can halve n before one item is left is log2(n). That is the whole reason the cost is O(log n).

## Think boundary, not find the value
The version most people remember (look in the middle, return if equal) falls apart with duplicates, with missing values and with every harder variant. A sturdier way to think uses a **predicate**: a yes/no question you can ask about any position. Pick one that is **monotonic**, meaning the answers are all false up to some point and all true from there on.

```fig
index    0  1  2  3  4  5  6
a        2  4  4  7  9 12 15
>= 9 ?   F  F  F  F  T  T  T
                     ^
                  boundary
```

Binary search finds the **boundary**: the first index where the answer is true. Here it is 4. Ask `>= 8` instead and the boundary is still 4, which is where a missing 8 would be inserted. Ask `>= 99` and nothing is true, so the boundary is 7, one past the end. One number answers "where is it" and "where would it go".

## The loop, one step at a time
Keep two markers with a promise that stays true on every pass (an **invariant**): everything left of `l` is known false, and everything from `r` onward is known true. The indices from `l` up to but not including `r` are still unknown. That is a **half-open** range, written `[l, r)`.

Each step tests the middle unknown index `m`. True means the boundary is `m` or earlier, so `r = m`. False means `m` and everything before it is false, so `l = m + 1`. Searching for the first value `>= 9`:

```fig
index       0  1  2  3  4  5  6
a           2  4  4  7  9 12 15

l=0 r=7     ?  ?  ?  ?  ?  ?  ?
m=3: 7  F   F  F  F  F  ?  ?  ?   l=4
m=5: 12 T   F  F  F  F  ?  T  T   r=5
m=4: 9  T   F  F  F  F  T  T  T   r=4

l == r == 4, nothing unknown: answer 4
```

```cs
int l = 0, r = a.Length;
while (l < r) {
    int m = l + (r - l) / 2;
    if (a[m] >= 9) {   // the question
        r = m;         // true: m or earlier
    } else {
        l = m + 1;     // false: after m
    }
}
// l == r == first index that is true
```

## Why each line is written that way
- `r = a.Length`, not `a.Length - 1`: "nothing is true" is a legal answer and it lives one past the end.
- `while (l < r)`: stop when the unknown range is empty. At that point `l` is the boundary.
- `l + (r - l) / 2` equals `(l + r) / 2` but cannot overflow. Division rounds down, so `m < r`: always a real, still unknown index.
- `r = m` keeps `m`, because `m` itself may be the boundary. `l = m + 1` drops `m`, because it is known false.

Every pass must shrink the range, or the loop never ends. The classic bug is writing `l = m` in the false branch:

```fig
l=3 r=4   m = 3 + (4 - 3) / 2 = 3
false, so l = m = 3
l=3 r=4   same state again, forever
```

## One loop, many questions
Call the loop above `Lower(x)`: the first index whose value is `>= x`. The template calls it `LowerBound`. Change the test to `a[m] > x` and you get `Upper(x)`: the first index whose value is greater than `x`. Those two answer almost every sorted-array question.

```fig
index   0  1  2  3  4  5
a       1  3  3  3  6  8

Lower(3) = 1      Upper(3) = 4

first 3           Lower(3)       1
last 3            Upper(3) - 1   3
how many 3s       Upper - Lower  3
last value <= 5   Upper(5) - 1   3
is 5 present?     Lower(5) = 4,
                  a[4] is 6: no
```

Two cautions. `Lower` can return `a.Length`, so check the index is in range before reading `a[i]`. And a "last" answer can be -1 when nothing qualifies. For ints, `Upper(x)` is the same as `Lower(x + 1)`, which lets you write one helper and call it twice.

The array does not even have to be sorted, as long as the answers are. Take a sorted array that was **rotated** (its front block moved to the back) and ask whether each value is `<=` the last one:

```fig
index       0  1  2  3  4  5
a           6  7  9  1  2  4
<= a[5] ?   F  F  F  T  T  T
```

The first true is index 3, the smallest value. The same loop finds it with the test `a[m] <= a[a.Length - 1]`.

## Searching the answer, not the array
The same loop works when there is no array to search, only a range of possible **answers**. The signal is a request for the smallest (or largest) value that satisfies some condition, where testing one candidate is easy.

Example: three machines take 2, 3 and 7 minutes per item. What is the least time in which they make 10 items between them? Testing a time `T` is easy: the machines make `T / 2 + T / 3 + T / 7` items. More time never makes fewer items, so "enough items by time `T`?" is monotonic:

```fig
T        8  9 10 11 12 13 14
made     7  8  9  9 11 11 13
>= 10 ?  F  F  F  F  T  T  T
```

The bounds are the smallest and largest answers that could be right: 1 minute, and 20 minutes (the fastest machine alone makes 10 items by then).

```cs
long l = 1, r = 20;
while (l < r) {
    long m = l + (r - l) / 2;
    long made = m / 2 + m / 3 + m / 7;
    if (made >= 10) {
        r = m;
    } else {
        l = m + 1;
    }
}
// l == 12
```

```fig
l=1  r=20  m=10  made 9   F  l=11
l=11 r=20  m=15  made 14  T  r=15
l=11 r=15  m=13  made 11  T  r=13
l=11 r=13  m=12  made 11  T  r=12
l=11 r=12  m=11  made 9   F  l=12
```

Five checks instead of twenty. With bounds up to a billion it is about 30 checks, which is why this is the standard move for "minimise the maximum" and "smallest capacity that works" problems. The lesson's shipping problem has exactly this shape.

## The largest that works
Some questions run the other way: true first, then false, and you want the **last** true. Example: the largest `m` with `m * m <= 30`. Do not write a new loop. Search for the first value that **fails** and step back one.

```fig
m            3   4   5   6   7
m * m        9  16  25  36  49
m * m > 30   F   F   F   T   T

first true is 6, so the answer is 5
```

```cs
long l = 0, r = 31;      // r: surely true
while (l < r) {
    long m = l + (r - l) / 2;
    if (m * m > 30) {
        r = m;
    } else {
        l = m + 1;
    }
}
long root = l - 1;       // 5
```

`long` matters here: with a large input, `m * m` in `int` wraps around to a garbage value and the test gives the wrong answer without any error.

You will also see the last true searched for directly: `l` is the last value known to work, a true test does `l = m` and a false one does `r = m - 1`. That version must round the middle **up**, `l + (r - l + 1) / 2` (the **upper mid**). With the usual round-down (the lower mid), `l = 3, r = 4` gives `m = 3`, and `l = m` changes nothing: the endless loop shown earlier. Searching for the first failure avoids the problem.

## The other style, and the library call
You will also meet the **closed** style, where `l` and `r` are both real candidate indices and the loop returns as soon as `a[m]` is the target. It suits "return the index or -1" searches and the rotated-array problem. Both styles are correct. Bugs come from mixing a line of one into the other.

```fig
              half-open   closed
start r       a.Length    a.Length - 1
loop while    l < r       l <= r
move r        r = m       r = m - 1
move l        l = m + 1   l = m + 1
```

In the closed style `r = m - 1` throws `m` away, which is only safe because `m` was already checked and rejected.

.NET has a built-in exact search. A found value returns its index. A missing value returns a negative number, and flipping its bits with `~` gives the insertion point.

```cs
int[] a = { 1, 3, 3, 3, 6, 8 };
int i = Array.BinarySearch(a, 6);  // 4
int j = Array.BinarySearch(a, 5);  // -5
int ins = ~j;                      // 4
int k = Array.BinarySearch(a, 3);  // some 3
```

With duplicates it returns whichever copy it lands on, so it cannot find a first or last occurrence. That is why you still need the hand-written loop.

## How to recognise it
- Sorted input and a required cost better than O(n).
- "First", "last", "insertion point" or "how many" on sorted data.
- "Smallest value such that" or "minimise the largest", with an easy check per candidate.
- Any yes/no test that flips exactly once across the range.

What it gets confused with: a pair with a given sum in a sorted array is two pointers (one index at each end, moving inward; see {{two-pointers-opposite}}), O(n) in one pass. Membership in unsorted data is a `HashSet`, because sorting first costs O(n log n). And if the predicate can flip back and forth, halving throws away regions that may hold the answer, so only a linear scan is safe.

## Costs to know by heart
```fig
search a sorted array       O(log n)
first and last occurrence   O(log n)
answer search, O(n) check   O(n log R)
space, iterative            O(1)
sort first, then search     O(n log n)
```

R is the size of the answer range, not the array length: the loop halves **values**, so it runs about log2(R) times and pays for one full check each time. Saying O(n log n) for an answer search is the most common complexity mistake in this topic.
