## The problem: groups that keep merging
You have `n` items, and facts arrive one at a time: "a and b are connected". Two people become friends, a cable joins two computers, two accounts turn out to share an email. Between the facts you must answer questions: are x and y in the same group now? How many groups are there?

Two obvious designs each fail one half. Keep the raw links and search through them for every question (a depth-first search, DFS, which the {{dfs-graph}} lesson teaches): adding a link is instant, but each question walks the whole web of links. Or keep a group label on every item: a question is one comparison, but merging two groups means relabelling every member of one of them.

```fig
               add a link   same group?
search again   O(1)         O(V + E)
relabel        O(n)         O(1)
union-find     about O(1)   about O(1)
```

**Union-find** does both in almost constant time. The name is its two operations: **Find** (which group is x in?) and **Union** (merge the groups of a and b). It is also called a disjoint set union, or DSU.

## One array of parent pointers
Each group elects one member as its **representative**. Then "same group?" becomes "same representative?".

The whole structure is one array, `parent`. `parent[x]` is some other member of x's group, one step closer to the representative. The representative points at itself and is called the **root**. Drawn out, each group is a tree whose arrows point **up**:

```fig
index:    0  1  2  3  4  5
parent:   0  0  2  0  1  1

      0          2
     / \
    3   1
       / \
      4   5
```

There are two groups: {0, 1, 3, 4, 5} with root 0, and {2} alone. To find the group of 5, follow the pointers: 5 goes to 1, 1 goes to 0, and 0 points at itself, so the root is 0. Nothing stores children. Nobody ever asks "who is in this group", only "which group is x in", and upward pointers are enough for that.

## Find and Union, the plain version
At the start every item is alone, so every item is its own root: `parent[i] = i`.

```cs
int[] parent = new int[n];
for (int i = 0; i < n; i++) parent[i] = i;

int Find(int x) {
    while (parent[x] != x) x = parent[x];
    return x;
}

void Union(int a, int b) {
    int ra = Find(a), rb = Find(b);
    if (ra != rb) parent[rb] = ra;
}
```

`Union` finds both roots and, if they differ, hangs one root under the other. Here is `parent` after every call, with n = 6:

```fig
               0 1 2 3 4 5
start          0 1 2 3 4 5
Union(0, 3)    0 1 2 0 4 5
Union(1, 4)    0 1 2 0 1 5
Union(4, 5)    0 1 2 0 1 1
Union(3, 5)    0 0 2 0 1 1
```

In `Union(4, 5)`, item 4 is not a root. `Find(4)` is 1, so 5 is hung under 1. In `Union(3, 5)` the roots are 0 and 1, and the single write `parent[1] = 0` moves the whole group {1, 4, 5}: all of them reach 1, and 1 now reaches 0. The result is the picture above.

**Link the roots, never the arguments.** Suppose `Union(3, 5)` had written `parent[5] = 3`. The array becomes 0 1 2 0 1 3. Now `Find(5)` is 0 but `Find(4)` is still 1: items 4 and 5 were in one group and have been torn apart, because only 5 moved.

## Why the plain version is too slow
`Find` costs one step per level it climbs, and nothing stops the trees from growing tall. Four unlucky unions on five items:

```fig
               0 1 2 3 4
Union(1, 0)    1 1 2 3 4
Union(2, 1)    1 2 2 3 4
Union(3, 2)    1 2 3 3 4
Union(4, 3)    1 2 3 4 4

0 -> 1 -> 2 -> 3 -> 4     a chain
```

`Find(0)` now takes 4 steps. With 100,000 items it takes 99,999, on every call, and you are back to O(n) per question. The cost of `Find` is the depth of the node, so the whole game is keeping the trees **shallow**. Two small fixes do that.

## Fix 1: union by size
Keep a second array where `size[r]` is the number of items in the tree of root `r` (all 1 at the start). When merging, hang the **smaller** tree under the root of the larger one.

```cs
bool Union(int a, int b) {
    int ra = Find(a), rb = Find(b);
    if (ra == rb) return false;
    if (size[ra] < size[rb]) {
        (ra, rb) = (rb, ra);
    }
    parent[rb] = ra;
    size[ra] += size[rb];
    return true;
}
```

The swap makes `ra` the bigger root. The same four unions as before:

```fig
               0 1 2 3 4
Union(1, 0)    1 1 2 3 4
Union(2, 1)    1 1 1 3 4
Union(3, 2)    1 1 1 1 4
Union(4, 3)    1 1 1 1 1

before:  0 -> 1 -> 2 -> 3 -> 4
after:   0, 2, 3 and 4 all -> 1
```

In `Union(2, 1)` root 2 has size 1 and root 1 has size 2, so 2 goes under 1, not the other way round. The chain never forms.

Why it works: an item gets one level deeper only when its tree is hung under another tree, and that other tree is at least as big. So each extra level means the item's group at least **doubled**. A group can double only log2(n) times before it contains everything. No item is ever deeper than log2(n): about 10 levels for a thousand items, 20 for a million.

**Union by rank** is the same idea with a different measure: store an upper bound on each tree's height and hang the lower tree under the taller. Size is the handier one, because problems often ask how big a group is. Only a root's entry is meaningful: read `size[Find(x)]`.

## Fix 2: path compression
`Find` climbs a path to the root. Having learned the root, it can re-point every item on that path **straight at the root**, so nobody has to climb that path again.

```cs
int Find(int x) {
    if (parent[x] != x) {
        parent[x] = Find(parent[x]);
    }
    return parent[x];
}
```

The recursive call returns the root, and the assignment stores it as x's new parent. On the chain from before:

```fig
before:  0 -> 1 -> 2 -> 3 -> 4
parent:  1 2 3 4 4

Find(0) climbs 0, 1, 2, 3, 4 (root)
then, on the way back:
  parent[3] = 4      1 2 3 4 4
  parent[2] = 4      1 2 4 4 4
  parent[1] = 4      1 4 4 4 4
  parent[0] = 4      4 4 4 4 4

after:   0, 1, 2 and 3 all -> 4
```

That one call was slow. Every later `Find` on any of those items is a single step. A slow call pays for itself by flattening the tree.

## Both fixes together, step by step
Put the size-based `Union` and the compressing `Find` in one class, add a counter `Count` that starts at n and drops by one on every successful union, and you have the lesson's template. The same calls as in the plain trace, plus two more:

```fig
               parent
               0 1 2 3 4 5   Count
start          0 1 2 3 4 5   6
Union(0, 3)    0 1 2 0 4 5   5
Union(1, 4)    0 1 2 0 1 5   4
Union(4, 5)    0 1 2 0 1 1   3
Union(3, 5)    1 1 2 0 1 1   2
Union(0, 4)    no change     2
Find(3)        1 1 2 1 1 1   2
```

`Union(3, 5)` differs from the plain version. The roots are 0 (size 2) and 1 (size 3), so the smaller root 0 goes under 1. `Union(0, 4)` finds root 1 twice, returns `false` and leaves `Count` alone: the two were already connected.

After `Union(3, 5)` item 3 still points at 0, which is no longer a root. That is fine. `Find(3)` climbs 3, 0, 1 and then re-points 3 at 1. It is also why you must never test `parent[a] == parent[b]`: before that `Find`, `parent[3]` is 0 and `parent[4]` is 1 although they are in the same group. Always compare `Find(a) == Find(b)`.

## What you build on it
- How many groups: run all the unions, read `Count`.
- Same group: `Find(a) == Find(b)`.
- How big is x's group: `size[Find(x)]`.
- Cheapest way to connect everything: sort the links by cost and keep a link only when `Union` returns `true`. This method is called Kruskal's algorithm.

The `bool` from `Union` is the most used part. When links have no direction (an undirected graph), a link whose two ends **already** share a root adds nothing new: it closes a cycle, a loop of links. Feed the links in one at a time and watch for `false`:

```fig
link 0-1   roots 0, 1   joined
link 1-2   roots 0, 2   joined
link 3-4   roots 3, 4   joined
link 0-2   roots 0, 0   false: cycle
```

Items must be indexes `0..n-1`. Anything else is mapped first: strings through a `Dictionary<string, int>`, a grid cell (r, c) as `r * cols + c`. If labels run from 1 to n, allocate n + 1 slots.

## What near-constant means
```fig
                 per Find or Union
neither fix      O(n)
one fix only     O(log n)
both fixes       O(alpha(n))
memory           O(n), two int arrays
```

With both fixes, any run of m operations costs O(m * alpha(n)) in total. Alpha is the inverse Ackermann function. It grows so slowly that it is at most 4 for any n a computer could ever hold. In plain words: each operation costs a handful of steps however large the input is, so you may treat it as O(1). In an interview say "effectively constant, inverse Ackermann" and move on.

The bound is **amortised**: it is a promise about the total over many calls, not about each call. One `Find` can still climb a long path. But that climb flattens the path, so the same expensive walk cannot happen twice.

## When it fits, and when it does not
- Links arrive over time and questions come in between: union-find. This is its home ground.
- The links are all known up front and you look at them once: one DFS or BFS walk ({{dfs-graph}}, {{bfs-graph}}) is just as fast and needs no extra structure.
- You need the actual path, or the fewest steps: BFS. Union-find knows **whether**, never **how**.
- The links have a direction (prerequisites): {{topological-sort}} or DFS. Union-find ignores direction and would report cycles that do not exist.
- Links are removed: it cannot split a group. If all the operations are known up front, process them backwards so each removal becomes a union.
