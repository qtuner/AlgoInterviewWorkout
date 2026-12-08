## What a graph is
A **graph** is a set of things plus the connections between them. The things are **nodes** (also called vertices) and each connection is an **edge**. Cities and roads, people and friendships, courses and prerequisites are all graphs. Two nodes joined by an edge are **neighbours**.

```fig
0 --- 1
|     |
2 --- 3      4 --- 5

6 nodes, 5 edges
```

Four words you need. An edge is **undirected** when it works both ways (a road) and **directed** when it works one way (course X is required for course Y). A **path** is a chain of edges from one node to another. A **cycle** is a path that returns to its start: 0, 1, 3, 2, 0 above. A **connected component** is a group of nodes that can all reach each other: the picture has two, {0, 1, 2, 3} and {4, 5}.

A tree (the structure walked in {{dfs-tree}}, the lesson that also introduces recursion and the call stack used below) is the tame special case: one piece, no cycle. A general graph drops both promises. There can be several routes to the same node, loops, and nodes you cannot reach at all.

**Depth-first search (DFS)** is one of the two standard ways to walk a graph: step to a neighbour, keep going as deep as you can, and back up only when there is nothing new ahead.

## From edge list to adjacency list
Problems usually give you the node count `n` and an **edge list**: an array of pairs. You cannot walk that directly, because finding the neighbours of one node would mean scanning every pair. So the first lines of almost every graph solution convert it into an **adjacency list**: for each node, the list of its neighbours.

```cs
int n = 6;
int[][] edges = {
    new[] {0, 1}, new[] {0, 2}, new[] {1, 3},
    new[] {2, 3}, new[] {4, 5} };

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
g[0]: 1, 2
g[1]: 0, 3
g[2]: 0, 3
g[3]: 1, 2
g[4]: 5
g[5]: 4
```

`g` is an array indexed by node, and `g[u]` is everything one step away from `u`. An undirected edge is stored **twice**, once in each end's list, so it can be walked from either side. For a directed graph keep only `g[e[0]].Add(e[1])`.

The first loop is not optional. `new List<int>[n]` creates an array of `n` nulls, not `n` empty lists.

## Why a graph needs a visited set
On a tree you recurse into the children and nothing else is needed. The pointers only lead downward and there is exactly one route to each node, so you can never arrive anywhere twice.

A graph breaks that in two ways. An undirected edge can be walked straight back: 0 lists 1, and 1 lists 0. And a cycle gives a second route to the same node. A DFS with no memory does this on our graph:

```fig
visit 0   first neighbour is 1
visit 1   first neighbour is 0
visit 0   first neighbour is 1
visit 1   ...
until the call stack overflows
```

The cure is one bit of memory per node, the **visited** set (`seen` in the code): mark a node when you first arrive, and never step into a marked node. Use `bool[] seen` when nodes are numbered `0..n-1` and a `HashSet<T>` for any other kind of label.

## DFS step by step
```cs
void Dfs(List<int>[] g, int u,
         bool[] seen, List<int> order) {
    seen[u] = true;
    order.Add(u);
    foreach (int v in g[u]) {
        if (!seen[v]) Dfs(g, v, seen, order);
    }
}
```

Here is `Dfs` started at node 0 of the graph above. The indentation is the depth of the recursion.

```fig
enter 0            seen {0}
  1 unseen: go
  enter 1          seen {0,1}
    0 seen: skip
    3 unseen: go
    enter 3        seen {0,1,3}
      1 seen: skip
      2 unseen: go
      enter 2      seen {0,1,2,3}
        0 seen: skip
        3 seen: skip
      back in 3: list finished
    back in 1: list finished
  back in 0
  2 seen: skip
done               order 0, 1, 3, 2
```

**Mark on entry.** `seen[u] = true` is the first statement, before the loop. If it came after the loop, the walk would step from 0 to 1, find 0 still unmarked, step straight back into 0, and bounce like that forever.

**Depth first** means the walk went 0, 1, 3, 2: all the way down one route before it looked at node 0's second neighbour. The call stack is the trail of breadcrumbs: when node 2 has nothing new, returning puts you back in node 3's loop.

Notice two more things. Nodes 4 and 5 were never reached: one call covers exactly the nodes reachable from its start. And node 2 was reached by the route 0, 1, 3, 2 (three edges) although the edge 0 to 2 exists. DFS finds **a** path, not the shortest one.

## The same walk with your own stack
Recursion depth equals the length of the route being followed. On a graph shaped like one long chain of 100,000 nodes that is 100,000 nested calls, and the call stack overflows. The fix is to keep the pending nodes in a `Stack<int>` yourself:

```cs
var seen = new bool[n];
var st = new Stack<int>();
st.Push(0);
seen[0] = true;
while (st.Count > 0) {
    int u = st.Pop();
    foreach (int v in g[u]) {
        if (seen[v]) continue;
        seen[v] = true;
        st.Push(v);
    }
}
```

`Push` puts a value on top, `Pop` removes and returns the top one (last in, first out), and `Pop` on an empty stack throws, hence the `Count` test. The top is on the right:

```fig
                 stack    seen
start            [0]      {0}
pop 0, push 1 2  [1, 2]   {0,1,2}
pop 2, push 3    [1, 3]   {0,1,2,3}
pop 3            [1]      {0,1,2,3}
pop 1            []       {0,1,2,3}
```

A node is marked **when it is pushed**, not when it is popped. If you waited for the pop, node 1 would be pushed by 0 and pushed again by 3, because it is still sitting unmarked on the stack. Marking at the push means every node goes in once.

The pop order (0, 2, 3, 1) differs from the recursive order because the stack takes the last pushed neighbour first. The set of nodes reached is the same, and for reachability that is all that matters.

The stack version covers "can it be reached" and "how many groups". Pattern 3 below also needs the moment a node is **finished**, which recursion gives for free (the line after the loop), so it stays recursive.

## Pattern 1: reachability and components
"Can A reach B" is one DFS from A that stops when it meets B. The answer has to travel back up through every call, so the method returns a `bool`:

```cs
bool Reach(List<int>[] g, int u, int dst,
           bool[] seen) {
    if (u == dst) return true;
    seen[u] = true;
    foreach (int v in g[u]) {
        if (seen[v]) continue;
        if (Reach(g, v, dst, seen)) return true;
    }
    return false;
}
```

Return `true` the moment one neighbour succeeds, and `false` only after the loop has tried them all. Writing `return Reach(g, v, dst, seen);` inside the loop is a common bug: it reports whatever the first neighbour says and never tries the others. On the graph above, 0 reaches 3 but not 5.

One DFS covers one component. To cover everything, loop over all nodes and start a new DFS from each node that is still unseen. Every start is a component nobody had reached before, so count the starts.

```fig
i = 0   unseen   count 1   marks 0 1 2 3
i = 1   seen     skip
i = 2   seen     skip
i = 3   seen     skip
i = 4   unseen   count 2   marks 4 5
i = 5   seen     skip

answer: 2 components
```

The lesson's template is exactly this loop. The same shape answers every "how many groups" question: islands (groups of touching land cells on a map), provinces (groups of connected cities), circles of friends. Starting only from node 0 is the classic bug: nodes 4 and 5 would never be looked at.

## Pattern 2: a cycle in an undirected graph
Running into an already seen node sounds like proof of a cycle. It is not, because every edge is stored twice: from node 1 you always see node 0, the node you just came from. That is the same edge backwards, not a second route.

So each call also receives its **parent**, the node it was entered from, and ignores it. Any **other** seen neighbour is a real second route, which means a cycle. The call is `HasCycle(g, v, u, seen)`, and the start node gets parent -1.

```fig
at 0, parent -1   1 unseen: go
at 1, parent 0    0 is parent: skip
                  3 unseen: go
at 3, parent 1    1 is parent: skip
                  2 unseen: go
at 2, parent 3    0 seen, not parent
                  => cycle
```

A graph is a tree exactly when this finds no cycle **and** the one DFS reached every node.

## Pattern 3: a cycle in a directed graph
With one-way edges, seen twice is not a cycle either. Take the edges 0->1, 0->2, 1->3, 2->3. Node 3 is reached by two routes, but nothing leads back, so there is no cycle. A directed cycle exists only when an edge points at a node that is **still on the current route**, meaning its call has started and not yet returned.

So each node gets one of three states: 0 not visited, 1 on the current route, 2 finished. Set 1 on entry and 2 just before returning. An edge into a 1 is a cycle: the route from that node down to here, plus this edge, is the loop. An edge into a 2 is harmless: everything reachable from that node was already explored and no loop turned up.

```fig
                 state of 0 1 2 3
enter 0                   1 0 0 0
enter 1                   1 1 0 0
enter 3                   1 1 0 1
finish 3                  1 1 0 2
finish 1                  1 2 0 2
enter 2                   1 2 1 2
  2->3: 3 is finished, fine
finish 2                  1 2 2 2
finish 0                  2 2 2 2
no cycle
```

Add the edge 3->0 and the walk stops early:

```fig
enter 0                   1 0 0 0
enter 1                   1 1 0 0
enter 3                   1 1 0 1
  3->0: 0 is on the route => cycle
```

If recursion depth is a worry, Kahn's algorithm, taught in {{topological-sort}}, detects a directed cycle with a queue and no recursion: it keeps removing nodes that have no incoming edge left, and the nodes of a cycle can never be removed.

## Pattern 4: copying a graph, and grids
Sometimes the graph is not an array of lists but a web of linked objects, and the task is to build an independent copy (Clone Graph). The copy must have the same shape, and nothing in it may point at an original node.

```cs
class Node {
    public int val;
    public List<Node> adj = new List<Node>();
    public Node(int v) { val = v; }
}

Node Clone(Node u, Dictionary<Node, Node> copy) {
    if (copy.TryGetValue(u, out Node c)) return c;
    c = new Node(u.val);
    copy[u] = c;
    foreach (Node v in u.adj) {
        c.adj.Add(Clone(v, copy));
    }
    return c;
}
```

The dictionary maps each original node to its copy, and it is also the visited set: a node that is already a key has been entered. For such a node `TryGetValue` returns `true` and hands back the existing copy, so every arrival at a node links to the **same** copy. Keys are compared by reference, so two nodes with equal `val` stay distinct. Start with `Clone(start, new Dictionary<Node, Node>())`. Three nodes that are all neighbours of each other:

```fig
Clone(1)  new 1'      copy has 1
  Clone(2)  new 2'    copy has 1 2
    Clone(1)  found, returns 1'
    Clone(3)  new 3'  copy has 1 2 3
      Clone(1)  found, returns 1'
      Clone(2)  found, returns 2'
  Clone(3)  found, returns 3'
```

`copy[u] = c` comes **before** the loop, for the same reason as mark on entry. Node 2's first neighbour is node 1, whose call is still open. If node 1 were registered only after its loop, that lookup would miss, a second copy of 1 would be made, and the recursion would circle the triangle until the stack overflowed.

**Flood fill** (recolour or measure a region of a grid) is the same DFS with no graph object at all: a cell is a node, the cells up, down, left and right are its neighbours, and overwriting the cell is the visited mark. The {{bfs-matrix}} lesson traces it step by step with a queue; a recursive DFS visits the same cells.

## DFS or something else?
- Can A reach B, how many groups, is everything connected: DFS. Any route will do.
- Fewest edges or fewest moves: breadth-first search (BFS), which spreads outward one step at a time ({{bfs-graph}}). DFS reached node 2 above by three edges when one was enough.
- An order in which every prerequisite comes first: {{topological-sort|topological sort}}.
- Edges keep arriving and you must answer "connected?" in between: {{union-find|union find}}, a structure that merges groups as edges arrive.
- A tree given by child pointers: plain tree DFS ({{dfs-tree}}), with no visited set.
- A grid of cells: the same DFS, where the neighbours are the cells up, down, left and right.

## Costs
```fig
build the adjacency list   O(V + E)
DFS over the whole graph   O(V + E)
seen array                 O(V)
call stack or Stack        O(V) worst
same DFS on a matrix       O(V^2)
```

V is the number of nodes and E the number of edges. Marking guarantees each node is entered once, and its list is scanned once at that moment. All lists together hold 2E entries (E if directed), so the total is V entries plus 2E neighbour checks. The loop inside the recursion looks nested, but it is not V times E.

The outer loop of Pattern 1 does not multiply the cost. Its DFS calls share one `seen` array, so together they still enter each node once.

With an adjacency **matrix** (`m[u][v] == 1` means an edge), finding the neighbours of one node scans a whole row of V cells, which gives O(V^2) however few edges there are.
