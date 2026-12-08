## The knapsack question
You have a bag that holds a limited weight (its **capacity**) and a list of items, each with a weight and a value. Each item is either taken or left. Which items give the most value without going over the capacity?

Trying every combination is 2 choices per item: 2^n combinations, which is over a million at 20 items. Simple rules fail too. Taking the best value per unit of weight first looks sensible, but with capacity 10 and items (weight 6, value 30), (5, 20), (5, 20) it grabs the first item, fits nothing else and scores 30, while the two smaller items score 40.

"Knapsack style" covers far more than bags. The shape to recognise is: **pick numbers from a list so that the picks add up to, or stay within, a total.** Splitting an array into two equal halves, making change with coins, and reaching a target sum are all this problem wearing different clothes.

If the words state, recurrence and base case are new, read the step-by-step part of the {{dp-1d}} lesson first.

## The state: what the future needs to know
Decide the items one at a time, in order. After the first few decisions, what do the remaining decisions depend on? Not **which** items you took. Only **how much capacity is left**. Two different sets of picks that used the same weight leave you in exactly the same position, so only the better one is worth remembering.

That gives the state. `dp[i, w]` is the best value using only the first i items with capacity w. The last decision is item i (weight `wt`, value `val`):

- **Skip it**: the answer is whatever the first i - 1 items could do, `dp[i - 1, w]`.
- **Take it** (only if `wt <= w`): its value, plus the best the earlier items can do with the capacity that remains, `dp[i - 1, w - wt] + val`.

Keep the larger. Base case: with no items the value is 0 for every capacity.

```fig
items (weight, value):
   (2, 3)  (3, 4)  (4, 6),  capacity 5

capacity w    0  1  2  3  4  5
no items      0  0  0  0  0  0
+ (2, 3)      0  0  3  3  3  3
+ (3, 4)      0  0  3  4  4  7
+ (4, 6)      0  0  3  4  6  7

row (3, 4), w = 5:
   skip = 3
   take = row above at w = 2, plus 4 = 7
answer: bottom right = 7
```

As code, with row i standing for item i, whose weight is `wt[i - 1]` because row 0 means "no items":

```cs
var dp = new int[n + 1, cap + 1];
for (int i = 1; i <= n; i++) {
    for (int w = 0; w <= cap; w++) {
        dp[i, w] = dp[i - 1, w];       // skip
        if (wt[i - 1] <= w) {          // take
            dp[i, w] = Math.Max(dp[i, w],
                dp[i - 1, w - wt[i - 1]]
                + val[i - 1]);
        }
    }
}
return dp[n, cap];
```

Each row is "the same question, now allowed one more item". Every cell reads only the row **above** it: straight up for skip, up and to the left for take. That detail drives everything in the next section.

## From the table to a single row
Since a row needs only the row above, keep just one array `dp[w]` and update it in place for each item. `dp[w]` before the update is "skip"; `dp[w - wt] + val` is "take".

There is one trap. The take option must read the **old** `dp[w - wt]`, from before this item was considered. If the loop runs left to right, `dp[w - wt]` has already been updated for this item, so the item gets used twice. Running right to left reads only cells that are still old.

```fig
one item (weight 2, value 3), capacity 5
start:  0 0 0 0 0 0

right to left: the item is used once
  w=5: dp[3] + 3 = 3
  w=4: dp[2] + 3 = 3
  w=3: dp[1] + 3 = 3
  w=2: dp[0] + 3 = 3
  result  0 0 3 3 3 3

left to right: the item is reused
  w=2: dp[0] + 3 = 3
  w=3: dp[1] + 3 = 3
  w=4: dp[2] + 3 = 6   <- dp[2] is new
  w=5: dp[3] + 3 = 6
  result  0 0 3 3 6 6
```

A bag of capacity 5 cannot hold value 6 from a single item of weight 2. The left-to-right version quietly took it twice. So when each item may be used **at most once** (called **0/1 knapsack**), the capacity loop runs **downwards**. That is the first function in the lesson's template.

## Follow-up: which items were taken?
The single row gives the best value but forgets how it was reached. If you are asked **which** items, keep the full table and walk it backwards from the bottom-right cell. A cell equal to the cell above it means the item was skipped. A different value means the item was taken: record it and move left by its weight.

```fig
table above, start bottom right (w = 5)

row (4, 6): 7 = 7 above   skipped
row (3, 4): 7 != 3 above  taken, w = 2
row (2, 3): 3 != 0 above  taken, w = 0

taken: (3, 4) and (2, 3), value 7
```

## When reuse is the point: unlimited items
Now change the rules: every item is available as many times as you like. Coins are the standard case: there is no limit on how many 5s you use. This is the **unbounded** knapsack.

The left-to-right loop that was a bug a moment ago is now exactly right. Reading a `dp[a - coin]` that already includes this coin is how "use it again" is expressed. In table terms, take now reads the **current** row instead of the row above. The whole difference between the two families is the direction of one loop: **down for at most once, up for unlimited.**

Fewest coins to make an amount: `dp[a]` is the fewest coins that add up to a. Base case `dp[0] = 0`. Every other amount starts as "impossible", stored as a number larger than any real answer. `amount + 1` works, because the worst real answer is `amount` coins of value 1.

```fig
coins [1, 3, 4], amount 6
(- means not reachable yet)

amount a   0  1  2  3  4  5  6
start      0  -  -  -  -  -  -
coin 1     0  1  2  3  4  5  6
coin 3     0  1  2  1  2  3  2
coin 4     0  1  2  1  1  2  2

coin 3, a = 6: min(6, dp[3] + 1) = 2
   dp[3] = 1 already holds one 3

answer dp[6] = 2    (3 + 3)
```

Taking the biggest coin first would give 4 + 1 + 1, three coins. The table finds 3 + 3. That is why coin change is DP and not greedy for arbitrary coin values. The second function in the lesson's template is this loop.

## Three questions, one loop
The same loop answers three different questions. Only the operation and the starting value of `dp[0]` change.

```fig
best value       start: dp[0] = 0
   dp[w] = max(dp[w], dp[w - wt] + val)

is it possible   start: dp[0] = true
   dp[w] = dp[w] || dp[w - wt]

how many ways    start: dp[0] = 1
   dp[w] += dp[w - wt]
```

`dp[0]` is "the answer when the target is zero". The best value of nothing is 0. Reaching a sum of 0 is possible: take nothing. And there is exactly **one** way to make 0, the empty selection, which is why counting starts from 1 and not 0. Starting a count at 0 leaves the whole table at 0.

Here is the yes-or-no version, known as **subset sum**: can some of the numbers add up to exactly the target? Each number may be used once, so the loop runs downwards.

```cs
bool CanSum(int[] nums, int target) {
    var dp = new bool[target + 1];
    dp[0] = true;
    foreach (int x in nums) {
        for (int w = target; w >= x; w--) {
            dp[w] = dp[w] || dp[w - x];
        }
    }
    return dp[target];
}
```

```fig
nums [3, 5, 2], target 7

sums that can be made so far
start    {0}
after 3  {0, 3}
after 5  {0, 3, 5}        (8 is over 7)
after 2  {0, 2, 3, 5, 7}

dp[7] is true: 5 + 2
```

`dp[w] |= dp[w - x]` is a shorter way to write the same line. The loop condition `w >= x` does two jobs: it stops before `w - x` goes negative, and it skips capacities the item cannot fit in.

## Counting: combinations versus orderings
When you count ways with unlimited items, there are two loops and their nesting order changes the question being answered. This is asked often and gets confused often.

**Items outside, amount inside** counts **combinations**: 1 + 2 and 2 + 1 are the same way. All uses of the first coin are settled before the second coin is even looked at, so coins can only appear in one fixed order and each mix is counted once.

**Amount outside, items inside** counts **orderings** (ordered sequences, loosely called permutations): for each amount, any coin may be the last one added, so 1 + 2 and 2 + 1 are counted separately.

```cs
// Combinations: coins outside
foreach (int coin in coins) {
    for (int a = coin; a <= amount; a++) {
        dp[a] += dp[a - coin];
    }
}

// Orderings: amount outside
for (int a = 1; a <= amount; a++) {
    foreach (int coin in coins) {
        if (coin <= a) dp[a] += dp[a - coin];
    }
}
```

```fig
coins [1, 2], amount 3, dp[0] = 1

coins outside (combinations)
   after coin 1   dp = 1 1 1 1
   after coin 2   dp = 1 1 2 2
   1+1+1, 1+2          -> 2 ways

amount outside (orderings)
   dp[1] = dp[0]          = 1
   dp[2] = dp[1] + dp[0]  = 2
   dp[3] = dp[2] + dp[1]  = 3
   1+1+1, 1+2, 2+1     -> 3 ways
```

In an interview, ask which one is wanted: "does the order of the coins matter?" Then pick the nesting to match.

## Knapsack in disguise
Many problems never mention a bag. Translate them into "pick numbers that add up to a total", then choose the loop direction and the operation.

- **Split an array into two parts with equal sums**: possible only if the total is even, and then it is subset sum with target = total / 2.
- **Fewest coins for an amount**, or **number of ways to make an amount**: unlimited items, minimum or count.
- **Put + or - in front of each number to reach a target**: call the sum of the numbers given a plus P and the rest N. P - N = target and P + N = total, so P = (total + target) / 2. Count the subsets that sum to P.
- **Split into two groups whose sums are as close as possible**: find every reachable sum up to total / 2 and take the largest.

```fig
at most once each   w runs DOWN
unlimited copies    w runs UP

best value       max   dp[0] = 0
fewest items     min   others = big
is it possible   ||    dp[0] = true
how many ways    +=    dp[0] = 1
```

## What it costs, and when it stops working
Each of the n items sweeps the capacity axis once, doing O(1) work per cell: **O(n * W) time** and, with the single row, **O(W) space**, where W is the capacity or target.

Notice that W is a **value** in the input, not the length of anything. A target of 10,000 is a small table. A target of 1,000,000,000 is an array you cannot allocate, even though the input still looks tiny. This is why the cost is called pseudo-polynomial, and why you should read the constraints before choosing this approach.

It also needs whole-number weights, because they are used as array indexes. If the target is huge but there are only about 20 items, trying all 2^n subsets is the better route.

Counts grow quickly. If the number of ways could exceed about two billion, declare the table as `long[]`.
