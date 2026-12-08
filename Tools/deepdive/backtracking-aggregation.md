## One value, not a list
{{backtracking-basic|Basic backtracking}} lists every solution. Many questions want less: **how many** ways are there, **is there** any way, what is the **fewest** (or cheapest, or longest). Listing everything just to count it is wasteful, and for large inputs impossible, because the number of solutions grows exponentially.

One example for the whole page: a staircase with 5 stairs, and each move climbs 1 or 3 of them. How many different sequences of moves land exactly on stair 5? There are 4: `1+1+1+1+1`, `1+1+3`, `1+3+1` and `3+1+1`.

The idea: walk the same decision tree, but let every call **return a value** for its part of the tree instead of writing into a shared list. That combined value is the **aggregate**: a sum, an "any", a minimum.

## Each call answers for its subtree
In the tree below each node is the stair you are standing on, called `start`. Each branch is a move of 1 or 3. Reaching stair 5 is a finished climb.

```fig
              0
           /     \
          1       3
        /   \     |
       2     4    4
      / \    |    |
     3   5   5    5
     |
     4
     |
     5
```

A **subtree** is a node plus everything below it. Give the call a meaning: `Count(start)` is the number of ways to finish from `start`. Standing on stair 5 is one finished way, so it returns 1. That is the **base case**, the call that answers without recursing. Every other node adds up what its children return.

```fig
Count(5) = 1  (finished)
Count(4) = Count(5)            = 1
Count(3) = Count(4)            = 1
Count(2) = Count(3) + Count(5) = 2
Count(1) = Count(2) + Count(4) = 3
Count(0) = Count(1) + Count(3) = 4
```

```cs
int Count(int start, int n, int[] steps) {
    if (start == n) return 1;
    int ans = 0;
    foreach (int len in steps) {
        if (start + len > n) continue;
        ans += Count(start + len, n, steps);
    }
    return ans;
}
```

`Count(0, 5, new[] { 1, 3 })` returns 4. There is no `path` and nothing to undo. The choice lives in the argument `start + len`, and arguments disappear by themselves when the call returns.

## Count, any, best: three small changes
The tree and the loop stay. Three things change: what a finished solution is worth, what `ans` starts as, and how a child's answer is folded in.

```fig
question  at end  ans starts  combine
how many  1       0           +=
any way   true    false       ||
fewest    0       MaxValue    Math.Min
```

On the staircase: how many is 4, any way is `true`, fewest moves is 3. For "any", return `true` the moment one child succeeds. "Fewest" has the most traps, so here it is in full:

```cs
int Fewest(int start, int n, int[] steps) {
    if (start == n) return 0;
    int ans = int.MaxValue;
    foreach (int len in steps) {
        if (start + len > n) continue;
        int sub = Fewest(start + len, n, steps);
        if (sub != int.MaxValue) {
            ans = Math.Min(ans, sub + 1);
        }
    }
    return ans;
}
```

`int.MaxValue` is a **sentinel**: a special value meaning "no way from here". The `if` guards it, because `int.MaxValue + 1` wraps around to a negative number that would win every `Math.Min`.

Dead ends are real. With one step size, 2, and 3 stairs, stair 2 has no legal move: the count is 0, "any" is `false`, and fewest returns the sentinel.

## The waste: one subtree, many times
Look at the tree again. Stair 4 appears three times and stair 3 twice. Each time, the code works through the whole subtree from scratch, although the answer cannot differ: `Count(4)` depends on the number 4 and on nothing about how you got there.

```fig
stairs   ways         calls made
  5      4            12
 10      28           87
 20      1,278        4,022
 30      58,425       183,915
 40      2,670,964    8,407,924
```

From 10 stairs on, every 10 more multiply the work by about 46. That is exponential growth, and it comes entirely from repeating subtrees.

## Memoisation: remember each answer
**Memoisation** means keeping a table, the **memo**, of answers already worked out. Before doing the work, look in the table. After doing it, write the result in. The **state** is the set of arguments the answer depends on, here only `start`, and the state is the table's key.

```cs
int Count(int start, int n,
          int[] steps, int[] memo) {
    if (start == n) return 1;
    if (memo[start] != -1) {
        return memo[start];     // seen before
    }
    int ans = 0;
    foreach (int len in steps) {
        if (start + len > n) continue;
        ans += Count(start + len, n,
                     steps, memo);
    }
    memo[start] = ans;          // remember
    return ans;
}
```

The memo is `new int[n]` filled with -1 by `Array.Fill(memo, -1)`. -1 means "not computed yet". 0 cannot be that marker, because 0 is a real answer at a dead end. Here are the calls for 5 stairs, in the order they finish:

```fig
call      result    memo[0..4]
Count(5)  base 1    -1 -1 -1 -1 -1
Count(4)  store 1   -1 -1 -1 -1  1
Count(3)  store 1   -1 -1 -1  1  1
Count(5)  base 1
Count(2)  store 2   -1 -1  2  1  1
Count(4)  hit 1
Count(1)  store 3   -1  3  2  1  1
Count(3)  hit 1
Count(0)  store 4    4  3  2  1  1
```

Each **hit** replaces a whole subtree with one array read. That is 9 calls instead of 12 here, and 79 instead of 8,407,924 for 40 stairs. Each stair is now computed once, so the cost is (number of states) x (work for one state): n stairs times k step sizes, O(n * k).

Recursion plus a memo is called **top-down dynamic programming**.

## What belongs in the memo key
A memo is only correct if a call's result depends on **nothing but the key**. The test: can two calls with the same key ever deserve different answers? If yes, the key is missing something.

- One thing decides the rest (a position, an amount left): an array indexed by it.
- Two things decide it (a position and a running sum): both go in the key, as a 2D array or a `Dictionary<(int, int), int>`.
- The exact set of items used so far decides it (the cells a grid path has visited): too many states to store. That is plain backtracking again.

This is also why aggregation code passes its state in arguments and has no shared `path`: a shared list is hidden state the key would not capture.

The state also decides whether order counts. The staircase counts `1+1+3` and `3+1+1` separately, because every call may use every step size. To count each **combination** once (how many sets of coins make an amount), pass a `start` index as basic backtracking does, so a call cannot go back to earlier coins, and put it in the key. Coins 1, 2 and 5 make 5 in 9 ordered ways but only 4 combinations.

## From the memo to a table
Look at the finished memo: `4 3 2 1 1`. Every entry was computed from entries to its **right**. So the same table can be filled by a plain loop from right to left, with no recursion at all:

```cs
long[] ways = new long[n + 1];
ways[n] = 1;
for (int i = n - 1; i >= 0; i--) {
    foreach (int len in steps) {
        if (i + len <= n) {
            ways[i] += ways[i + len];
        }
    }
}
```

```fig
i        0  1  2  3  4  5
ways[i]  4  3  2  1  1  1
```

This is **bottom-up dynamic programming**: the same states and the same formula, in an order you choose instead of the order the recursion finds. The dynamic programming lessons, starting with {{dp-1d}}, pick up from here. In an interview, write the recursion, add the memo, and convert only if asked. Counts grow fast, hence `long`.

## The same shape on a string
Most interview versions cut a string into pieces instead of climbing stairs. `start` is an index into the string, a "step" is the next piece, and the base case is reaching the end.

Decode Ways: digits stand for letters, 1 for A up to 26 for Z. A piece is one digit or two, may not begin with 0 and may not exceed 26. For `"1203"`:

```fig
start  rest   piece: ways after   ways
4      (end)  finished            1
3      3      "3": 1              1
2      03     begins with 0       0
1      203    "2": 0, "20": 1     1
0      1203   "1": 1, "12": 0     1
```

Each piece is shown with the number of ways to decode what follows it, read from the row for `start + 1` or `start + 2` above. One decoding exists: 1, 20, 3. Row 2 is a real answer of 0, the reason the "not computed" marker has to be -1.

## A yes/no search that still has to undo
Not every one-value question fits a memo. Partition to K Equal Sum Subsets: can a list of positive numbers be split into `k` groups that all have the same sum? Each group must reach `t`, the total divided by `k`. Think of `k` buckets and give each number, in turn, a bucket. A shared array `sums` holds the bucket totals. `Dfs(i)` answers "can `a[i]` and everything after it be placed?", so the aggregate is **any**.

```cs
bool Dfs(int[] a, int i, int[] sums, int t) {
    if (i == a.Length) return true;
    for (int b = 0; b < sums.Length; b++) {
        if (sums[b] + a[i] > t) continue;
        if (b > 0 && sums[b] == sums[b - 1]) {
            continue;
        }
        sums[b] += a[i];
        if (Dfs(a, i + 1, sums, t)) return true;
        sums[b] -= a[i];
    }
    return false;
}
```

The answer for `i` also depends on `sums`, and the possible bucket contents are far too many to use as a key. So there is no memo, and `sums` is shared state that must be restored exactly: the frame added `a[i]`, so it subtracts `a[i]`. Setting the bucket to 0 would also wipe out numbers that earlier frames put there. After a `true` no undo is needed, because the search is over.

The base case does not inspect `sums`. No bucket ever exceeds `t` and together they hold k * t, so once every number is placed each bucket is exactly `t`.

```fig
a = [4,4,3,3,2,2], k = 2, t = 9

step                  sums
4 into bucket 0       [4, 0]
4 into bucket 0       [8, 0]
3 into bucket 1       [8, 3]
3 into bucket 1       [8, 6]
2 into bucket 1       [8, 8]
last 2 fits nowhere   false
undo 2, 3 and 3       [8, 0]
undo the second 4     [4, 0]
4 into bucket 1       [4, 4]
3 into bucket 0       [7, 4]
3 into bucket 1       [7, 7]
2 into bucket 0       [9, 7]
2 into bucket 1       [9, 9]  true
```

Without pruning (skipping branches that cannot contain an answer) the tree has k^n leaves: n numbers, each with k buckets to choose from. Four prunings make it practical, and each is safe for a reason:

- Return `false` at once if the total is not divisible by k or the largest number exceeds `t`: no split can exist.
- Skip a bucket the number would overflow. All numbers are positive, so a bucket above `t` can never come back down.
- Skip a bucket whose sum equals the previous bucket's. The two are interchangeable, so it would repeat a search that already failed.
- Place large numbers first. The order of placing does not change which splits exist, and a big number fits in few buckets, so dead ends usually show up near the top of the tree.

The first and last of these belong to the caller:

```cs
bool CanSplit(int[] a, int k) {
    int total = 0;
    foreach (int x in a) total += x;
    if (total % k != 0) return false;
    int t = total / k;
    Array.Sort(a);
    Array.Reverse(a);        // largest first
    if (a[0] > t) return false;
    return Dfs(a, 0, new int[k], t);
}
```

Measured: `[5,5,5,4,4,4,3]` into 3 groups (impossible) takes 271 calls of `Dfs` without the equal-sum skip and 26 with it. The numbers 1 to 12 into 3 groups take 108 calls in ascending order and 13 with the largest first.

## Recognising it, and the look-alikes
- "How many ways", "is it possible", "fewest", "cheapest", "longest": one value is wanted.
- The answer is built by taking a next piece, and what remains is a smaller copy of the same problem.
- Different routes reach the same remaining problem, so a memo pays off.
- Large limits (length 1,000 or more) rule out listing.

If every solution must be printed, a count per state cannot rebuild them: use {{backtracking-basic|basic backtracking}}. If one local rule is provably safe, a greedy rule ({{greedy-sort}}) needs no search. If the task is the fewest moves between states that can loop back to an earlier state, use breadth-first search ({{bfs-graph}}), because a memoised recursion needs states that only move forward.

## Costs to know by heart
```fig
no memo                exponential
with memo              states * work
stairs, k step sizes   O(n * k) time
memo and call stack    O(n) space
bottom-up table        O(n), no stack
key misses some state  wrong answers
k buckets, no memo     O(k^n) worst case
```
