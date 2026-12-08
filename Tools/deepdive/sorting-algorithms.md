## Why you get asked about sorting
In daily work you call `Array.Sort` and move on. Interviews ask about sorting anyway, in three ways. "Implement merge sort" or "write quicksort's partition" tests whether you can turn a known idea into correct code with the boundaries right. "What does that cost, and is it stable?" tests whether you can reason about an algorithm. And "would you sort here, or use something else?" tests judgement.

Four algorithms cover nearly all of it: insertion sort, merge sort, quicksort and heap sort. Then come two tools built from their parts, which show up in interviews more often than the sorts themselves: the **merge** step and the **partition** step.

Every example sorts ascending (smallest first) and sorts an `int[]`. Sorting records by a field changes only the comparison.

## Insertion sort: the baseline
Sort the way you sort a hand of cards. Everything left of position `i` is already in order. Take the next value `x`, slide every larger value one place to the right, and drop `x` into the gap.

```cs
void InsertionSort(int[] a) {
    for (int i = 1; i < a.Length; i++) {
        int x = a[i];
        int j = i - 1;
        while (j >= 0 && a[j] > x) {
            a[j + 1] = a[j];
            j--;
        }
        a[j + 1] = x;
    }
}
```

```fig
a = [5, 2, 4, 1, 3]

i  x  a after the pass
1  2  [2, 5, 4, 1, 3]
2  4  [2, 4, 5, 1, 3]
3  1  [1, 2, 4, 5, 3]
4  3  [1, 2, 3, 4, 5]
```

The cost is the number of slides. On reversed input every value slides past all the ones before it: 1 + 2 + ... + (n - 1), about n^2 / 2, so O(n^2). On input that is already sorted nothing slides and the loop is O(n). In between, each slide fixes exactly one pair that was in the wrong order, so **nearly sorted input is nearly O(n)**. It needs no extra memory, and it is the baseline the other sorts are measured against.

## Merge sort: split, sort, merge
The key fact: **two sorted arrays can be merged into one sorted array in a single pass**. Keep a finger on the front of each. Copy the smaller of the two front values to the output, advance that finger, repeat. When one array runs out, copy the rest of the other.

```cs
int[] Merge(int[] a, int[] b) {
    int[] res = new int[a.Length + b.Length];
    int i = 0, j = 0, k = 0;
    while (i < a.Length && j < b.Length) {
        if (a[i] <= b[j]) res[k++] = a[i++];
        else res[k++] = b[j++];
    }
    while (i < a.Length) res[k++] = a[i++];
    while (j < b.Length) res[k++] = b[j++];
    return res;
}
```

```fig
a = [1, 3, 6, 8]   b = [2, 4, 5, 7]

fronts   take   res
1  2     1      1
3  2     2      1 2
3  4     3      1 2 3
6  4     4      1 2 3 4
6  5     5      1 2 3 4 5
6  7     6      1 2 3 4 5 6
8  7     7      1 2 3 4 5 6 7
b is used up: copy 8
```

Merge sort is that fact applied over and over. Split the array in half, sort each half the same way (this is **recursion**: the method calls itself on a smaller piece), then merge the two sorted halves. A piece of one element is already sorted, which is where the splitting stops.

```fig
split
[6 3 8 1 7 2 5 4]
[6 3 8 1]   [7 2 5 4]
[6 3] [8 1] [7 2] [5 4]

merge back up
[3 6] [1 8] [2 7] [4 5]
[1 3 6 8]   [2 4 5 7]
[1 2 3 4 5 6 7 8]
```

Read the cost off the picture. Each row of merging handles all n values once: O(n) per row. Halving 8 down to 1 takes 3 rows, and in general log2(n) rows: 20 for a million values. So merge sort is **O(n log n)** on every input, with no bad case. The price is memory: merging needs a second array, so O(n) extra space. The template is this algorithm on one array with index ranges.

## Quicksort: partition around a pivot
Quicksort does its work before the recursion instead of after. Pick one value, the **pivot**. Rearrange the range so that everything smaller than the pivot is on its left and everything else on its right. That is the **partition** step, and it puts the pivot in its final sorted position. Then sort the left part and the right part the same way. There is nothing to merge.

```cs
int Partition(int[] a, int l, int r) {
    int pivot = a[r];
    int i = l;
    for (int j = l; j < r; j++) {
        if (a[j] < pivot) {
            (a[i], a[j]) = (a[j], a[i]);
            i++;
        }
    }
    (a[i], a[r]) = (a[r], a[i]);
    return i;
}

void QuickSort(int[] a, int l, int r) {
    if (l >= r) return;
    int p = Partition(a, l, r);
    QuickSort(a, l, p - 1);
    QuickSort(a, p + 1, r);
}
```

This partition takes the last value as pivot. `i` is a boundary: everything left of `i` is smaller than the pivot. `j` scans; each small value it finds is swapped to the boundary and the boundary moves right. At the end the pivot is swapped onto the boundary.

```fig
a = [6, 2, 8, 1, 9, 4]   pivot = 4

j  a[j]  action      a              i
0  6     skip        6 2 8 1 9 4    0
1  2     swap 0, 1   2 6 8 1 9 4    1
2  8     skip        2 6 8 1 9 4    1
3  1     swap 1, 3   2 1 8 6 9 4    2
4  9     skip        2 1 8 6 9 4    2
pivot to index 2:    2 1 4 6 9 8
return 2
```

After the call, 4 sits at index 2 for good: 2 and 1 are on its left, 6, 9 and 8 on its right, in no particular order. `QuickSort` then handles `[0, 1]` and `[3, 5]`. The recursive calls exclude index `p`. Including it is the classic bug: the range never shrinks.

## Quicksort's cost and the pivot
If each pivot lands near the middle, the ranges halve like merge sort's: log n levels of O(n) partitioning, so **O(n log n) on average**. It needs no second array, so the only extra memory is the recursion stack: the memory held by calls that have not returned yet ({{memory-model}} explains it).

The worst case is a pivot that is always the smallest or largest value. Then one side is empty, the other has n - 1 values, and the levels cost n + (n - 1) + (n - 2) + ...: **O(n^2)**, with recursion n deep. With "last value as pivot" that worst case is an input that is **already sorted**, which is a very common input.

```fig
500 values, last value as pivot

input order   comparisons   depth
shuffled      about 4,600   about 20
sorted        124,750       500
all equal     124,750       500
```

The standard defence is a **random pivot**: swap a randomly chosen value into position `r`, then partition as before. No particular input is bad any more; the worst case needs bad luck at every level.

```cs
int pick = l + rng.Next(r - l + 1);
(a[pick], a[r]) = (a[r], a[pick]);
```

The last row of the table is a separate weakness. When many values are equal, nothing is smaller than the pivot, so this partition still splits off one value at a time. The cure is the three-way partition further down.

## Stable and in place
A sort is **stable** if items that compare as equal keep the order they had in the input. With bare numbers you cannot tell. With records sorted by one field you can:

```fig
input, in arrival order:
  Bo#1  Al#2  Bo#3  Al#4

sorted by name, stable:
  Al#2  Al#4  Bo#1  Bo#3

sorted by name, not stable
(one possible result):
  Al#4  Al#2  Bo#1  Bo#3
```

Stability is what lets you sort by one field while keeping an earlier order inside each group.

A sort is **in place** if it rearranges the array using only O(1) extra memory, not counting the recursion stack.

```fig
           stable  in place  worst case
insertion  yes     yes       n^2
merge      yes     no        n log n
quick      no      yes       n^2
heap       no      yes       n log n
```

Insertion sort is stable because a value only slides past strictly larger ones. Merge sort is stable when the merge takes from the **left** on a tie: that is the `<=`. Quicksort is not: one swap can carry a value over an equal one. Partitioning (2,x) (2,y) (1,z) around the last item swaps the first and the last, giving (1,z) (2,y) (2,x): the two 2s have changed places.

## Heap sort and the n log n limit
**Heap sort** uses the array itself as a max-heap: an arrangement that keeps its largest value in the first slot, called the root, and repairs itself in O(log n) steps after a change by sifting one value down (the {{heap}} lesson explains heaps and sift down). Build the heap in place, then repeat: swap the root, which is the largest value, with the last slot of the heap, shrink the heap by one, and sift the new root down. The sorted part grows from the back. It is O(n log n) on every input and in place, but not stable. You will rarely be asked to code it. Know it as the answer to "in place **and** guaranteed n log n".

Can anything beat n log n? Not a sort that learns about the input only by **comparing** two items. n items can be arranged in n! (n factorial) orders, and the sort must work out which one it was handed. A comparison has two outcomes, so each one can at best halve the candidates. Three items have 6 orders. Two comparisons tell apart at most 4, so some input needs 3. Ten items have 3,628,800 orders, which needs at least 22 comparisons.

In general you need log2(n!) comparisons, and that grows like n log n. So merge sort and heap sort are, up to a constant factor, as fast as a comparison sort can be. The only way under the limit is to not compare.

## Counting sort and buckets
When the keys are small non-negative integers (ages, grades, letters, digits), use each key as an **array index**. Count how often each value occurs, then write the values back in order.

```cs
void CountingSort(int[] a, int k) {
    int[] cnt = new int[k + 1];
    foreach (int x in a) cnt[x]++;
    int i = 0;
    for (int v = 0; v <= k; v++) {
        while (cnt[v]-- > 0) a[i++] = v;
    }
}
```

```fig
a = [3, 1, 0, 3, 1, 3], k = 3

value:  0  1  2  3
count:  1  2  0  3

write back: 0 1 1 3 3 3
```

Two passes and no comparisons: O(n + k) time and O(k) space, where k is the largest key. That beats n log n when k is small, and it is hopeless when k is huge: for values up to a billion the count array alone has a billion slots.

**Bucket sort** is the same idea with a list at each index instead of a count. The interview classic is ordering values by how often they occur. A count is between 1 and n, so make n + 1 buckets, put each value in the bucket for its count, and read the buckets from the highest index down. That gives "most frequent first" in O(n). Appending whole records to buckets in input order also keeps the sort stable.

## What .NET's sorts do
`Array.Sort` and `List<T>.Sort` use **introsort**: quicksort, which switches to heap sort if the recursion gets too deep and to insertion sort for small ranges. That combination is in place and O(n log n) even in the worst case. It is **not stable**.

LINQ's `OrderBy` **is** stable. It leaves the source alone and produces a new sorted sequence, so it costs O(n) extra memory.

When you need stability from `Array.Sort`, make ties impossible: sort positions instead of values, and break ties by position.

```cs
int[] idx = new int[key.Length];
for (int i = 0; i < idx.Length; i++) idx[i] = i;
Array.Sort(idx, (x, y) => {
    int c = key[x].CompareTo(key[y]);
    return c != 0 ? c : x.CompareTo(y);
});
// idx lists the positions in stable order
```

In an interview: call the library sort unless you are asked to write one, and say out loud that it is O(n log n) and not stable.

## Quickselect: the k-th without sorting
To find the k-th smallest value you do not need the whole order. Partition once: the pivot lands at its final index `p`, with smaller values on its left. If `p` is the index you want, you are done. If the target index is to the right, continue in the right part only; otherwise in the left part only.

```cs
// k is 1-based: k = 1 is the minimum
int KthSmallest(int[] a, int k) {
    int l = 0, r = a.Length - 1, t = k - 1;
    while (true) {
        int p = Partition(a, l, r);
        if (p == t) return a[p];
        if (p < t) l = p + 1;
        else r = p - 1;
    }
}
```

```fig
a = [5, 1, 8, 3, 9, 4, 7], k = 3, t = 2

range   pivot  after partition    p
[0, 6]  7      5 1 3 4 7 8 9      4
   4 > 2: keep [0, 3]
[0, 3]  4      1 3 4 5 7 8 9      2
   2 == t: return 4
```

Quicksort recurses into both sides; quickselect throws one side away. With decent pivots the work is n + n/2 + n/4 + ..., which is less than 2n: **O(n) on average**, in place. Bad pivots make it O(n^2), so use a random pivot here too. It reorders the array, and afterwards everything left of index `t` is no larger than `a[t]`. The k-th **largest** is index `n - k`.

## Three-way partition, and merging backwards
The **three-way partition** (interviewers also call it the Dutch national flag problem, after that flag's three colour bands) sorts an array holding only three kinds of value, say 0, 1 and 2, in one pass. Keep three pointers and this arrangement:

```fig
indices        hold
0 .. lo-1      0s
lo .. mid-1    1s
mid .. hi      not looked at yet
hi+1 .. end    2s
```

Look at `a[mid]`. A 1 is already in the right region: `mid++`. A 0 is swapped with `a[lo]`, then `lo++` and `mid++`. A 2 is swapped with `a[hi]`, then `hi--`, and `mid` **stays**, because the value that just arrived from the back has not been looked at yet. Stop when `mid` passes `hi`.

```fig
a = [1, 2, 0, 2, 1, 0]

saw  action   a            lo mid hi
1    mid++    1 2 0 2 1 0  0  1   5
2    swap hi  1 0 0 2 1 2  0  1   4
0    swap lo  0 1 0 2 1 2  1  2   4
0    swap lo  0 0 1 2 1 2  2  3   4
2    swap hi  0 0 1 1 2 2  2  3   3
1    mid++    0 0 1 1 2 2  2  4   3
```

Replace 0, 1, 2 by "less than, equal to, greater than the pivot" and this is the partition that keeps quicksort fast when many values are equal.

**Merging from the back.** Array `a` holds m sorted values followed by n free slots, and `b` holds n sorted values. Merge `b` into `a` without another array. Going front to back would overwrite values of `a` that have not been read. The free space is at the back, so fill from the back: compare the **largest** remaining value of each and write the bigger one at the last free position.

```cs
int i = m - 1, j = n - 1, k = m + n - 1;
while (j >= 0) {
    if (i >= 0 && a[i] > b[j]) a[k--] = a[i--];
    else a[k--] = b[j--];
}
```

The loop ends when `b` is used up. Whatever is left of `a` is already where it belongs.

## Choosing, and the costs by heart
```fig
             average  worst    memory
insertion    n^2      n^2      1
merge        n log n  n log n  n
quick        n log n  n^2      log n
heap         n log n  n log n  1
counting     n + k    n + k    k
quickselect  n        n^2      1
```

The last column is extra memory. Quicksort's log n is its recursion stack, which grows to n in the worst case.

- Just need it sorted: `Array.Sort`. Say it is O(n log n) and not stable.
- Ties must keep their order: merge sort, or `OrderBy`.
- Must be O(n log n) in the worst case: merge sort, or heap sort when it must also be in place.
- Small or nearly sorted input: insertion sort.
- Small integer keys: counting sort.
- Only the k-th value, once: quickselect. The k best of items that keep arriving: a heap ({{heap}}).
- Two or three groups: one partition pass.

The comparison you will be asked to say out loud: "Merge sort is always O(n log n) and stable, but needs O(n) extra memory. Quicksort sorts in place and is usually faster in practice, but its worst case is O(n^2) and it is not stable. The library sort is a quicksort with safeguards, so it is O(n log n) but not stable."
