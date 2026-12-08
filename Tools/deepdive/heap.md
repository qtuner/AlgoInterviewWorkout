## The problem a heap solves
You have a collection that keeps changing, and again and again you need its **smallest** item (or its largest). Think of a task list where you always want the most urgent task next, while new tasks keep arriving.

The two obvious structures each fail at one half of the job. A plain list adds in O(1) but must scan everything to find the smallest. A list kept sorted finds the smallest at once but has to shift items to insert a new one. A heap does both reasonably fast.

```fig
           add       see min  remove min
unsorted   O(1)      O(n)     O(n)
sorted     O(n)      O(1)     O(1)
heap       O(log n)  O(1)     O(log n)
```

Two words, one idea: a **priority queue** is the job description (hand me the item with the best priority next). A **heap** is the data structure that does the job. In interviews people use them interchangeably.

## What a heap looks like
A min-heap is a binary tree: every item (a **node**) has at most two **children** directly below it and is their **parent**. The {{dfs-tree}} lesson introduces trees. A min-heap obeys two rules. **Shape**: every level is full, except the last, which fills from the left. **Order**: every parent is less than or equal to both of its children.

```fig
        1
      /   \
     3     2
    / \   /
   7   4 5
```

That is the whole definition. Notice what it does **not** promise: 3 and 2 are in no particular order, and 4 sits below 3 even though it is larger than 2. It is not a {{dfs-tree|binary search tree}}, in which everything to the left of a node is smaller and everything to its right is larger, and you cannot search it. The one guarantee is that the smallest value is at the top (the **root**).

Because the shape is always packed tight, nobody builds this tree out of node objects. It is stored in a plain array, level by level, and index arithmetic stands in for the pointers:

```fig
index:  0  1  2  3  4  5
value:  1  3  2  7  4  5

parent of i      = (i - 1) / 2
left child of i  = 2 * i + 1
right child of i = 2 * i + 2
```

A packed tree with n items has about log2(n) levels: 1,000 items is 10 levels, a million is 20. Every heap operation walks one path between the root and the bottom, and that is where O(log n) comes from.

## How adding and removing work
**Add** (C# calls it `Enqueue`): put the new value in the next free slot at the bottom, then **sift up**: while it is smaller than its parent, swap the two. Adding 0 to the heap above:

```fig
index:  0  1  2  3  4  5  6
       [1, 3, 2, 7, 4, 5, 0]
0 is new, at index 6
parent index (6 - 1) / 2 = 2 holds 2
0 < 2, so swap:
       [1, 3, 0, 7, 4, 5, 2]
parent index (2 - 1) / 2 = 0 holds 1
0 < 1, so swap:
       [0, 3, 1, 7, 4, 5, 2]
0 is at the root: stop
```

**Remove the smallest** (C# `Dequeue`): the answer is the root. Move the last item into the root's slot, then **sift down**: while it is bigger than its smaller child, swap with that smaller child. Removing from the heap we just made:

```fig
       [0, 3, 1, 7, 4, 5, 2]
take root 0; last item 2 goes to root:
       [2, 3, 1, 7, 4, 5]
2 at index 0, children are 3 and 1
smaller child 1 < 2, so swap:
       [1, 3, 2, 7, 4, 5]
2 at index 2, its one child is 5
5 > 2: stop
```

Always swap with the **smaller** child. Swapping with the larger one would lift a big value above a smaller one and break the order rule.

Each operation makes at most one swap per level, so both cost O(log n). Looking at the smallest (`Peek`) just reads index 0: O(1). Normally the library does this for you, but candidates do report being asked to write a heap without it, so the next section does exactly that.

## Writing a heap yourself
Candidates report being asked to "implement a priority queue (min-heap) without using any library". It is the two loops you just traced, on a `List<int>`. Learn it as two small routines: **Push** adds at the end and sifts up, **Pop** saves the root, moves the last item to the root and sifts down.

```cs
class MinHeap {
    List<int> a = new List<int>();
    public int Count => a.Count;
    public int Peek() => a[0];

    public void Push(int x) {
        a.Add(x);
        int i = a.Count - 1;
        while (i > 0) {
            int p = (i - 1) / 2;
            if (a[p] <= a[i]) break;
            (a[p], a[i]) = (a[i], a[p]);
            i = p;
        }
    }

    public int Pop() {
        int top = a[0];
        int last = a[a.Count - 1];
        a.RemoveAt(a.Count - 1);
        if (a.Count == 0) return top;
        a[0] = last;
        int i = 0;
        while (true) {
            int l = 2 * i + 1, r = l + 1, s = i;
            if (l < a.Count && a[l] < a[s]) s = l;
            if (r < a.Count && a[r] < a[s]) s = r;
            if (s == i) break;
            (a[s], a[i]) = (a[i], a[s]);
            i = s;
        }
        return top;
    }
}
```

```fig
Push 5   [5]
Push 3   [3, 5]        3 rose past 5
Push 8   [3, 5, 8]
Push 1   [1, 3, 8, 5]  1 rose past 5, 3
Pop      returns 1
         [3, 5, 8]     5 to root, sank
```

The lines people get wrong. In `Push`, the parent of `i` is `(i - 1) / 2`, and the loop stops at `i > 0` because the root has no parent. In `Pop`, remove the last item **before** checking for an empty list, or a one-item heap puts its only value back. `s` starts as `i` and moves to whichever child is smaller, so one variable handles zero, one or two children, and `s == i` means the item has settled.

`(a[p], a[i]) = (a[i], a[p])` is C#'s tuple swap. `Peek` and `Pop` on an empty heap throw here, as the library's do; say so, or guard with `Count`. For a max-heap flip the three comparisons. To store (element, priority) pairs, keep a list of tuples and compare the priority.

## The C# type: PriorityQueue
.NET's heap is `PriorityQueue<TElement, TPriority>` (.NET 6 and later, in `System.Collections.Generic`). Every entry is a pair. The **element** is the thing you want handed back. The **priority** is the value the heap orders by. The entry with the **smallest priority comes out first**.

```cs
var pq = new PriorityQueue<string, int>();
pq.Enqueue("write tests", 2);
pq.Enqueue("fix outage", 1);
pq.Enqueue("refactor", 5);

string top = pq.Peek();    // "fix outage"
string a = pq.Dequeue();   // "fix outage"
string b = pq.Dequeue();   // "write tests"
int left = pq.Count;       // 1
```

When the values themselves are what you order by, pass the value twice: `pq.Enqueue(x, x)`.

`Peek` and `Dequeue` return only the element, and both throw on an empty queue. The `Try` forms return `false` instead of throwing and can also hand you the priority:

```cs
if (pq.TryDequeue(out string task,
                  out int priority)) {
    // task and priority are both set
}
```

- `Enqueue(element, priority)`: add an entry, O(log n)
- `Dequeue()`: remove and return the element with the smallest priority, O(log n)
- `Peek()`: return that element without removing it, O(1)
- `Count`: number of entries, O(1)
- `EnqueueDequeue(element, priority)`: add, then remove the smallest, in one step
- `TryPeek` and `TryDequeue`: the safe forms shown above

## Max-heaps and custom ordering
A **min-heap** gives you the smallest first, a **max-heap** the largest first. `PriorityQueue` is always a min-heap on the priority, so for a max-heap you flip the priority. There are two ways:

```cs
// 1) Negate the priority (small ints only)
var maxA = new PriorityQueue<int, int>();
maxA.Enqueue(7, -7);
maxA.Enqueue(9, -9);
int big = maxA.Dequeue();     // 9

// 2) Reverse the comparer (always safe)
var maxB = new PriorityQueue<int, int>(
    Comparer<int>.Create(
        (a, b) => b.CompareTo(a)));
maxB.Enqueue(7, 7);
maxB.Enqueue(9, 9);
int big2 = maxB.Dequeue();    // 9
```

The priority does not have to be the value. To order points by distance, the element is the point and the priority is its distance. To break ties, use a tuple as the priority: tuples compare by their first item, then their second.

```cs
// By count, ties broken alphabetically
var pq = new PriorityQueue<
    string, (int, string)>();
pq.Enqueue("cat", (3, "cat"));
pq.Enqueue("ant", (3, "ant"));
pq.Enqueue("bee", (1, "bee"));
// Dequeue order: bee, ant, cat
```

Entries with **equal** priorities come out in no guaranteed order. It is not first in, first out. If the order among ties matters, put a tie-breaker in the priority as above.

## Pattern 1: the k best, with a heap of size k
Task: find the 3 largest of a million numbers. Sorting all of them works but wastes effort ordering 999,997 numbers you do not care about.

Instead, hold only your current best 3 in a heap. For each new number there is one question: does it beat the **weakest** of my best 3? So the heap has to keep that weakest keeper on top, where you can see it and throw it out. The weakest of the largest is the **smallest**, so you need a min-heap.

This is the rule everyone gets backwards under pressure. **k largest: min-heap of size k. k smallest: max-heap of size k.** The top of the heap is always the next item to throw away, not the best one.

```fig
nums = [5, 1, 8, 3, 9], k = 2

add 5   heap {5}
add 1   heap {1, 5}
add 8   heap {1, 5, 8}  over k, remove 1
add 3   heap {3, 5, 8}  over k, remove 3
add 9   heap {5, 8, 9}  over k, remove 5

left: {8, 9}    top = 8 = 2nd largest
```

Each number costs one add and at most one remove on a heap of at most k + 1 entries: O(log k) each, so O(n log k) time and O(k) memory. At the end the heap holds the k largest and its top is the k-th largest. The lesson's template is exactly this loop.

## Pattern 2: merging k sorted lists
You have k sorted lists and want one sorted output. The next output value is always the smallest of the k **front** values. Keep just those fronts in a min-heap: remove the smallest, output it, then add the next value from the list it came from.

```fig
lists:  [1, 4, 7]  [2, 5]  [3, 6, 9]

heap {1, 2, 3}   output 1, add 4
heap {2, 3, 4}   output 2, add 5
heap {3, 4, 5}   output 3, add 6
heap {4, 5, 6}   output 4, add 7
...and so on:    1 2 3 4 5 6 7 9
```

The element has to remember where the value came from, so it is a pair (which list, position in it), and the priority is the value itself:

```cs
List<int> Merge(List<int>[] lists) {
    var res = new List<int>();
    var pq =
        new PriorityQueue<(int, int), int>();
    for (int i = 0; i < lists.Length; i++) {
        if (lists[i].Count > 0) {
            pq.Enqueue((i, 0), lists[i][0]);
        }
    }
    while (pq.Count > 0) {
        var (src, j) = pq.Dequeue();
        res.Add(lists[src][j]);
        if (j + 1 < lists[src].Count) {
            pq.Enqueue((src, j + 1),
                lists[src][j + 1]);
        }
    }
    return res;
}
```

The heap never holds more than k entries, so with N values in total the cost is O(N log k) time and O(k) extra space.

## Pattern 3: two heaps for a running median
The median is the middle value of the sorted data. Numbers keep arriving and you must report the median at any moment.

Split the numbers into a lower half and an upper half. You only ever need the **largest of the lower half** and the **smallest of the upper half**, so keep the lower half in a max-heap and the upper half in a min-heap. Keep the halves the same size, or let the lower half hold one extra.

```fig
numbers so far: 1 2 3 7 8 9

  lower half       upper half
  max-heap         min-heap
  {1, 2, 3}        {7, 8, 9}
  top = 3          top = 7

median = (3 + 7) / 2 = 5
```

With an odd count the lower half has the extra item and its top **is** the median.

To add a number: put it in the lower heap, then move the lower heap's top across to the upper heap. You do not have to work out which half the new number belongs in: if it was large, it is the lower heap's top and is the one that moves; if it was small, it stays and pushes the old top across. Either way nothing in the lower half is bigger than anything in the upper half. Then, if the upper heap is now the larger one, move its top back.

```fig
add  lower heap  upper heap  median
 4   {4}         {}          4
 1   {1}         {4}         2.5
 7   {1, 4}      {7}         4
 3   {1, 3}      {4, 7}      3.5

adding 7 in slow motion:
  into lower     {1, 7}  {4}
  top 7 across   {1}     {4, 7}
  upper bigger,
  4 moves back   {1, 4}  {7}
```

That is at most five heap operations (three adds, two removes): O(log n) per number, O(1) to read the median.

## Pattern 4: greedy scheduling, earliest end first
Many scheduling problems process events in time order and keep asking one question: of everything in progress, which finishes first? That is a min-heap ordered by finishing time.

The standard example: each meeting is `[start, end)`. How many rooms are needed so that no two meetings in a room overlap? Sort the meetings by **start**. Keep a min-heap of the end times of the rooms in use. For each meeting, look at the earliest end. If it is at or before this start, that room is free: remove its end time, and the meeting reuses the room. If even the earliest-ending room is still busy, they all are, and a new room is needed. Either way, add this meeting's end.

```cs
int MinRooms(int[][] iv) {
    Array.Sort(iv,
        (a, b) => a[0].CompareTo(b[0]));
    var ends = new PriorityQueue<int, int>();
    foreach (var m in iv) {
        if (ends.Count > 0
            && ends.Peek() <= m[0]) {
            ends.Dequeue();
        }
        ends.Enqueue(m[1], m[1]);
    }
    return ends.Count;
}
```

```fig
sorted by start; heap of end times

meeting   earliest end    ends heap
[0, 30)   new room        {30}
[5, 10)   30 > 5: new     {10, 30}
[10, 25)  10 <= 10: reuse {25, 30}
[15, 20)  25 > 15: new    {20, 25, 30}

rooms = heap size = 3
```

A removal is always followed by an add, so the heap never shrinks: its final size is the most rooms ever in use at once, which is the answer. `<=` is right because a meeting that ends at 10 frees its room for one that starts at 10.

Sorting by start is what makes this correct: every room in the heap then belongs to a meeting that started earlier, so the earliest-ending one is the right room to reuse. Sorted by end instead, it gives wrong answers. The cost is O(n log n): the sort, plus at most two heap operations per meeting.

## What a heap cannot do
- Search. Finding an arbitrary value means scanning the array: O(n). The heap only knows its top.
- List its contents in sorted order without emptying it. `UnorderedItems` gives you the raw array order. Sorted output means removing everything, which is O(n log n).
- Change or remove an entry in the middle. The usual workaround is **lazy deletion**: add a new entry with the new priority and leave the old one in. Keep the current priority of each item in an array or dictionary; when an entry reaches the top and its priority no longer matches that record, it is out of date, so skip it. {{bfs-graph|Dijkstra's shortest-path algorithm}} is built this way: a min-heap hands it the nearest unfinished node, and a node whose distance improves is added again.
- Keep ties in arrival order.

Choosing between the neighbours: if you need everything in order once, **sort**. If you need the smallest or largest again and again while items come and go, use a **heap**. If you must also remove arbitrary items or need both the min and the max, use `SortedSet<T>` (covered in {{csharp-collections}}), which costs O(log n) for all of that but stores no duplicates.

## Costs to know by heart
```fig
Enqueue, Dequeue        O(log n)
Peek, Count             O(1)
build from n items      O(n)
k best of n items       O(n log k)
merge k lists, N items  O(N log k)
remove all, in order    O(n log n)
search for a value      O(n)
```

Building a heap from a whole collection in one go (pass a collection of (element, priority) pairs to the constructor) is O(n), not O(n log n): most items sit near the bottom of the tree and only need to move a level or two.

Interviewers often ask why not just sort. The answer is the comparison in the last column: O(n log k) beats O(n log n) when k is much smaller than n, the heap needs only O(k) memory, and it works on a stream you cannot hold in memory all at once.
