## The problem: an order that breaks no rule
You have a set of tasks and a list of rules of the form "X must be done before Y": courses with prerequisites, build targets with dependencies, steps of a recipe. You want one complete order of all the tasks that breaks none of the rules, or the news that no such order exists.

`Array.Sort` cannot do this. Sorting needs to compare **any** two items, and here most pairs have no rule between them, while other rules are only implied through a chain (0 before 2, 2 before 3, so 0 before 3). There is no single key to sort by.

The tool is a **graph**: the tasks are **nodes**, and every rule is an arrow, a **directed edge**, from the task that goes first to the task that goes later. A **topological order** is a list of all the nodes in which every arrow points forward. Producing one is called a topological sort.

## Arrows and indegree
Six tasks, numbered 0 to 5, and six rules. Read `0 ---> 2` as "0 before 2".

```fig
0 ---> 2 ---> 3
       ^      |
       |      v
1 -----+      5
|             ^
+----> 4 -----+
```

The key number for each node is its **indegree**: how many arrows point **into** it. That is the number of things that must happen before it. Node 2 has indegree 2 (it waits for 0 and for 1). Nodes 0 and 1 have indegree 0: nothing stands in front of them.

```fig
node        0  1  2  3  4  5
indegree    0  0  2  1  1  2
```

The arrows leaving a node matter too: they are the tasks it unlocks. Node 1 points at 2 and 4.

A **cycle** is a chain of arrows that returns to its start, such as 2 before 3, 3 before 5, 5 before 2. With a cycle no order can exist, because each of those tasks would have to come before itself. A directed graph without cycles is called a **DAG** (directed acyclic graph), and exactly those have a topological order.

## Building the graph in C#
Two structures are filled in the same loop: the **adjacency list** `g`, where `g[u]` lists the nodes that `u` points at, and the array `indeg` of indegrees.

```cs
int n = 6;
int[][] edges = {
    new[] {0, 2}, new[] {1, 2}, new[] {1, 4},
    new[] {2, 3}, new[] {3, 5}, new[] {4, 5} };

var g = new List<int>[n];
for (int i = 0; i < n; i++) {
    g[i] = new List<int>();
}
var indeg = new int[n];
foreach (var e in edges) {
    g[e[0]].Add(e[1]);
    indeg[e[1]]++;
}
```

```fig
g[0]: 2         indeg[0] = 0
g[1]: 2, 4      indeg[1] = 0
g[2]: 3         indeg[2] = 2
g[3]: 5         indeg[3] = 1
g[4]: 5         indeg[4] = 1
g[5]: (empty)   indeg[5] = 2
```

Here a pair `[u, v]` means u first. The two lines in the loop must agree: the node that receives the arrow is the one added to a list **and** the one whose count goes up.

Many problems state the pair the other way round. The classic course prerequisites problem (this lesson's template and first worked problem) gives pairs `[a, b]` that mean course b must be taken before course a, so the arrow is b -> a and the lines become `g[p[1]].Add(p[0])` and `indeg[p[0]]++`. Decide the direction out loud before you type these two lines. Getting it backwards produces the reverse order.

## Kahn's algorithm: take what is ready
A node with indegree 0 is **ready**: nothing has to come before it, so it is safe to put next in the output.

Once it is in the output, the rules it was part of are satisfied. So cross out its outgoing arrows: every node it points at now waits for one thing fewer, which means subtracting 1 from that node's indegree. If the result is 0, that node has just become ready.

A queue (a first-in, first-out line, `Queue<int>` in C#, covered in {{csharp-collections}}) holds the ready nodes that are not yet output. That is the whole algorithm:

```cs
var q = new Queue<int>();
for (int i = 0; i < n; i++) {
    if (indeg[i] == 0) q.Enqueue(i);
}
var order = new List<int>();
while (q.Count > 0) {
    int u = q.Dequeue();
    order.Add(u);
    foreach (int v in g[u]) {
        indeg[v]--;
        if (indeg[v] == 0) q.Enqueue(v);
    }
}
```

Why the result is valid: a node enters the queue only when its count reaches 0, and the count only drops when one of its prerequisites is output. So every node comes after all of its prerequisites.

No visited set is needed. A count reaches 0 exactly once, so each node is enqueued exactly once.

## Kahn's algorithm step by step
Each row shows the indegrees and the queue **after** that step. The front of the queue is on the left.

```fig
         indegree of
         0 1 2 3 4 5    queue
seed     0 0 2 1 1 2    [0, 1]
take 0   0 0 1 1 1 2    [1]
take 1   0 0 0 1 0 2    [2, 4]
take 2   0 0 0 0 0 2    [4, 3]
take 4   0 0 0 0 0 1    [3]
take 3   0 0 0 0 0 0    [5]
take 5   0 0 0 0 0 0    []

output: 0, 1, 2, 4, 3, 5
```

Three moments to study. Taking 0 lowers node 2 from 2 to 1: it is **not** ready, it still waits for 1. Taking 1 lowers node 2 to 0 and node 4 to 0, so both join the queue. Taking 4 lowers node 5 only to 1, and it has to wait until 3 is taken.

Check the output against the picture: every arrow goes from an earlier position to a later one.

## How a cycle shows up
Add one rule, 5 before 2. Now 2, 3 and 5 chase each other: 2 -> 3 -> 5 -> 2. Run the same code:

```fig
         indegree of
         0 1 2 3 4 5    queue
seed     0 0 3 1 1 2    [0, 1]
take 0   0 0 2 1 1 2    [1]
take 1   0 0 1 1 0 2    [4]
take 4   0 0 1 1 0 1    []

output: 0, 1, 4    3 of 6 nodes
```

The queue runs dry with nodes left over. Nodes 2, 3 and 5 each still wait for one prerequisite, and that prerequisite is another stuck node, so none of them ever reaches 0. Anything that depends on a stuck node is stuck as well.

The reverse also holds, which is what makes the test safe. Every leftover node waits for another leftover node. Follow those waits from node to node and, with only finitely many nodes, you must come back to one you already passed. So leftovers always mean a cycle, and no leftovers means the order is complete.

So the cycle test is one comparison after the loop: `order.Count < n` means there is a cycle and no valid order. There is no need to search for the cycle. For a yes or no question ("can all courses be finished?") count the dequeues and skip the list.

## Many valid orders
An order is rarely unique. The six-task graph has 7 valid orders, for example 1, 0, 2, 3, 4, 5. Kahn's algorithm returns one of them, and which one depends on how you pick among the ready nodes.

**Is the order forced?** Whenever the queue holds two nodes at once, either could go next, so there are at least two orders. The order is unique only if the queue never holds more than one node. Here the seed is `[0, 1]`, so it is not unique.

**The smallest order.** If the question wants the smallest ready node first each time, replace the queue with a min-heap, a container that always hands back its smallest item (the {{heap}} lesson shows how it works). In C# it is `PriorityQueue<int, int>`, and you enqueue with `pq.Enqueue(v, v)`:

```fig
with Queue:          0, 1, 2, 4, 3, 5
with PriorityQueue:  0, 1, 2, 3, 4, 5
```

The difference appears after 2 is taken. Nodes 4 and 3 are both ready. The queue hands out 4 because it arrived first. The heap hands out 3 because it is smaller.

## Counting rounds
Suppose any number of ready tasks may be done at the same time. How many rounds are needed? Everything in the queue at the start of a round can go together, and what those nodes unlock forms the next round. Save `int size = q.Count`, dequeue exactly `size` nodes, then add 1 to the round counter.

```fig
round 1:   0  1
round 2:   2  4
round 3:   3
round 4:   5
```

Four rounds, which is the number of nodes on the longest chain: 0, 2, 3, 5. No schedule can beat the longest chain, and taking everything ready each round achieves it.

## The other method: DFS
There is a second way, built on depth-first search (DFS), the walk that the {{dfs-graph}} lesson teaches. From each unvisited node, follow arrows as deep as possible, and append a node to a list at the moment it is **finished**, meaning everything it points at is already done. A node is appended after everything that must come later, so the list is a valid order backwards.

```fig
finish order:   5, 3, 2, 0, 4, 1
reversed:       1, 4, 0, 2, 3, 5
```

Each node carries a state: 0 not visited, 1 entered but not finished, 2 finished. `Visit` returns `false` as soon as it meets a cycle.

```cs
bool Visit(List<int>[] g, int u, int[] state,
           List<int> done) {
    state[u] = 1;
    foreach (int v in g[u]) {
        if (state[v] == 1) return false;
        if (state[v] == 0 &&
            !Visit(g, v, state, done)) {
            return false;
        }
    }
    state[u] = 2;
    done.Add(u);
    return true;
}
```

`done.Add(u)` sits after the loop, so it runs only when everything `u` points at is finished. An arrow into a state 1 node leads back into a call that is still open, and that is a cycle: with the rule 5 before 2 added, the walk 0, 2, 3, 5 finds node 2 in state 1 and gives up. An arrow into a state 2 node is skipped, because that node is already in `done`.

```cs
int[] DfsOrder(int n, List<int>[] g) {
    var state = new int[n];
    var done = new List<int>();
    for (int i = 0; i < n; i++) {
        if (state[i] == 0 &&
            !Visit(g, i, state, done)) {
            return new int[0];
        }
    }
    done.Reverse();
    return done.ToArray();
}
```

The loop starts a walk from every node still in state 0, so nothing is missed. On the six-task graph `Visit(0)` goes 0, 2, 3, 5. Node 5 points at nothing and finishes first, then 3, 2 and 0 on the way back: `done` is 5, 3, 2, 0. The next start is 1. Its arrow to 2 is skipped, it visits 4, whose arrow to 5 is skipped too, so 4 finishes and then 1. That is the finish order in the figure, and `Reverse` turns it into the answer.

The reversed list is another of the 7 valid orders. This method needs three node states to detect a cycle and recurses as deep as the longest chain. Kahn's algorithm is usually the safer choice in an interview: no recursion, and the cycle check, the rounds and the uniqueness test come almost for free.

## Recognising it, and what it costs
- "Must come before", prerequisites, dependencies, build or install order: topological sort.
- "Can everything be finished?" or "are these rules contradictory?": the same loop, used as a cycle test.
- An order hidden in pairwise hints (letters of an unknown alphabet): make each item a node and each hint an arrow.
- Connections with no direction (undirected) and groups: {{dfs-graph}} or {{union-find}}. This technique needs arrows.
- Fewest steps from A to B: breadth-first search, {{bfs-graph}}. A position in the order is not a distance.
- Every item has its own key, like a deadline: just sort.

Most of the work is the modelling. Say what a node is, then make an arrow u -> v mean "u comes before v".

```fig
build lists and counts   O(V + E)
Kahn's loop              O(V + E)
with a min-heap          O(V log V + E)
memory                   O(V + E)
```

V is the number of nodes and E the number of rules. Each node is enqueued and dequeued once. Each arrow is looked at once, when the node it leaves is dequeued. The lists store E entries, and the counts, the queue and the output are V each.
