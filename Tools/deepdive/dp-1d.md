## What dynamic programming actually is
Dynamic programming (DP) is not a data structure and not one specific algorithm. It is a way of making a slow recursive solution fast: **when a recursion keeps solving the same smaller problem over and over, solve each one once and remember the answer.**

The name is historical and tells you nothing. Think of it as recursion with a notebook.

Two things have to be true for it to work. **Overlapping subproblems**: the same smaller question gets asked many times. **Optimal substructure**: the answer to the big question can be built from the answers to the smaller ones. The next section shows both on a tiny example.

## Seeing the waste: climbing stairs
You climb a staircase of n stairs, taking 1 or 2 stairs per move. How many different ways are there to reach the top?

Think about the **last move**. You arrive on stair n either from stair n - 1 (a single) or from stair n - 2 (a double). Every way of reaching the top ends in exactly one of those two, so the count is the sum: ways(n) = ways(n - 1) + ways(n - 2). A formula like this, which builds an answer from smaller answers, is called a **recurrence**. There is one way to be on stair 0 (do nothing) and one way to reach stair 1.

```cs
long Ways(int n) {
    if (n <= 1) return 1;
    return Ways(n - 1) + Ways(n - 2);
}
```

This is correct and hopeless. Look at who calls whom for n = 5:

```fig
Ways(5)
  Ways(4)
    Ways(3)
      Ways(2)
      Ways(1)
    Ways(2)
  Ways(3)        <- already solved above
    Ways(2)      <- third time
    Ways(1)
```

`Ways(3)` is worked out twice and `Ways(2)` three times (the calls beneath each `Ways(2)` are left out). Those repeats are the overlapping subproblems. It gets worse fast: the number of calls grows by about 1.6 times for every extra stair, which is rounded to O(2^n). For n = 50 that is about 40 billion calls.

Yet there are only 51 **different** questions being asked: `Ways(0)` up to `Ways(50)`. Billions of calls, 51 distinct answers. That gap is what DP removes.

## Fix 1: memoization (top-down)
Keep the recursion and add the notebook. Before computing an answer, check whether it is already written down. After computing it, write it down. This is called **memoization**, and the notebook is the **memo**.

```cs
long Ways(int n, long[] memo) {
    if (n <= 1) return 1;
    if (memo[n] != 0) return memo[n];
    memo[n] = Ways(n - 1, memo)
            + Ways(n - 2, memo);
    return memo[n];
}
// first call: Ways(n, new long[n + 1])
```

Each of the n + 1 questions is now computed once, and computing one takes O(1) work on top of its sub-answers. That is O(n) time instead of exponential, for the price of an O(n) array.

Here 0 can mean "not computed yet" because every real answer is at least 1. When 0 is a possible answer, fill the memo with -1 first.

It is called top-down because you start from the question you want, n, and recurse down toward the base cases.

## Fix 2: tabulation (bottom-up)
Turn it around. Start from the base cases and fill an array upward with a loop, in an order where everything a cell needs is already there. The array is conventionally named `dp`, and this style is called **tabulation**.

```cs
long Ways(int n) {
    if (n <= 1) return 1;
    var dp = new long[n + 1];
    dp[0] = 1;
    dp[1] = 1;
    for (int i = 2; i <= n; i++) {
        dp[i] = dp[i - 1] + dp[i - 2];
    }
    return dp[n];
}
```

```fig
i      0  1  2  3  4  5
dp[i]  1  1  2  3  5  8
```

Same answers, no recursion, no risk of overflowing the call stack on a large n. This is the form the lesson's template uses and the one interviewers usually want to end up with.

Memoization is often easier to **find**: write the plain recursion, then add the cache. Tabulation is easier to **tune**: the fill order is in plain sight, so you can see which cells are still needed and drop the rest (shown below). Both are dynamic programming and both have the same time cost. A good interview path is: say the recursion, point out the repeated work, then write the table.

## The five questions behind every DP
Every DP solution answers the same five questions. Say them out loud, in this order.

- **State**: what does `dp[i]` mean, as one plain sentence? ("The number of ways to reach stair i.")
- **Recurrence**: how is `dp[i]` built from smaller states? Find it by asking what the **last decision** was.
- **Base cases**: which states cannot use the recurrence because nothing smaller exists?
- **Order**: which direction do I fill so that everything I read is already filled in?
- **Answer**: which cell, or which combination of cells, is the result?

The state sentence comes first for a reason. If you cannot say what `dp[i]` means, the recurrence, the base cases and the final answer will all be guesses. And if you change the meaning of `dp[i]`, all four other answers change with it.

## A real decision: house robber
Houses in a row hold money: `a = [2, 7, 9, 3, 1]`. You may not take from two houses that are next to each other. What is the most you can take?

Simple rules fail. "Take every other house" gives 3 on `[2, 1, 1, 2]`, where taking the two ends gives 4. The choice at one house changes what is allowed at the next, which is the signature of DP. Now the five questions.

**State**: `dp[i]` is the most money you can take from the first i houses. **Last decision**: what happens to house i? Skip it and you keep `dp[i - 1]`. Take it and you get its money plus the best from the first i - 2 houses, because house i - 1 is now off limits. The better of the two wins.

**Base cases**: `dp[0] = 0` (no houses) and `dp[1] = a[0]`. **Order**: left to right. **Answer**: `dp[n]`.

```fig
a     =      2   7   9   3   1
i     =  0   1   2   3   4   5
dp[i] =  0   2   7  11  11  12

dp[3] = max(skip, take)
      = max(dp[2], dp[1] + 9)
      = max(7, 11) = 11
answer = dp[5] = 12   (take 2, 9, 1)
```

Notice the index shift. `dp` has n + 1 cells because `dp[0]` stands for "no houses at all", so house number i lives at `a[i - 1]`. That is why the recurrence, written as code, is `dp[i] = Math.Max(dp[i - 1], dp[i - 2] + a[i - 1])`. This shift by one is the most common source of DP bugs, and it is worth a comment in your code.

## Shrinking the table
In both examples `dp[i]` reads only the two cells before it. Then the full array is unnecessary: two variables that slide along are enough, and the space drops from O(n) to O(1).

```cs
long Ways(int n) {
    long prev2 = 1, prev1 = 1;
    for (int i = 2; i <= n; i++) {
        long cur = prev1 + prev2;
        prev2 = prev1;
        prev1 = cur;
    }
    return prev1;
}
```

`prev1` plays the part of `dp[i - 1]` and `prev2` of `dp[i - 2]`. The order of the two assignments matters: copy `prev1` into `prev2` before overwriting `prev1`.

Do this only after the table version is right, and say that you are doing it. It is an optimisation of a working answer, not the place to start. It also has a price: without the table you can no longer tell which choices produced the answer.

## Follow-up: which houses were taken?
A common follow-up is to return the choices, not only the total. The table already holds them. Walk it backwards from `dp[n]` and redo the comparison the recurrence made.

If `dp[i] == dp[i - 1]`, skipping house i was at least as good: move to i - 1. Otherwise house i was taken: record it and move to i - 2, because house i - 1 could not have been used. Stop when i reaches 0 or below.

```fig
a     =      2   7   9   3   1
i     =  0   1   2   3   4   5
dp[i] =  0   2   7  11  11  12

i=5: 12 != dp[4]=11  take house 5 (1)
i=3: 11 != dp[2]=7   take house 3 (9)
i=1:  2 != dp[0]=0   take house 1 (2)
taken: 2 + 9 + 1 = 12
```

The same walk-back works for any DP: start at the answer cell and follow the branch that won. It needs the full table, which is the reason not to shrink to two variables too early.

## When dp[i] has to look further back
Not every state depends on just its two neighbours. Sometimes the last decision has many options and `dp[i]` must try every earlier position.

**Longest increasing subsequence**: pick numbers from the array, keeping their order, so that each is larger than the one before; make the selection as long as possible. Here the useful state is "`dp[i]` is the length of the longest such selection that **ends exactly at index i**". Any earlier index j with `a[j] < a[i]` can be extended by `a[i]`, so `dp[i]` is 1 plus the best such `dp[j]`, or just 1 if there is none.

```fig
a     = 10   9   2   5   3   7
dp[i] =  1   1   1   2   2   3

dp[5]: 7 can follow 2, 5 or 3
       best is dp[3] + 1 = 3
answer = largest cell = 3  (2, 5, 7)
```

Two things changed. Each cell scans all earlier cells, so the cost is n states times O(n) work: O(n^2). And because the state says "ends at i", the answer is the **largest value in the table**, not the last cell.

A state that ends exactly at i does not always need a scan. **Maximum subarray** asks for the largest sum of a run of adjacent elements (at least one). Let `dp[i]` be the best sum of a run that ends exactly at index i. Either extend the run that ended at i - 1, or, if that run's sum is negative and would only drag this one down, start again at `a[i]`: `dp[i] = max(a[i], dp[i - 1] + a[i])`. That is O(1) work per cell, O(n) in total, and it is known as Kadane's algorithm.

```fig
a     =  4  -5   3   2  -1
dp[i] =  4  -1   3   5   4

dp[2]: run so far is -1, start again: 3
answer = largest cell = 5   (3 + 2)
```

Those are the two families of 1D state. "Best using the first i items" puts the answer in the last cell. "Best ending exactly at i" needs the best over all cells.

## How to recognise a DP problem
- It asks for a **count** of ways, a **largest or smallest** total, or **whether something is possible**. It does not ask you to list every solution (that is backtracking, the search taught in {{backtracking-basic}}).
- At each step you make a choice, and the choice changes what you may do later, so grabbing the best-looking option now can be wrong (that rules out the one-pass method of {{greedy-sort}}).
- Your brute force is a recursion that gets called with the same arguments again and again. The arguments that change **are** the state. One changing index means a 1D table.

The cost follows from one formula: **time = number of states x work per state**. Stairs and house robber have n states with O(1) work each, O(n). Longest increasing subsequence has n states with an O(n) scan each, O(n^2). Space is the size of the table, unless only the last few cells are ever read.
