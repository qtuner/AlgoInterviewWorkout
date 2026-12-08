## What an interval problem is
An **interval** is a stretch of a line with a start and an end: a meeting from 9 to 10, a booked range of seats, a busy period on a server. In code it is usually `int[] { start, end }`, and a problem hands you an `int[][]` of them in no particular order.

The questions are always about how intervals relate. Which ones overlap? Merge those that do. Where are the gaps? How many are running at the busiest moment?

The obvious approach compares every pair, which is O(n^2). Merging is worse than that sounds, because joining two intervals can create a new overlap with a third. The technique on this page sorts once and then answers with a single left-to-right pass, called a **sweep**.

First settle the endpoints. A **closed** interval `[1, 4]` includes both ends. A **half-open** interval `[1, 4)` includes 1 and stops just short of 4. Meetings are half-open: one that ends at 4 and one that starts at 4 do not clash. The problem statement decides which kind you have.

## What overlap means, exactly
Two intervals **overlap** when they share at least one point. There are only four ways two intervals can sit:

```fig
          0 1 2 3 4 5 6 7 8 9
apart       |-----|
                      |-----|
touching    |-----|
                  |---------|
partial     |---------|
                  |---------|
inside      |---------------|
                  |---|
```

For closed intervals the test is `a.start <= b.end && b.start <= a.end`: each one starts no later than the other ends. It is easier to remember from its opposite. Two intervals are **apart** only when one of them ends before the other starts. For half-open intervals both `<=` become `<`, so touching no longer counts.

```fig
a      b      closed  half-open
[1,4]  [6,9]  no      no
[1,4]  [4,9]  yes     no
[1,6]  [4,9]  yes     yes
[1,9]  [4,6]  yes     yes
```

When they do overlap, the shared part runs from the **larger start** to the **smaller end**, and the two together span from the smaller start to the **larger end**. Every interval formula on this page is one of those two facts.

## Why sorting by start is enough
Sort the intervals by start and walk through them left to right. Keep a **block**: the merged span of the intervals handled so far that hang together. For the next interval, `cur`, there is one question: does it join the block or begin a new one?

Sorting has already answered half of the overlap test. `cur` starts at or after everything before it, so it cannot lie to the left of the block. Only one comparison is left: `cur.start <= block.end`.

```fig
block  |---------|
cur         |--------|     joins
next                   |---|  gap
```

If `cur` starts after the block ends there is a gap, and that block is **finished for good**: every later interval starts even further right, so none can reach back to it. That is why the sweep compares with the last block only and never looks further back.

Sort by end instead and the guarantee is gone. `[2,3]`, `[4,5]`, `[1,10]` is in end order, yet the last interval swallows two blocks that the sweep already closed.

## Merge, traced step by step
Closed intervals; merge everything that overlaps or touches.

```fig
input:  [5,8] [1,3] [9,12]
        [2,4] [6,7] [12,14]
sorted: [1,3] [2,4] [5,8]
        [6,7] [9,12] [12,14]

cur      test       blocks after
[1,3]    first      [1,3]
[2,4]    2 <= 3     [1,4]
[5,8]    5 > 4      [1,4] [5,8]
[6,7]    6 <= 8     [1,4] [5,8]
[9,12]   9 > 8      [1,4] [5,8] [9,12]
[12,14]  12 <= 12   [1,4] [5,8] [9,14]
```

Three rows deserve a second look. `[2,4]` overlaps partly, so the block's end grows to max(3, 4) = 4. `[6,7]` lies inside `[5,8]`: the new end is max(8, 7) = 8. Writing `cur`'s end without the max would shrink the block to `[5,7]`. `[12,14]` only touches `[9,12]`, and closed intervals share that point, so they merge. For half-open intervals that row would start a new block.

The lesson's template is this loop. Its test is the same comparison turned around: `res[^1][1] < cur[0]` means "gap, start a new block".

## The C# you need
```cs
int[][] iv = {
    new[] { 5, 8 },
    new[] { 1, 3 },
    new[] { 2, 4 },
};
Array.Sort(iv,
    (a, b) => a[0].CompareTo(b[0]));
// order: {1,3} {2,4} {5,8}

var res = new List<int[]>();
res.Add(new[] { 1, 3 });
int[] last = res[^1];      // {1, 3}
last[1] = Math.Max(last[1], 4);
// res[0] is now {1, 4}
int[][] done = res.ToArray();
```

- `Array.Sort` with a comparer sorts in place. `a[0].CompareTo(b[0])` orders by start, smallest first.
- `res[^1]` is the last element, the same as `res[res.Count - 1]`.
- An `int[]` is a reference. `last` is the very array stored in the list, so writing `last[1]` extends the block in place.
- `res.Add(new[] { s, e })` stores a fresh array, so growing a block never edits the caller's input.

## Counting overlaps: how many rooms
A different question: not the merged shape, but the **largest number of intervals open at the same moment**. The classic form: meetings are half-open, how many rooms are needed?

Take the meetings in start order. Each one needs a room at its start time. The best candidate is the room that frees up **earliest**: if even that one is still busy, every room is. So keep the end time of each room in a **min-heap**, a structure that always shows its smallest value on top (the {{heap}} lesson explains how it works).

```fig
meetings, sorted by start:
[1,4) [2,6) [4,7) [5,8) [9,10)

cur     top  decision       heap after
[1,4)   -    new room       {4}
[2,6)   4    4 > 2, new     {4, 6}
[4,7)   4    4 <= 4, reuse  {6, 7}
[5,8)   6    6 > 5, new     {6, 7, 8}
[9,10)  6    6 <= 9, reuse  {7, 8, 10}

rooms = heap size = 3
```

Each heap entry is one room, labelled with the time it becomes free. Reusing a room removes its old end and adds the new one, so the size stays the same. A new room only adds. The size never shrinks, so at the end it is the number of rooms ever needed.

At `[9,10)` three rooms are free but only one end is removed. That is correct: a meeting occupies one room, so one `if` is right and a `while` would undercount.

## The same count with +1 and -1 events
Forget which meeting is which. Every start is an event worth +1 (one more open) and every end an event worth -1. Sort all events by time and keep a running total. The highest total is the answer.

```fig
time   1  2  4  4  5  6  7  8  9 10
event +1 +1 -1 +1 +1 -1 -1 -1 +1 -1
open   1  2  1  2  3  2  1  0  1  0

most open at once: 3
```

```cs
int MaxOpen(int[][] iv) {
    var ev = new List<(int t, int d)>();
    foreach (var m in iv) {
        ev.Add((m[0], 1));
        ev.Add((m[1], -1));
    }
    ev.Sort();
    int open = 0, best = 0;
    foreach (var e in ev) {
        open += e.d;
        best = Math.Max(best, open);
    }
    return best;
}
```

Tuples sort by their first item and break ties with the second. So at time 4 the -1 comes before the +1: the room is released before it is claimed. That order is what half-open means. For `[1,5)` and `[5,8)` it gives 1 room. Handling the start first would report 2.

If touching must count as overlap (closed intervals with integer ends), file the end event one step later, at `m[1] + 1`. Both intervals are then still open at the shared point.

When the times are small integers the sort can go as well. Use an array indexed by time: `diff[start]++`, `diff[end]--`, then one running total across it. That is a **difference array** (the {{prefix-sum}} lesson covers it in full). It is this same event sweep with the events dropped into buckets.

## Two sorted lists: drop what ends first
Some problems give two lists that are each already sorted and free of overlaps, and ask for the parts they share. No sort is needed. Hold one index in each list. The shared part of the two current intervals is `[max of starts, min of ends]`, and it is real when that start is not past that end.

```fig
a = [1,4] [6,9]    b = [3,7] [8,10]

a      b       shared  move on
[1,4]  [3,7]   [3,4]   a, ends at 4
[6,9]  [3,7]   [6,7]   b, ends at 7
[6,9]  [8,10]  [8,9]   a, ends at 9
```

Then advance the list whose interval **ends first**. That interval is used up, because everything still to come in the other list starts later. The one that ends later may still reach the next interval, so it stays.

## Which sort, which test
- Merge, find gaps, detect any clash, count how many are open: sort by **start**.
- Keep the most intervals that do not overlap, or remove the fewest: sort by **end**. That is the {{greedy-sort}} lesson, and a sweep by start keeps the wrong survivor.
- Input already sorted (insert one interval, intersect two lists): skip the sort, one O(n) pass.
- Closed intervals: touching counts as overlap, test with `<=`. Half-open: touching is fine, test with `<`.

## Costs to know by heart
```fig
compare every pair       O(n^2)
sort n intervals         O(n log n)
merge sweep after sort   O(n)
rooms, heap of ends      O(n log n)
rooms, sorted events     O(n log n)
rooms, difference array  O(n + range)
insert into sorted list  O(n)
intersect two lists      O(m + n)
```

The sort dominates everything that needs one. Memory is O(n) for the merged output, the heap, or the event list.
