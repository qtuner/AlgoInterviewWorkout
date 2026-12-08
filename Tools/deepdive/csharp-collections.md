## Why the container is half the answer
Most interview solutions are a loop plus one or two containers, and the container sets the cost. Asking "have I seen this value?" of a `List` scans every element: O(n) per question, O(n^2) for the whole loop. The same question to a `HashSet` is O(1). Same algorithm, different container, and one passes while the other times out.

So the first skill is matching the need to the type:

```fig
need                       use
position, append at end    List<T>
look up a value by key     Dictionary
seen it before?            HashSet
newest first               Stack
oldest first               Queue
smallest first, repeated   PriorityQueue
sorted, min and max        SortedSet
```

The second skill is knowing what each call returns and what throws, so you can write it without an IDE. All of these live in `System.Collections.Generic`.

## Arrays, List and LinkedList
An array has a fixed size, chosen when you create it, and starts out filled with zeros (or `null`, or `false`). A `List<T>` is an array that grows: it keeps spare room at the end and copies itself into a block twice the size when it runs out. That makes `Add` O(1) **amortised**, meaning on average once the rare copy is spread over all the cheap adds.

```cs
int[] arr = new int[3];      // 0, 0, 0
var list = new List<int> { 5, 8 };
list.Add(3);                 // 5, 8, 3
int last = list[^1];         // 3
list.Insert(0, 9);           // 9, 5, 8, 3
list.RemoveAt(0);            // 5, 8, 3
bool had = list.Remove(8);   // true: 5, 3
int at = list.IndexOf(7);    // -1
int n = list.Count;          // 2
```

`list[^1]` is the last element: `^1` means one from the end, the same as `list[list.Count - 1]`.

Work at the **end** is O(1). `Insert(0, x)`, `RemoveAt(0)`, `Remove(value)`, `Contains` and `IndexOf` are O(n), because elements have to be shifted or scanned. If you keep removing from the front, you wanted a `Queue`.

A `LinkedList<T>` is a chain of nodes. It cannot index by position, but if you hold a node it unlinks it in O(1). Its one common interview use is the LRU cache: a store of fixed size that, when full, throws out the entry that was used least recently. It is the last worked problem of this lesson, and the {{caches}} lesson covers it in full.

```cs
var order = new LinkedList<int>();
LinkedListNode<int> n7 = order.AddFirst(7);
order.AddFirst(4);               // 4, 7
order.Remove(n7);                // 4
int oldest = order.Last.Value;   // 4
```

## Dictionary: look up by key
A `Dictionary<TKey, TValue>` stores key and value pairs and finds the value for a key in O(1) on average. It does that by **hashing**: the key is turned into a number that says which slot (a **bucket**) to look in, so nothing is scanned. The price is that there is no order. A `foreach` hands you the pairs in no order you may rely on.

```cs
var d = new Dictionary<string, int>();
d["a"] = 1;                 // insert
d["a"] = 5;                 // overwrite
d.Add("b", 2);              // insert
// d.Add("b", 9);     throws: duplicate key
// int x = d["zz"];   throws: key not found
bool ok = d.TryGetValue("a", out int v);
                            // true, v = 5
int z = d.GetValueOrDefault("zz");  // 0
bool added = d.TryAdd("a", 7);  // false
bool has = d.ContainsKey("a");  // true
bool gone = d.Remove("b");      // true
int n = d.Count;                // 1
```

The rule to memorise: **reading** `d[key]` for a missing key throws `KeyNotFoundException`, while **writing** `d[key] = v` never throws. `d[key]++` reads before it writes, so it throws the first time a key appears. That is why the counting idiom goes through `GetValueOrDefault`, and grouping goes through `TryGetValue`:

```cs
cnt[x] = cnt.GetValueOrDefault(x) + 1;

if (!groups.TryGetValue(key, out var g)) {
    g = new List<string>();
    groups[key] = g;
}
g.Add(item);
```

To walk a dictionary: `foreach (var kv in d)` gives `kv.Key` and `kv.Value`. `d.Keys` and `d.Values` give one side only.

## HashSet: keys with no values
A `HashSet<T>` is a dictionary with only the keys: a collection of distinct values with O(1) add, remove and membership test.

```cs
var seen = new HashSet<int>();
bool a = seen.Add(4);        // true: new
bool b = seen.Add(4);        // false: ignored
bool c = seen.Contains(4);   // true
bool e = seen.Remove(9);     // false: absent
int n = seen.Count;          // 1
var uniq = new HashSet<int>(
    new[] { 1, 1, 2 });      // holds 1, 2
```

Nothing here throws. Because `Add` reports whether the value was new, one call both tests and inserts: `if (!seen.Add(x))` reads as "x was already there".

## Stack and Queue
Both keep items in arrival order and differ only in which end you take from. A `Stack<T>` returns the **newest** item (last in, first out). A `Queue<T>` returns the **oldest** (first in, first out).

```cs
var st = new Stack<int>();
st.Push(1); st.Push(2); st.Push(3);
int a = st.Pop();        // 3
int b = st.Peek();       // 2, not removed

var q = new Queue<int>();
q.Enqueue(1); q.Enqueue(2); q.Enqueue(3);
int c = q.Dequeue();     // 1
int f = q.Peek();        // 2, not removed
```

On an empty container `Pop`, `Dequeue` and `Peek` throw `InvalidOperationException`. Guard with `Count > 0` (the usual loop is `while (q.Count > 0)`) or use the `Try` form, which returns `false` instead of throwing:

```cs
if (st.TryPop(out int top)) {
    // top holds the removed item
}
```

Stack: matching brackets, undo, and depth-first search (DFS), which explores by following one path to its end before backing up to try the next (see {{dfs-tree}}). Queue: breadth-first search (BFS), which visits everything one step from the start, then everything two steps away (see {{bfs-tree}}), and anything else processed in arrival order.

## PriorityQueue: smallest first
A `PriorityQueue<TElement, TPriority>` hands back the entry with the **smallest priority**, whatever order entries went in. Each entry is two things: the element you get back, and the priority it is ordered by. The {{heap}} lesson explains how it works inside.

```cs
var pq = new PriorityQueue<string, int>();
pq.Enqueue("b", 5);
pq.Enqueue("a", 9);
pq.Enqueue("c", 1);
string x = pq.Dequeue();    // "c"
string y = pq.Peek();       // "b"
pq.TryDequeue(out string el, out int pr);
                            // "b" and 5
```

- Element first, priority second. Swapped `int` arguments compile and give wrong answers.
- For largest first, negate the priority: `pq.Enqueue(x, -x)`, or pass a reversed comparer (see the template).
- Equal priorities come out in no guaranteed order.
- It cannot search, remove from the middle, or change a priority. To change one, enqueue the element again with the new priority and skip the old entry when it comes out.

`Enqueue` and `Dequeue` are O(log n), `Peek` is O(1).

## SortedSet and SortedDictionary
These keep their contents **in sorted order at all times**, using a balanced {{dfs-tree|binary search tree}}: a branching structure that holds the values in order and stays shallow, so any value is about log2(n) steps from the top. Add, remove and lookup are all O(log n): slower than hashing, but you get order.

```cs
var ss = new SortedSet<int> { 5, 1, 9 };
bool a = ss.Add(5);       // false: no dups
int lo = ss.Min;          // 1
int hi = ss.Max;          // 9
ss.Remove(1);             // 5, 9
var mid = ss.GetViewBetween(4, 8);
                          // holds only 5
```

Choose it over a `PriorityQueue` when you need both the smallest and the largest, or must remove an arbitrary value. Two traps: it silently drops duplicates (store `(value, id)` tuples to keep them), and `Min` on an empty `SortedSet<int>` returns 0 instead of throwing.

`SortedDictionary<K, V>` is the same tree with a value on each key. Use it like a `Dictionary`; its `foreach` visits keys in ascending order.

## Nearest value: floor and ceiling
A sorted set can also answer "which stored value is closest to `x`?". The **ceiling** of `x` is the smallest element `>= x`. The **floor** is the largest element `<= x`. `SortedSet` has no method named for either. You take a **view**, the part of the set between two bounds (both bounds included), and read its `Min` or `Max`.

```cs
var ss = new SortedSet<int> { 10, 20, 30 };
var up = ss.GetViewBetween(15, int.MaxValue);
int ceil = up.Min;            // 20
var down = ss.GetViewBetween(int.MinValue, 15);
int floor = down.Max;         // 10
var none = ss.GetViewBetween(31, int.MaxValue);
int cnt = none.Count;         // 0
int bad = none.Min;           // 0, no error
```

The last two lines are the trap. When nothing lies in the range the view is empty, and `Min` and `Max` of an empty set return the default value, 0 for `int`. That looks like a real answer. Guard every read with the view's `Count`:

```cs
if (up.Count > 0) {
    int c = up.Min;    // a real element
}
```

Because the bounds are included, `x` itself comes back when it is in the set: the ceiling of 20 is 20.

A view's `Count` is not guaranteed to be O(1). When speed matters, test the whole set instead of the view: a ceiling of `x` exists exactly when `ss.Count > 0 && ss.Max >= x`, and a floor when `ss.Count > 0 && ss.Min <= x`.

## What can be a key
Hash containers decide "is this the same key?" by comparing keys for equality. Numbers, `char`, `string` and tuples compare by **value**: equal contents mean the same key. Arrays and lists compare by **reference**: two separate array objects are never equal, even when they hold the same numbers.

```cs
var bad = new HashSet<int[]>();
bad.Add(new[] { 1, 2 });
bool a = bad.Contains(new[] { 1, 2 });
                               // false

var good = new HashSet<(int, int)>();
good.Add((1, 2));
bool b = good.Contains((1, 2));  // true
```

For a grid cell use an `(r, c)` tuple. For a variable-length sequence build a string key such as `string.Join(",", arr)`. Tuples also order themselves by first item, then second, which is why they work inside a `SortedSet` and as a `PriorityQueue` priority.

## Mistakes after time away from C#
- Arrays and strings have `Length`. Every collection has `Count`.
- `new List<int>(n)` is an **empty** list with room for n. `list[0]` throws. `new int[n]` is n zeros.
- `new List<int>[n]` is an array of n nulls. Each slot needs its own `new List<int>()`.
- `new int[n][]` is n null rows. `new int[n, m]` is one block, read as `a[i, j]`.
- For `int[n, m]` the sizes are `a.GetLength(0)` and `a.GetLength(1)`. `a.Length` is n * m.
- Convert with `list.ToArray()` and `new List<int>(arr)`. Both copy, O(n).
- Adding to or removing from a `List` inside a `foreach` over it throws on the next step.
- `var b = a;` copies the reference, not the list. Use `new List<int>(a)` for a real copy.
- Coming from Java: the indexer does not return null for a missing key. It throws.

The copy rule bites in backtracking, a search that builds each candidate answer in one working list, adding and removing items as it goes (see {{backtracking-basic}}): `res.Add(path)` stores the same list you keep changing, so every saved result ends up identical. Store `new List<int>(path)`.

## Costs to know by heart
```fig
List   Add, [i], remove last    O(1)
List   Insert, Remove, Contains O(n)
Dictionary, HashSet: all        O(1)
Stack, Queue: all               O(1)
PriorityQueue Enqueue, Dequeue  O(log n)
PriorityQueue Peek              O(1)
SortedSet Add, Remove, Contains O(log n)
LinkedList add, remove a node   O(1)
```

The hash O(1) is an average and includes hashing the key, so a string key of length L costs O(L) per operation. The O(1) for `Add`, `Push` and `Enqueue` is amortised. Everything holds n items in O(n) space.
