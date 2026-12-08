## Visiting a tree level by level
A **level** of a tree is all the nodes at the same distance from the root. The root alone is level 1, its children are level 2, and so on. A node's level number is also called its **depth**. (Some problems number the root 0 instead. Check the example.)

```fig
        5          level 1
      /   \
     9     2       level 2
    / \     \
   4   7     8     level 3
      /
     6             level 4
```

Many questions are about levels: list the values row by row, give the rightmost node of each row, find the leaf closest to the root. Recursion (depth-first search, DFS, taught in {{dfs-tree}} along with the tree words root, child and leaf) is the wrong shape for these. It dives down one branch and visits 5, 9, 4, 7, 6, 2, 8: it reaches the deepest node, 6, before it has even seen 2.

**Breadth-first search** (BFS) visits in the order 5, then 9 2, then 4 7 8, then 6: every node of one level before any node of the next. It uses no recursion. It uses a loop and a queue.

## A queue: first in, first out
A **queue** is a line of people. You join at the back and leave from the front, so items come out in the order they went in. Compare a stack, where the newest item comes out first.

```cs
var q = new Queue<int>();
q.Enqueue(4);          // joins at the back
q.Enqueue(7);
q.Enqueue(1);
int a = q.Peek();      // 4, stays in line
int b = q.Dequeue();   // 4, removed
int c = q.Dequeue();   // 7
int left = q.Count;    // 1
```

`Enqueue`, `Dequeue`, `Peek` and `Count` are all O(1). `Dequeue` and `Peek` throw `InvalidOperationException` on an empty queue, so loops run on `q.Count > 0`.

## How a queue produces level order
The rule is one sentence: take the node at the front, visit it, and put its children at the back, left child first. Start with only the root in the queue and repeat until the queue is empty.

```fig
queue, front on left  take  add at back
[5]                   5     9, 2
[9, 2]                9     4, 7
[2, 4, 7]             2     8
[4, 7, 8]             4     nothing
[7, 8]                7     6
[8, 6]                8     nothing
[6]                   6     nothing

visit order: 5 9 2 4 7 8 6
```

Why this gives levels: a child always joins **behind** everything that is already waiting. Level 3 nodes are only added while a level 2 node is being taken out, so each of them stands behind every level 2 node still in line. First in, first out then guarantees that all of level 2 leaves before any of level 3. The same argument repeats for every level.

Put a stack in place of the queue and the same loop becomes depth-first: the newest child is taken first, so the walk dives. The container decides the order.

## Where does one level end?
Look at the row `[2, 4, 7]` in the trace. The queue holds one node of level 2 and two nodes of level 3, with nothing marking the border. The visit order is right, but the grouping into levels is lost.

The fix rests on one fact: **at the moment a level is about to start, the queue holds exactly that level and nothing else**. It is true at the beginning, when the queue holds only the root. And if the queue holds exactly one level, then taking those nodes out and adding their children leaves exactly the next level.

So at that moment, read the size once, `int n = q.Count`, and take out exactly `n` nodes. This is the **level-size snapshot**. Children added in the meantime stand behind those `n` nodes and are left for the next round.

```fig
round  queue at start  n  queue at end
1      [5]             1  [9, 2]
2      [9, 2]          2  [4, 7, 8]
3      [4, 7, 8]       3  [6]
4      [6]             1  []
```

## The loop in C#
This version reports the largest value on each level. The structure is the same for every level problem.

```cs
List<int> LevelMax(TreeNode root) {
    var res = new List<int>();
    if (root == null) return res;
    var q = new Queue<TreeNode>();
    q.Enqueue(root);
    while (q.Count > 0) {
        int n = q.Count;
        int best = int.MinValue;
        for (int i = 0; i < n; i++) {
            TreeNode node = q.Dequeue();
            best = Math.Max(best, node.val);
            if (node.left != null) {
                q.Enqueue(node.left);
            }
            if (node.right != null) {
                q.Enqueue(node.right);
            }
        }
        res.Add(best);
    }
    return res;
}
```

On the tree above it returns `[5, 9, 8, 6]`.

- The `null` test on the root and on each child keeps `null` out of the queue, so `node.val` is always safe.
- The outer `while` runs once per level. The inner `for` runs once per node of that level.
- Code before the `for` sets up one level, code inside it sees one node, code after it finishes one level.

## Why the snapshot must come first
A tempting shortcut is to drop `n` and write the bound as `i < q.Count`. The count is not fixed during the loop: it falls by one at every `Dequeue` and rises with every `Enqueue`, while `i` keeps climbing. The loop then stops at an arbitrary place.

```fig
bound i < q.Count, same tree

round  takes     should take
1      5 9 2     5
2      4 7       9 2
3      8         4 7 8
4      6         6
```

In round 1 the queue grows as fast as `i` does, so the loop runs straight on into level 2. The result still has four groups, which makes the bug easy to miss on a quick test. Reading `q.Count` into `n` once, before the loop, freezes the size of the level.

## Three patterns from one changed line
**One value per level.** Sum, maximum, average or count: start it before the `for`, update it inside, store it after. `LevelMax` above is this pattern.

**The last node of each level.** Inside the `for`, the node at `i == n - 1` is the rightmost node of its level. Collecting those gives the view of the tree from the right: `[5, 2, 8, 6]`. Following only `right` links from the root gives 5, 2, 8 and misses the 6, which hangs under the left side.

**Stop at the first hit.** BFS meets nodes in order of depth, so the first node with some property is also the shallowest one with it. To find the depth of the nearest leaf, keep a `depth` counter that starts at 1 and goes up after each round, and return it at the first leaf:

```fig
depth 1   take 5      not a leaf
depth 2   take 9, 2   not leaves
depth 3   take 4      leaf: return 3

7 and 8 are still queued, 6 never was
```

A leaf has **no** children. Node 2 has one child, so it is not a leaf, even though its left side is `null`. A depth-first walk must look down every branch before it can be sure which leaf is nearest. BFS can stop.

## Carrying extra data in the queue
Sometimes each node needs a companion value: its depth, its column, its position within the level. Put a tuple in the queue.

```cs
var q = new Queue<(TreeNode node, int d)>();
q.Enqueue((root, 1));
var (node, d) = q.Dequeue();
// a child is enqueued as (node.left, d + 1)
```

With the depth travelling next to each node you can even drop the snapshot, but then you find the end of a level by watching `d` change. The snapshot loop is usually the cleaner choice and is the standard form.

## BFS or DFS?
- BFS words: level, row, layer, nearest, shallowest, closest to the root, rightmost or leftmost of each row.
- DFS words: height, diameter (the longest path between two nodes), subtree sum, root-to-leaf path. A node's answer is built from its children or its ancestors.
- Either works: visit every node, count nodes, find a value. Pick the one you write fastest.

Memory differs. BFS holds a level, DFS holds a path. A wide, shallow tree is cheap for DFS and costly for BFS. A deep, thin tree is the reverse, and BFS cannot overflow the call stack (the limited memory that holds unfinished recursive calls).

On a general graph (things connected in any pattern, not only parent to child; see {{bfs-graph}}) the same queue loop needs a `visited` set, a record of the nodes already queued, because a node can be reached by several routes. In a tree each node is reached only through its parent, so it enters the queue once and no set is needed.

## Costs to know by heart
```fig
time                     O(n)
queue, widest level w    O(w)
queue, perfect tree      O(n)
queue, chain             O(1)
Enqueue, Dequeue, Peek   O(1)
```

Time is O(n) although the loops are nested: each node is enqueued once and dequeued once, so the inner loop runs n times in total across all rounds. The queue never holds more than one level plus the part of the next level built so far. In a **perfect** tree (every level full) the last level has about n / 2 nodes, which is the worst case. Do not fake the queue with a `List` and `RemoveAt(0)`: that call shifts every item and costs O(n) each time.
