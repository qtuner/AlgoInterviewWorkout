## What greedy means
Many problems ask for the best selection or arrangement: the most meetings that fit in one room, the fewest boats that carry everyone. The method that always works is to try every combination. Each item is either in or out, so n items give 2^n subsets to check (the {{backtracking-basic}} lesson shows how to list them).

A **greedy** algorithm does something much cheaper. It builds the answer one step at a time, at each step takes the option that looks best **right now** by one simple rule, and never goes back on a choice. No search, no undo.

When it works it is fast: usually one sort and one pass, O(n log n). The catch is that "looks best right now" is often wrong for the whole problem. So a greedy solution has two parts: the rule, and the reason the rule is **safe**. Interviewers ask for the second part.

## Tempting rules that fail
The running example: meetings are half-open ranges `[start, end)`, so a meeting may begin exactly when another ends. You have one room and want to hold as many meetings as possible. Three rules sound reasonable. Try each on a small hostile input.

Rule 1, **earliest start first**:

```fig
0  1  2  3  4  5  6  7  8  9  10
|-----------------------------| [0,10)
   |-----| [1,3)
            |-----| [4,6)
```

It takes `[0,10)`, which blocks the other two: 1 meeting, where 2 were possible.

Rule 2, **shortest first**:

```fig
0  1  2  3  4  5  6  7  8  9  10
   |-----------| [1,5)
            |--------| [4,7)
                  |-----------| [6,10)
```

It takes `[4,7)`, the shortest, which collides with both neighbours: again 1 instead of 2.

Rule 3, **earliest end first**, gets 2 on both inputs, and it turns out to be right on every input. The habit to take away: one small counterexample kills a greedy rule, so spend a minute trying to break yours before you code it.

## Earliest end first, traced
Sort the meetings by end time. Walk through them once and keep a meeting when it starts at or after the end of the last one you kept. One variable, `end`, is the entire memory of the algorithm.

In the table, `test` compares the meeting's start with `end`, and `count` and `end` are the values after that step.

```fig
sorted by end:
[1,4) [3,5) [0,6) [5,7) [6,10) [8,11)

cur     test     action  count  end
[1,4)   first    keep    1      4
[3,5)   3 < 4    skip    1      4
[0,6)   0 < 4    skip    1      4
[5,7)   5 >= 4   keep    2      7
[6,10)  6 < 7    skip    2      7
[8,11)  8 >= 7   keep    3      11
```

The answer is 3. Sorting the same meetings by start would keep `[0,6)` first and finish with 2. The lesson's template is exactly this loop. It starts `end` at `int.MinValue` so the first meeting always passes the test.

## Why it is safe: the exchange argument
An **exchange argument** is the standard proof for a greedy rule. Take any best possible answer. Show that you can swap one of its choices for the greedy choice and it stays valid and no worse. Then some best answer agrees with the greedy, so the greedy choice cost nothing.

Here the greedy choice is G, the meeting that ends first of all. Take any best schedule and call its first meeting F. If F is G there is nothing to do. Otherwise G ends no later than F, because G ends first of all. Swap F out and G in:

```fig
G      |----|
F        |-------|
rest               |---|  |-----|
```

Everything else in the schedule starts at or after the end of F, so it also starts at or after the end of G. G fits, and the schedule still has the same number of meetings. So a best schedule that contains G exists.

Now throw away every meeting that overlaps G. What remains is the same problem, smaller, and the same argument says its earliest end is safe too. That repetition is the loop.

Notice which fact carried the swap: G **ends no later**. Starting earlier or being shorter gives no such guarantee, and that is exactly why rules 1 and 2 broke.

In an interview the whole proof is two sentences: "I sort by end time. The meeting that ends first can replace the first meeting of any best schedule without causing a clash, so taking it never costs me a meeting."

## Sorting in C#
The sort is what puts the safe choice next in line, so you need to write a custom one without hesitation.

```cs
int[] w = { 4, 1, 5 };
Array.Sort(w);            // 1, 4, 5

int[][] iv = {
    new[] { 0, 6 },
    new[] { 1, 4 },
};
Array.Sort(iv,
    (a, b) => a[1].CompareTo(b[1]));
// iv[0] is now { 1, 4 }
```

The lambda is a **comparer**. Given two items it returns a negative number when `a` belongs first, a positive number when `b` belongs first, and 0 for a tie. `x.CompareTo(y)` returns exactly that for numbers and strings.

- Smallest first: `a[1].CompareTo(b[1])`. Largest first: swap them, `b[1].CompareTo(a[1])`.
- Do not write `a[1] - b[1]`. It overflows when the values are far apart, and the sort goes wrong silently.
- `Array.Sort` sorts in place in O(n log n). Items that tie may end up in any order.

## Pattern: pair the extremes
Each boat carries at most two people and at most `limit` weight. Carry everyone in the fewest boats. Sort the weights and put an index at each end: `l` at the lightest, `r` at the heaviest.

The heaviest person has to ride in some boat. If the lightest person fits beside them, pair the two. If not, nobody fits beside them, so they ride alone. Either way `r` moves in by one and a boat is used. `l` moves only after a pairing.

```fig
sorted w = [1, 2, 4, 5, 5], limit 6

l  r  w[l]+w[r]  action       boats
0  4  1+5 = 6    pair         1
1  3  2+5 = 7    5 alone      2
1  2  2+4 = 6    pair         3
```

The exchange argument: suppose a best answer puts the heaviest with someone else, x, and the lightest with y. Re-pair them as (heaviest, lightest) and (x, y). The first boat fits, we just checked. The second fits because y weighs no more than the heaviest, and x already fitted next to the heaviest. Same number of boats, so the greedy pairing lost nothing.

## Pattern: order by a pairwise rule
Sometimes nothing is selected and the whole answer is an **order**. Arrange `[10, 2, 9]` so the digits, read as one number, are as large as possible. Sorting by value, largest first, gives 10, 9, 2 and the poor result 1092. Compare two pieces by what they produce: `a` goes before `b` when the text `a + b` is larger than `b + a`.

```fig
2 vs 10:   "210" > "102"   2 first
9 vs 2:    "92"  > "29"    9 first
9 vs 10:   "910" > "109"   9 first

order: 9, 2, 10    result "9210"
```

This is the exchange argument in its plainest form. If two neighbours are in the wrong order, swapping them makes the whole number larger. So the best arrangement has no such pair, and that is what the sort delivers.

## Two more shapes: a difference, no sort
**Sort by a difference.** 2n people must be split evenly between city A and city B, and each person has a price for each city. Minimise the total. Sort by `costA - costB`, how much more A costs than B for that person. The first half fly to A, the rest to B.

```fig
cost (A, B)   A - B
(10, 50)      -40    fly to A
(40, 45)       -5    fly to A
(30, 20)       10    fly to B
(90, 20)       70    fly to B

total 10 + 40 + 20 + 20 = 90
```

The exchange: if someone sent to A has a larger difference than someone sent to B, swapping their cities lowers the total.

**No sort at all.** `a[i]` is the longest jump allowed from index `i`. Can you get from index 0 to the last index? The array order is the walking order, so nothing is sorted. Keep `far`, the farthest index reachable so far, starting at 0. If `i` is beyond `far` you are stuck. Otherwise `far = Math.Max(far, i + a[i])`.

```fig
a = [3, 2, 1, 0, 4]

i  a[i]  i <= far  far after
0  3     yes       3
1  2     yes       3
2  1     yes       3
3  0     yes       3
4  4     no        stuck: false
```

One number is enough because a jump may be shorter than its maximum: every index up to `far` is reachable, so only the farthest matters.

## Running totals: stock rises, gas station
Two more with no sort. The input order is time, or a route, and one running number carries the pass.

**Stock profit, unlimited trades.** `p[i]` is the price on day `i`. Buy and sell as often as you like, holding at most one share at a time. The rule: add up every positive day-to-day rise, `p[i] - p[i - 1]`.

```fig
p = [7, 1, 5, 3, 6, 4]

day  price  change  profit
1    1      -6      0
2    5      +4      4
3    3      -2      4
4    6      +3      7
5    4      -2      7
```

Why it is safe: holding from day `i` to day `j` earns `p[j] - p[i]`, which is exactly the sum of the daily changes in between. So any plan earns the changes on the days it holds through, and nothing beats taking every positive change and no negative one. Each rise can be taken on its own: buy yesterday, sell today.

If only **one** trade is allowed it is a different problem: track the lowest price so far and the best `p[i] - min`. Here that gives 5 (buy at 1, sell at 6), not 7.

**Gas station.** Stations sit on a circular route. Station `i` supplies `gas[i]`, and driving on to the next station costs `cost[i]`. Return a start from which the full loop can be completed, or -1. Let `d = gas[i] - cost[i]`, the net gain of passing station `i`. Keep `tank` for the current attempt and `total` for the whole route. When `tank` goes negative the attempt is dead: restart at `i + 1` with an empty tank.

```cs
int StartStation(int[] gas, int[] cost) {
    int total = 0, tank = 0, start = 0;
    for (int i = 0; i < gas.Length; i++) {
        int d = gas[i] - cost[i];
        total += d;
        tank += d;
        if (tank < 0) {
            start = i + 1;
            tank = 0;
        }
    }
    return total >= 0 ? start : -1;
}
```

```fig
gas  = [2, 5, 1, 4, 3]
cost = [3, 4, 4, 2, 2]

i  d   tank  reset        total
0  -1  -1    start = 1    -1
1  +1   1                  0
2  -3  -2    start = 3    -3
3  +2   2                 -1
4  +1   3                  0

total 0 >= 0: return 3
```

The `tank` column is the value before any reset. Add `d` first and test after: the failure belongs to station `i`, so the next candidate is `i + 1`.

Why skip every start between `start` and `i`: the attempt reached each of those stations with a tank of 0 or more. Starting at one of them means standing there with exactly 0, which is no better, so that attempt dies by station `i` too. Station 1 above gains fuel (`d = +1`) and is still skipped.

Why `total >= 0` is enough for the last candidate: it reaches the end of the array with fuel in hand, then has to drive the stations before `start`. Its low points there are the ends of the failed stretches, and the lowest is the last of them, where the tank equals `total`. Above, starting at 3: the tank is 3 at the end of the array, 2 after station 0 and 0 after station 2.

## Deadline slots and train platforms
**Job sequencing.** `jobs[i] = [deadline, profit]`. Every job takes one time slot, slots are numbered from 1, a job must use a slot at or before its deadline, and a slot holds one job. Maximise the total profit. The rule: take the jobs best paid first, and give each the **latest** free slot at or before its deadline. If none is free, skip the job.

```cs
int MaxProfit(int[][] jobs, int maxD) {
    Array.Sort(jobs,
        (a, b) => b[1].CompareTo(a[1]));
    var used = new bool[maxD + 1];
    int total = 0;
    foreach (var job in jobs) {
        for (int t = job[0]; t >= 1; t--) {
            if (used[t]) continue;
            used[t] = true;
            total += job[1];
            break;
        }
    }
    return total;
}
```

```fig
job       tries  result  slots 123
[2, 100]  2      take 2  .X.
[1, 50]   1      take 1  XX.
[2, 40]   2, 1   skip    XX.
[3, 30]   3      take 3  XXX
[1, 20]   1      skip    XXX

total 100 + 50 + 30 = 180
```

Why best paid first: suppose a best schedule leaves out the best-paid job. Put it into a slot it may use and push out whatever sits there. The job pushed out pays no more, so the total did not drop.

Why the latest slot: every job that can use a late slot can also use an early one, but not the other way round. Early slots are the flexible ones, so spend the late one. If `[2, 100]` took slot 1, `[1, 50]` would have nowhere to go.

This is one greedy where the sort does not dominate. If every deadline is `n`, each job walks back over all the slots filled before it, about n^2 / 2 steps. The rescans can be removed by storing, for every slot, a pointer to the nearest free slot at or before it and following the pointers instead of walking. That pointer structure is {{union-find}}.

**Minimum train platforms.** `arr` and `dep` hold the arrival and departure times, each sorted ascending on its own. A platform is free again only strictly after its train departs. The rule: take the arrivals in time order. Before giving a train a platform, release one for every departure strictly before its arrival. The peak count is the answer.

```cs
int MinPlatforms(int[] arr, int[] dep) {
    int j = 0, cur = 0, best = 0;
    for (int i = 0; i < arr.Length; i++) {
        while (dep[j] < arr[i]) {
            j++;
            cur--;
        }
        cur++;
        best = Math.Max(best, cur);
    }
    return best;
}
```

```fig
arr = [1, 2, 4, 5, 7]
dep = [4, 4, 6, 8, 9]

arrival  departures released  cur  best
1        none                 1    1
2        none                 2    2
4        none (4 < 4 fails)   3    3
5        4 and 4              2    3
7        6                    2    3
```

Why sorting the two arrays separately loses nothing: the answer does not depend on which train stands where. The platforms in use at any moment are the arrivals so far minus the departures so far, and both counts survive the sort. `dep[j]` cannot run off the end, because a train that has left has already arrived.

The test is the strict `<` because the train arriving at 4 cannot use a platform another train leaves at 4. This is the room count from the {{intervals-sweep}} lesson, with closed ranges. For half-open meetings, where a room is free the moment a meeting ends, the test would be `<=` and the answer above would be 2.

## When greedy is the wrong tool
Make 15 using the fewest coins from `[1, 5, 11]`. "Largest coin first" takes 11, then four 1s: five coins. The best is 5 + 5 + 5: three coins. Taking the 11 looked best and spoiled what was left. An early choice had to be regretted, and greedy never regrets.

With coins `[1, 5, 10, 25]` the same rule happens to be correct, which is why it feels trustworthy. That is the danger: passing the examples proves nothing.

- You can state the exchange argument in a sentence or two: greedy.
- A small counterexample turns up, as with the coins: use dynamic programming (DP), which tries every option and stores the answer to each smaller problem so it is worked out once. {{dp-1d}} introduces it and {{dp-knapsack}} solves the coin problem.
- A choice may need undoing as later items arrive: sort by one key and keep a {{heap|heap}} on the other (see below). A heap is a container that hands back its largest, or its smallest, item quickly.
- Each meeting has a value and you want the largest total value, not the most meetings: DP. One valuable long meeting can beat two short ones.
- Merging ranges or counting how many overlap: sort by **start** and sweep (the {{intervals-sweep}} lesson), not by end.

The heap case, concretely: each course has a duration and a deadline, courses run one after another, and you want to finish as many as possible. Sort by deadline and take every course, adding its duration to a running total. When the total passes the current deadline, drop the **longest** course taken so far, which a max-heap (a heap that gives back its largest item) hands you. You then hold as many courses as before, in less total time.

## Costs to know by heart
```fig
sort n items               O(n log n)
the single pass            O(n)
whole algorithm            O(n log n)
extra memory               O(1)
try every subset instead   O(2^n)
job slots by scanning      O(n^2) worst
```

The sort dominates. If the input arrives already sorted, the pass alone is O(n).
