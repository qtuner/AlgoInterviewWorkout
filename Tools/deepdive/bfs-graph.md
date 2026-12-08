## What a graph is, and what BFS finds
A **graph** is a set of **nodes** (also called vertices) joined by **edges**. Rooms and doors, people and friendships, web pages and links are all graphs. Two nodes that share an edge are **neighbours**. A **path** is a chain of edges from one node to another, and its length is the number of edges on it.

```fig
0 --- 1 --- 2
|           |
3 --- 4 --- 5
```

From 0 to 5 there are two paths: 0, 1, 2, 5 and 0, 3, 4, 5, both of length 3. The **distance** between two nodes is the length of the shortest path between them.

**Breadth-first search (BFS)** walks the graph outward from a start node and reaches every node by a shortest path. That is the reason to choose it: any question that says fewest steps, minimum moves or nearest, where every step costs the same, is a BFS. A graph where every edge counts as 1 is called **unweighted**.

## From edge list to adjacency list
The input is usually a node count `n` and an **edge list**, an array of pairs. Walking needs the opposite view, "who are the neighbours of node u?", so the first step is to build an **adjacency list**: one list of neighbours per node.

```cs
int n = 6;
int[][] edges = {
    new[] {0, 1}, new[] {1, 2}, new[] {0, 3},
    new[] {3, 4}, new[] {4, 5}, new[] {2, 5} };

var g = new List<int>[n];
for (int i = 0; i < n; i++) {
    g[i] = new List<int>();
}
foreach (var e in edges) {
    g[e[0]].Add(e[1]);
    g[e[1]].Add(e[0]);
}
```

```fig
g[0]: 1, 3      g[3]: 0, 4
g[1]: 0, 2      g[4]: 3, 5
g[2]: 1, 5      g[5]: 4, 2
```

These edges are **undirected** (usable both ways), so each one is added to both ends' lists. For one-way (**directed**) edges keep only the first `Add`. The first loop matters: `new List<int>[n]` is an array of nulls until you fill it.

## Rings and a queue
Picture the start node dropped into water. BFS handles the start, then every node one edge away, then every node two edges away, like rings spreading out:

```fig
distance 0:   0
distance 1:   1  3
distance 2:   2  4
distance 3:   5
```

A **queue** produces that order with no extra effort. It is first in, first out: the node that has waited longest is handled next. So the neighbours found first are also expanded first, and nothing from ring 2 can jump ahead of ring 1.

```cs
var q = new Queue<int>();
q.Enqueue(7);
q.Enqueue(9);
int front = q.Peek();     // 7, still queued
int a = q.Dequeue();      // 7
int b = q.Dequeue();      // 9
int left = q.Count;       // 0
```

`Enqueue` adds at the back, `Dequeue` removes from the front, `Peek` looks at the front. `Dequeue` and `Peek` throw on an empty queue, so every BFS loops on `q.Count > 0`.

## BFS step by step
```cs
var seen = new bool[n];
var q = new Queue<int>();
q.Enqueue(0);
seen[0] = true;
while (q.Count > 0) {
    int u = q.Dequeue();
    foreach (int v in g[u]) {
        if (seen[v]) continue;
        seen[v] = true;
        q.Enqueue(v);
    }
}
```

`seen` is the **visited set**: one flag per node saying "already in the queue or already handled". Here is every step on the graph above. The front of the queue is on the left.

```fig
                     queue   seen
start                [0]     {0}
take 0, add 1 3      [1, 3]  {0,1,3}
take 1, add 2        [3, 2]  {0,1,2,3}
take 3, add 4        [2, 4]  {0,1,2,3,4}
take 2, add 5        [4, 5]  all six
take 4, add nothing  [5]     all six
take 5, add nothing  []      all six
```

Nodes left the queue in the order 0, 1, 3, 2, 4, 5: ring by ring. When 1 was taken, its neighbour 0 was skipped because it was already seen. Without `seen` the walk would bounce between 0 and 1 forever.

A tree ({{bfs-tree}}) needs no visited set, because you only move from parent to child and each node has one parent, so there is one way in. A graph edge can be walked back, and a loop like the ring above gives two ways in to node 5.

## Why the first arrival is the shortest
Everything at distance 1 enters the queue while the start is being handled. Nodes at distance 2 can only be added while a distance 1 node is being handled, so they all sit behind the distance 1 nodes. The same holds for every later ring. So nodes leave the queue **in order of distance**.

Now take a node at true distance d. One of its neighbours is at distance d - 1, and that neighbour is handled before anything farther out, so the node is added then, by a path of d edges. It cannot be added earlier: a node handled earlier is closer than d - 1 and cannot be its neighbour, or its distance would be less than d.

Depth-first search (DFS, the other standard walk, taught in {{dfs-graph}}) has no such guarantee. It follows the first neighbour as far as it goes. From 0 on this graph it walks 0, 1, 2, 5, 4, 3 and reaches node 3 after five edges, although 3 is next door. DFS answers "is there a path". BFS answers "what is the shortest path".

## Mark when you enqueue, not later
In the code, `seen[v] = true` sits next to `q.Enqueue(v)`. A common mistake is to mark a node only when it is dequeued. Between those two moments the node is waiting in the queue, still unmarked, and every other neighbour that is handled meanwhile adds it again:

```fig
marking at dequeue (wrong)
take 2, add 5        [4, 5]
take 4, add 5 again  [5, 5]
take 5               [5]
take 5 again         []
```

Node 5 has two neighbours in the previous ring, so it is queued twice. In general a node is queued again by every neighbour that is handled while it waits. Each copy is then handled in its turn and queues **its** unmarked neighbours again, so the copies multiply from ring to ring. On an open 10 by 10 grid this loop makes 184,755 enqueues for 100 cells: one for every shortest path to each cell. The queue no longer fits in O(V), and anything you count per ring is wrong.

Adding `if (seen[u]) continue;` right after the dequeue stops the multiplying, but a node can still be queued once per neighbour. The queue then holds up to E entries, and `q.Count` is no longer the size of a ring.

Marking at enqueue gives the rule that makes BFS linear: **each node enters the queue at most once**. Mark the start node the same way.

## Measuring the distance
The loop above visits in the right order but does not say how far each node is. There are two standard ways to find out.

**Level by level.** At the top of the `while`, the queue holds exactly one ring. Save `int size = q.Count`, dequeue exactly `size` nodes, then add 1 to a counter. Use the saved `size`, not `q.Count`, because the queue grows while you work through the ring. This is the lesson's template. Searching for node 5:

```fig
dist 0   size 1   ring [0]
dist 1   size 2   ring [1, 3]
dist 2   size 2   ring [2, 4]
dist 3   size 1   ring [5]   found: 3
```

**A distance per node.** Keep `int[] dist` filled with -1 and set `dist[v] = dist[u] + 1` when `v` is enqueued. The array doubles as the visited set, since -1 means not seen yet:

```fig
node      0   1   2   3   4   5
start     0  -1  -1  -1  -1  -1
take 0    0   1  -1   1  -1  -1
take 1    0   1   2   1  -1  -1
take 3    0   1   2   1   2  -1
take 2    0   1   2   1   2   3
```

A node that still holds -1 at the end cannot be reached from the start.

## Pattern: recovering the route
To return the path itself and not just its length, remember who discovered each node. When `v` is enqueued from `u`, store `parent[v] = u`. On our graph, with 0 as its own parent:

```fig
node     0  1  2  3  4  5
parent   0  0  1  0  3  2

walk back from 5:  5, 2, 1, 0
reversed:          0, 1, 2, 5
```

Start at the target, follow parents until you reach the start, then reverse the list. Each node gets its parent once, at enqueue time, and that parent lies on a shortest path, so the route is a shortest one. Storing a whole path inside every queue entry also works, but it copies up to V nodes per entry.

## Pattern: states instead of nodes
Often there is no graph in the input at all. A **state** (a number, a string, a lock combination) plays the node, and a legal move plays the edge. You generate neighbours when you need them. Example: start at 1, a move either adds 1 or doubles. What is the fewest moves to reach `target` (from 1 to 1,000,000)?

```cs
int MinMoves(int target) {
    var seen = new HashSet<int> { 1 };
    var q = new Queue<int>();
    q.Enqueue(1);
    int steps = 0;
    while (q.Count > 0) {
        int size = q.Count;
        for (int i = 0; i < size; i++) {
            int x = q.Dequeue();
            if (x == target) return steps;
            foreach (int nx in
                     new[] { x + 1, x * 2 }) {
                if (nx > target) continue;
                if (seen.Add(nx)) q.Enqueue(nx);
            }
        }
        steps++;
    }
    return -1;
}
```

```fig
target = 10
steps 0   ring [1]
steps 1   ring [2]
steps 2   ring [3, 4]
steps 3   ring [6, 5, 8]
steps 4   ring [7, 10, 9]   found: 4
```

The states are not `0..n-1`, so the visited set is a `HashSet<int>`. `seen.Add` returns `false` when the value is already there, which tests and marks in one call. It matters at once: from 1, both moves give 2, and the second is dropped. Skipping values above `target` keeps the search finite, since no move goes down. The answer 4 is the route 1, 2, 4, 5, 10.

## When edges have weights: Dijkstra
So far every edge counted as 1. In a **weighted graph** each edge carries a number, its **weight**: the minutes on a road, the price of a flight, the delay on a network link. The length of a path is now the **sum of its weights**, and the shortest path is the one with the smallest sum, however many edges it has.

```fig
(0)--7--(1)--6--(4)
 |      /|      /
 2    3  1    2
 |  /    |  /
(2)--8--(3)

node numbers in brackets,
weights on the edges
```

Plain BFS gets this graph wrong. It reaches node 1 over the single edge from 0, at cost 7, but the route 0, 2, 1 costs 2 + 3 = 5. Node 4 is worse: the fewest edges is 0, 1, 4 at cost 13, while the cheapest route, 0, 2, 1, 3, 4, uses four edges and costs 8. The proof that the first arrival is the shortest needed every step to cost the same.

**Dijkstra's algorithm** (named after its inventor, pronounced "dike-stra") fixes the order of the walk. Keep `dist[v]`, the cheapest total found so far from the start to each node: 0 for the start, infinity for the rest. Then repeat: take the node with the **smallest** `dist` that has not been handled yet, and handle it. Taking it **settles** it: its distance is final. "Smallest next" is the job of a min-heap (the {{heap}} lesson), which replaces the queue.

Handling a node `u` means looking at every edge from `u` to a neighbour `v` with weight `w` and asking whether going through `u` beats what `v` has now. If `dist[u] + w < dist[v]`, lower `dist[v]` to that sum. This test-and-lower step is called **relaxing** the edge.

The adjacency list now holds pairs: `g[u]` is a list of `(to, w)` tuples. An undirected edge between `a` and `b` with weight `w` is stored twice, as `g[a].Add((b, w))` and `g[b].Add((a, w))`.

```cs
int[] Dijkstra(List<(int to, int w)>[] g,
               int src) {
    int n = g.Length;
    var dist = new int[n];
    Array.Fill(dist, int.MaxValue);
    dist[src] = 0;
    var pq = new PriorityQueue<int, int>();
    pq.Enqueue(src, 0);
    while (pq.TryDequeue(out int u, out int d)) {
        if (d > dist[u]) continue;
        foreach (var (v, w) in g[u]) {
            if (d + w < dist[v]) {
                dist[v] = d + w;
                pq.Enqueue(v, dist[v]);
            }
        }
    }
    return dist;
}
```

Each heap entry is a node (the element) with a distance (the priority). `TryDequeue` returns `false` when the heap is empty; otherwise it hands back the node `u` with the smallest priority and that priority `d`. `int.MaxValue` plays infinity: a node that still holds it at the end cannot be reached.

When `dist[v]` drops, the entry for `v` that is already in the heap ought to move up. Textbooks call that **decrease-key**, and `PriorityQueue` has no such call: it cannot change the priority of an entry it already holds. So the code uses **lazy deletion**. It enqueues a second entry for `v` with the better distance and leaves the old one in.

The old one surfaces later with a `d` larger than `dist[u]`: it is **stale**, and the first line of the loop skips it. The test must be `>`: a fresh entry has `d == dist[u]`, and `>=` would skip those too.

Here is every pass of the loop on the graph above, starting from node 0. Entries are written (node, distance), and "-" means infinity.

```fig
pop     relaxed           dist 0..4
start                     0  -  -  -  -
(0,0)   1 to 7, 2 to 2    0  7  2  -  -
(2,2)   1 to 5, 3 to 10   0  5  2 10  -
(1,5)   3 to 6, 4 to 11   0  5  2  6 11
(3,6)   4 to 8            0  5  2  6  8
(1,7)   stale: 7 > 5      0  5  2  6  8
(4,8)   nothing better    0  5  2  6  8
(3,10)  stale: 10 > 6     0  5  2  6  8
(4,11)  stale: 11 > 8     0  5  2  6  8
```

Node 1 was first priced at 7 over the direct edge, then lowered to 5 when node 2 was handled. From then on the heap held two entries for node 1. Its contents after each pop, smallest first:

```fig
start    (0,0)
(0,0)    (2,2) (1,7)
(2,2)    (1,5) (1,7) (3,10)
(1,5)    (3,6) (1,7) (3,10) (4,11)
(3,6)    (1,7) (4,8) (3,10) (4,11)
(1,7)    (4,8) (3,10) (4,11)
(4,8)    (3,10) (4,11)
(3,10)   (4,11)
(4,11)   empty
```

(1,5) came out first and did the work. (1,7) came out two passes later, failed `7 > 5` and was dropped. Eight entries were enqueued for five nodes, and three of them were stale. Each node was handled exactly once, in order of distance: 0, 2, 1, 3, 4. The result is `dist` = 0, 5, 2, 6, 8.

## Dijkstra: why it works, cost, limits
Why is the node that comes out of the heap final? Every other entry in the heap is at least as far from the start, and no weight is negative. Any other route to this node would have to leave the settled nodes through one of those entries and then add more edges, so it cannot be shorter. This is the BFS argument again, with "ring" replaced by "smallest total so far".

The cost is **O((V + E) log V)**. Each node is handled once, because every later entry for it is stale. Handling a node scans its edge list once, so each edge is relaxed at most once per direction, and a relaxation enqueues at most one entry. The heap therefore sees at most 2E + 1 entries for an undirected graph, and each enqueue or dequeue costs O(log E). E is at most V^2, so log E is at most 2 log V, which is why the bound is written with log V. Many people say O(E log V). Memory is O(V + E).

To return the route as well, set `parent[v] = u` at every successful relaxation and walk back from the target, as in the route pattern above.

**Negative weights break it.** The argument needs every extra edge to add zero or more. Take one-way edges 0 to 1 costing 2, 0 to 2 costing 5, and 2 to 1 costing -4. Node 1 leaves the heap first, at distance 2, and counts as settled. But 0, 2, 1 costs 5 - 4 = 1. A version that marks nodes as finished returns 2, which is wrong.

The lazy code above does lower `dist[1]` to 1 and then handles node 1 a second time, along with everything reached through it. So "each node once" no longer holds, the time bound is gone, and a cycle whose weights add up to less than zero keeps it looping forever. Ask whether weights can be negative before you choose.

Two relatives, so the names are not a surprise. **Bellman-Ford** is the shortest-path algorithm for graphs that do have negative weights: it relaxes every edge, V - 1 times over, with no heap, in O(V * E). **0-1 BFS** is for graphs where every weight is 0 or 1: a queue that accepts items at both ends replaces the heap, a neighbour reached over a 0 edge goes in at the front and one reached over a 1 edge at the back, and the cost stays O(V + E).

**When the answer is still plain BFS.** Dijkstra is needed only when edges cost different amounts. If every edge costs the same (one hop, one move, a fixed fee per edge), the first arrival is already the cheapest: use the queue, and multiply the edge count by the fee if you must. Dijkstra would return the same numbers with more code and an extra log factor. Read what is being minimised: "fewest stops" is BFS even on a map that also lists distances.

## When to use it, and what it costs
- Fewest steps, minimum moves, shortest transformation, every move costing the same: BFS.
- Distance to the nearest of several starts: enqueue all of them first, each at distance 0.
- Any path will do, every path is wanted, or you need to find a cycle in a directed graph: DFS ({{dfs-graph}}) is simpler.
- Edges with different costs, none negative: Dijkstra's algorithm, from the two sections above. BFS counts edges, not total cost.
- A grid of cells: the same idea with cells as nodes, taught in {{bfs-matrix}}.

```fig
Enqueue, Dequeue, Peek  O(1)
build adjacency list    O(V + E)
BFS time                O(V + E)
seen plus queue         O(V)
Dijkstra time           O((V + E) log V)
```

V is the number of nodes and E the number of edges. Each node is enqueued once, so there are at most V dequeues, and each dequeue scans that node's list once. All the lists together hold 2E entries for an undirected graph. For a state graph, replace V by the number of reachable states and E by states times moves per state.
