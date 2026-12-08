## The problem: the same question, many times
A shop stores its sales per day in an array, and a dashboard keeps asking for the total from day `i` to day `j`. The obvious answer is a loop over that range: O(n) per question. With 100,000 days and 100,000 questions that can reach 10 billion additions.

The data does not change between questions, so most of that work is repeated. The prefix sum idea is to pay O(n) once, up front, and then answer every question in O(1).

## Running totals
A **prefix** of an array is its first few elements. The **prefix sum** `pre[i]` is the total of the first `i` elements. Read that wording carefully: the first `i` elements, not "up to index `i`". So `pre[0]` is the total of nothing, which is 0, and `pre` has one more slot than the input.

```fig
index   0   1   2   3   4
a       3   1   4   1   5

i       0   1   2   3   4   5
pre     0   3   4   8   9  14
```

Each entry is the one before it plus one more element, so a single pass builds it:

```cs
int[] pre = new int[a.Length + 1];
for (int i = 0; i < a.Length; i++) {
    pre[i + 1] = pre[i] + a[i];
}
```

## A range is one subtraction
To get the total of `a[1..3]`, take the total of the first four elements and remove the part you do not want, the first one:

```fig
pre[4] = 3 + 1 + 4 + 1  = 9
pre[1] = 3              = 3
             subtract:
a[1..3] =    1 + 4 + 1  = 6
```

In general the sum of `a[i..j]`, both ends included, is `pre[j + 1] - pre[i]`. It is `j + 1` because indices 0 to `j` are `j + 1` elements. It is `i` because exactly `i` elements sit before index `i`. If you ever write `pre[j] - pre[i]`, you have dropped `a[j]`.

The leading 0 pays for itself when a range starts at index 0: `a[0..2]` is `pre[3] - pre[0]` = 8 - 0. Without that slot every query would need an `if` for this case.

## Flip it: count subarrays that sum to k
A **subarray** is a run of neighbouring elements. New task: how many subarrays have a total of exactly `k`? Trying every start and end is O(n^2) pairs, even with `pre`.

Rearrange the range formula. A subarray totals `k` when `pre[end] - pre[start] = k`, which is the same as `pre[start] = pre[end] - k`. So walk left to right keeping a running `sum`. At each element, every **earlier** prefix whose value is `sum - k` is the start of one subarray that ends here. A dictionary from prefix value to "how many times seen" answers that in O(1).

```fig
a = [1, 2, -2, 3], k = 3
seen starts as {0:1}

x   sum  need  found  seen after
1    1    -2     0    {0:1, 1:1}
2    3     0     1    {0:1, 1:1, 3:1}
-2   1    -2     0    {0:1, 1:2, 3:1}
3    4     1     2    {.. 1:2, 4:1}

answer: 0 + 1 + 0 + 2 = 3
```

Step 2 finds `[1, 2]`. The last step finds two at once, `[2, -2, 3]` and `[3]`, because the prefix value 1 had been seen twice. That is why the dictionary holds counts and not just yes or no.

```cs
var seen = new Dictionary<int, int>();
seen[0] = 1;
// for each element, after sum += x:
seen.TryGetValue(sum - k, out int c);
res += c;          // c is 0 when missing
seen[sum] = seen.GetValueOrDefault(sum) + 1;
```

## Two details that decide correctness
**The seed.** `seen[0] = 1` records the empty prefix: the total before any element. A subarray that starts at index 0 needs an earlier prefix of 0, and this is the only one. In the trace, `[1, 2]` was found only through the seed. Without it the answer comes out as 2, not 3.

**The order.** Look up first, then record the current sum. If you record first and `k` is 0, the value you look up is the current sum itself, so every prefix matches itself and you count empty subarrays. For `[1, -1, 2]` with `k = 0` the right answer is 1 (`[1, -1]`). Recording first gives 4.

Why not a sliding window, the technique of {{sliding-window-longest}} in which two edges move right and a running sum is kept? A window assumes that growing it raises the sum and shrinking it lowers the sum. One negative number breaks that. Prefix sums rely only on subtraction, so negative values and zeros are fine.

## Longest instead of how many
Change what the dictionary stores: not how often a prefix value occurred, but the **first index** where it occurred. The earliest start gives the longest subarray. The seed becomes `first[0] = -1`, meaning the empty prefix ends just before index 0.

```cs
int Longest(int[] a, int k) {
    var first = new Dictionary<int, int>();
    first[0] = -1;
    int sum = 0, best = 0;
    for (int i = 0; i < a.Length; i++) {
        sum += a[i];
        if (first.TryGetValue(sum - k,
                              out int j)) {
            best = Math.Max(best, i - j);
        }
        first.TryAdd(sum, i);
    }
    return best;
}
```

A prefix stored with index `j` covers elements 0 to `j`, so the subarray runs from `j + 1` to `i` and its length is `i - j`.

```fig
a = [1, -1, 5, -2, 3], k = 3

i   x   sum  need  found at  best
0   1    1    -2      no       0
1  -1    0    -3      no       0
2   5    5     2      no       0
3  -2    3     0      -1       4
4   3    6     3       3       4
```

At `i = 1` the sum is 0 again. `TryAdd` only inserts a key that is not there yet, so 0 keeps its index of -1. Overwrite it with 1 and the row for `i = 3` would report a length of 2 instead of 4.

For the **shortest** such subarray do the opposite: overwrite with `first[sum] = i`, so the latest start wins.

## The same trick with remainders
"Sum divisible by `k`" has no single target value to look up. Use this instead: the difference of two prefixes is a multiple of `k` exactly when both leave the **same remainder** when divided by `k`. So store remainders and count how many earlier prefixes share the current one.

```fig
a          1  -3   5        k = 3
sum        1  -2   3
sum % 3    1  -2   0   what C# gives
fixed      1   1   0
```

The two prefixes with remainder 1 surround `[-3]`, which is divisible by 3. C# `%` keeps the sign of the left side, so -2 and 1 would look different and that subarray would be missed. Always fix it with `((sum % k) + k) % k`.

A related disguise: "equal numbers of 0s and 1s". Treat each 0 as -1 and the question becomes "sum equals 0".

## Everything left and right of an index
Some answers combine all that lies **left** of an index with all that lies **right** of it. The left part needs no stored array: a running value carried through the loop is the prefix. The lesson's pivot-index problem does this with sums, getting the right side as `total - left - a[i]`.

Products cannot use that subtraction, because dividing fails when an element is 0. "The product of every element except `a[i]`" takes two sweeps instead: one from the left writes the product of everything before `i`, one from the right multiplies in everything after it.

```cs
int[] res = new int[a.Length];
int run = 1;
for (int i = 0; i < a.Length; i++) {
    res[i] = run;       // all left of i
    run *= a[i];
}
run = 1;
for (int i = a.Length - 1; i >= 0; i--) {
    res[i] *= run;      // all right of i
    run *= a[i];
}
```

```fig
a            2   3   4   5
left of i    1   2   6  24
right of i  60  20   5   1
result      60  40  30  24
```

## Difference arrays: the idea in reverse
Now the updates are ranges and the read comes once at the end: "add `v` to every index from `l` to `r`", many times, then print the array. Applying each update directly is O(n).

Instead record only where an update starts and stops mattering: `diff[l] += v` switches it on, `diff[r + 1] -= v` switches it off. One running total over `diff` then produces the final array.

```fig
6 zeros.  add 5 to 1..3, add 2 to 2..5

index     0   1   2   3   4   5   6
diff      0   5   2   0  -5   0  -2
running   0   5   7   7   2   2
```

`diff` has n + 1 slots so that `r + 1` is always a valid index. Each update costs two writes, however long its range is.

## Grids: the same idea in 2D
For rectangle sums in a grid, `pre[r][c]` holds the total of everything above and to the left of that point, with a padding row and column of zeros. A query combines four of those totals:

```fig
+-------+-------+
|   A   |   B   |
+-------+-------+
|   C   |   D   |
+-------+-------+

D = all - (A + B) - (A + C) + A
```

"All" is the total up to the bottom-right corner of D. Removing the strip above and the strip to the left takes A away twice, so it is added back once. Building the table uses the same four-corner rule, cell by cell.

## When to reach for it, and what it costs
- Many range sums on data that does not change.
- Count or measure subarrays with sum exactly `k`, especially with negatives.
- "Divisible by `k`" or "equal numbers of two kinds".
- An answer at `i` built from everything left of it and everything right of it.
- Many range updates followed by a single read: difference array.

What it gets confused with: a threshold on non-negative values (sum at least `s`) is a sliding window, with no dictionary (see {{sliding-window-shortest}}). The **largest** subarray sum is Kadane's algorithm, one pass in which each index either extends the previous run or starts a new one ({{dp-1d}} derives it), since there is no target to look up. Updates mixed in between queries need a Fenwick tree or a segment tree, because one change invalidates every later prefix. Those are trees of block sums (the whole array, each half, each quarter, down to single elements), so an update or a range sum touches only about log n stored values.

```fig
build the prefix array     O(n)
one range sum              O(1)
count or longest, sum k    O(n)
left and right sweeps      O(n)
m range updates + 1 read   O(n + m)
grid: build / query        O(R*C) / O(1)
extra space                O(n)
```

The dictionary can hold up to n + 1 different prefix values, which is where the O(n) space comes from. If the totals can pass about 2.1 billion, make `sum` and `pre` a `long`.
