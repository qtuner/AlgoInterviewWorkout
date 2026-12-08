## The problem: finding a pair
You have a **sorted** array and a target, and you must find two elements that add up to the target. This is the simplest member of a family: questions whose answer is a **pair of positions** in a sequence.

The obvious approach tries every pair: for each `i`, try every `j` after it. An array of n elements has n * (n - 1) / 2 pairs. That is 15 pairs for 6 elements, but about 5 billion for 100,000 elements. This is what O(n^2) means in practice: fine on the whiteboard example, far too slow on the real input.

Notice that the brute force never uses the fact that the array is sorted. The two-pointer technique does, and that lets one comparison throw away many pairs at once.

## One pointer at each end
A **pointer** here is just an index variable. Put `l` (left) on the first element and `r` (right) on the last, and look at the one pair they mark.

```fig
target = 18

index:   0   1   2   3   4   5
value:   1   4   6   9  12  15
         l                   r

1 + 15 = 16, too small
```

Which pointer moves? The sum must grow. 15 is the **largest** partner there is, so if 1 is too small even with 15, it is too small with every other partner. 1 cannot be in any answer: discard it with `l++`. One comparison just ruled out five pairs.

The mirror case: if the sum is too big, look at `a[r]`. Its partner `a[l]` is the **smallest** one left, so `a[r]` overshoots with every partner. Discard it with `r--`.

What the pointers mean at every moment: every pair that could still be an answer has both of its elements inside `[l..r]`. Everything outside has been proved useless.

## The search, step by step
```fig
a = [1, 4, 6, 9, 12, 15], target = 18

step  l  r  sum          move
1     0  5  1 + 15 = 16  small, l++
2     1  5  4 + 15 = 19  big,   r--
3     1  4  4 + 12 = 16  small, l++
4     2  4  6 + 12 = 18  found
```

Four sums were computed, not 15. At step 2 the pointer that moved is `r`: 15 overshoots even with 4, the smallest value still in play, so 15 is finished.

## Why no pair is skipped
Picture every pair as a cell in a grid: the row is the left index, the column is the right index. The number in a cell is the step of the trace above that ruled that pair out.

```fig
     r=1 r=2 r=3 r=4 r=5
l=0   1   1   1   1   1
l=1       3   3   3   2
l=2           .   =   2
l=3               .   2
l=4                   2
```

Step 1 crossed out the whole row `l = 0`. Step 2 crossed out the whole column `r = 5`. Step 3 crossed out the rest of row `l = 1`. Step 4 landed on the answer, marked `=`. The two cells marked `.` were never needed because the search stopped.

Every step removes a whole row or a whole column of what is left, and there are only n of each. That is how at most n - 1 steps account for all n * (n - 1) / 2 pairs.

This argument **is** the technique. Before you move a pointer you must be able to say why the element left behind cannot be part of any answer still to be found. For a pair sum on unsorted data you cannot say it, and the loop quietly walks past answers.

Sorted order is the usual source of that argument, but not the only one. In the worked problem Container With Most Water the heights are unsorted and the argument comes from geometry: the shorter of the two lines can only do worse with a nearer partner, so it is the one to discard.

## The loop in C#
```cs
bool HasPair(int[] a, int target) {
    int l = 0, r = a.Length - 1;
    while (l < r) {
        int sum = a[l] + a[r];
        if (sum == target) return true;
        if (sum < target) {
            l++;    // a[l] is too small
        } else {
            r--;    // a[r] is too big
        }
    }
    return false;
}
```

- `r` starts at `a.Length - 1`, the last valid index. An empty array gives `r = -1` and the loop never runs.
- `while (l < r)` stops when the pointers meet, so one element is never paired with itself.
- Exactly one pointer moves per pass. The gap `r - l` starts at n - 1 and shrinks by one each time: at most n - 1 passes.
- Not sorted yet? `Array.Sort(a)` sorts in place in O(n log n), but the original positions are lost.

The lesson's template is this same loop, returning the two indices.

## Pattern: mirror checks and swaps
The second use needs no sorting and no elimination argument, because the work itself is symmetric. To reverse in place, swap the outermost pair and step both pointers inward.

```cs
void Reverse(char[] s) {
    int l = 0, r = s.Length - 1;
    while (l < r) {
        (s[l], s[r]) = (s[r], s[l]);
        l++;
        r--;
    }
}
```

```fig
s t r e a m    start
m t r e a s    swap 0 and 5
m a r e t s    swap 1 and 4
m a e r t s    swap 2 and 3, then stop
```

The tuple assignment swaps two slots without a temporary variable. Both pointers move every pass, so there are n / 2 passes. With an odd length the pointers meet on the middle element, which is already in its place.

A palindrome test is the same walk with a comparison in place of the swap: return `false` at the first pair that differs. For the word `kayak` it compares `k` with `k`, then `a` with `a`, then both pointers sit on `y` and the loop ends: `true`.

## Pattern: the extreme is at an end
Take the sorted array `[-6, -2, 1, 3, 5]` and ask for its squares in sorted order. Squaring breaks the order (36, 4, 1, 9, 25), but the **largest** square must come from one of the two ends, because the ends hold the values farthest from zero. Compare the ends, take the bigger one, write it at the back of the result, move that pointer.

```cs
int[] SortedSquares(int[] a) {
    int n = a.Length;
    int[] res = new int[n];
    int l = 0, r = n - 1;
    for (int k = n - 1; k >= 0; k--) {
        if (Math.Abs(a[l]) > Math.Abs(a[r])) {
            res[k] = a[l] * a[l];
            l++;
        } else {
            res[k] = a[r] * a[r];
            r--;
        }
    }
    return res;
}
```

```fig
k  l  r  takes  res
4  0  4  -6     [ .  .  .  . 36]
3  1  4   5     [ .  .  . 25 36]
2  1  3   3     [ .  .  9 25 36]
1  1  2  -2     [ .  4  9 25 36]
0  2  2   1     [ 1  4  9 25 36]
```

Here every element must be placed, including the last one left, so the loop counts n slots and its final pass runs with `l == r`. Use `l < r` when you need two different elements, and let the pointers meet when the middle one needs handling too.

## Pattern: fix one, scan the rest
For **three** numbers that add up to a target, sort the array, then loop `i` over it. For each `a[i]`, run the pair search on the part to the right of `i`, looking for `target - a[i]`. That is n pair searches of O(n) each: O(n^2), against O(n^3) for three nested loops. The lesson's 3Sum problem adds the handling of repeated values.

The pair search can also **count**. To count the pairs with a sum below 10 in `[1, 3, 4, 6, 8]`: 1 + 8 = 9 is below 10, and the partners in between are smaller than 8, so 1 works with every element from `l + 1` to `r`: `r - l` = 4 pairs. Add 4 in one go and move `l`. When the sum is not below 10, `a[r]` is too big for this left value and for every larger one, so move `r`. The total comes to 6 after only four comparisons.

It can also find the **closest** sum: remember the sum with the smallest `|sum - target|` seen so far and move the pointers by the same rule. The elimination argument does not change.

## Telling it apart from its siblings
Five neighbouring topics all move two indices. The cue is what the answer looks like:

- **Opposite ends** (this one): a pair of positions, or a mirror comparison. The data is sorted or symmetric (or the problem gives another reason to discard an end), and what lies between the pointers is not summarised.
- **Same direction**: rewrite an array in place, or walk a {{linked-list|linked list}}. One pointer reads, the other marks a write position. See {{two-pointers-same}}.
- **Fixed window**: "k consecutive elements". Both edges move together. See {{sliding-window-fixed}}.
- **Longest window**: longest contiguous run with at most some limit. See {{sliding-window-longest}}.
- **Shortest window**: shortest contiguous run with at least some amount. See {{sliding-window-shortest}}.

A concrete test: "two numbers in a sorted array that add up to 10" is opposite ends, because only the two chosen values matter. "Longest subarray with sum at most 10" is a window, because everything between the two indices is part of the answer.

Two more look-alikes. If the array is **unsorted** and you must return original indices, use a hash map from value to index (a `Dictionary`; the {{hash-tables}} lesson works this problem as Two Sum). If you want **one** value or boundary in sorted data, use {{binary-search|binary search}}, which halves the range at every step.

## Costs to know by heart
```fig
pair search, sorted input   O(n)
sort first, then search     O(n log n)
reverse, palindrome check   O(n)
3Sum: fix one, scan rest    O(n^2)
extra space                 O(1)
```

Each pass moves a pointer inward and the pointers start n - 1 apart, so one scan is O(n). Sorting costs more than the scan, so it dominates when you have to do it. Only a few integers are stored, which is the advantage over remembering every value seen so far in a `HashSet`: that also finds a pair in O(n) time, but it needs O(n) memory.
