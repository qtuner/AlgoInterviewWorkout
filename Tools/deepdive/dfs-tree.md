## Trees and the words used for them
A **binary tree** is a set of nodes. Each node holds a value and up to two links, `left` and `right`, to other nodes. The node at the top is the **root**. The nodes a node links to are its **children**, and it is their **parent**. A node with no children is a **leaf**.

```fig
        8
       / \
      3   10
     / \    \
    1   6    14
```

Here 8 is the root, and 1, 6 and 14 are leaves. Any node together with everything below it is a **subtree**: 3 with 1 and 6 is a complete small tree of its own. The **height** of a tree is the number of nodes on its longest path from the root down to a leaf: 3 here. A missing child is `null`.

The **depth** of a node is the same count from the root down to it, so "maximum depth" is the height. Some problems count links (**edges**) instead of nodes, which gives one less.

```cs
class TreeNode {
    public int val;
    public TreeNode left, right;
}
```

**Depth-first search** (DFS) visits a tree by going as far down one branch as it can, then coming back and taking the next branch. It is written with recursion.

## Recursion: one function, one node
The trick that keeps tree code short is to write a function that deals with **one node only** and let it call itself for the two children. This one counts nodes:

```cs
int Count(TreeNode node) {
    if (node == null) return 0;
    int l = Count(node.left);
    int r = Count(node.right);
    return l + r + 1;
}
```

Read it as a promise: "give me any node and I return how many nodes are in its subtree". To keep the promise for one node, **trust** it for the children: the left count, plus the right count, plus 1 for the node itself. You do not trace into the children. You assume the two calls work and check only this one node's arithmetic.

The first line is the **base case**: the input that is answered without recursing, which is what makes the calls stop. An empty subtree has 0 nodes. Using `null` as the base case, not "is this a leaf", removes every special case: a leaf is 0 + 0 + 1, a node with one child works, and so does an empty tree.

## The call stack, step by step
How can one function be busy with several nodes at once? Every call gets its own **frame**: a private copy of its parameter `node` and its locals `l` and `r`. When a call calls a child, it pauses on that line and its frame waits. The waiting frames are the **call stack**, newest on top. When the top call returns, its frame is thrown away and the one below continues with the returned value.

```fig
call stack    what happens
[8]           8 starts, goes left
[8, 3]        3 starts, goes left
[8, 3, 1]     1: both sides null
[8, 3]        1 returned 1, so l = 1
[8, 3, 6]     6: both sides null
[8, 3]        6 returned 1, so r = 1
[8]           3 returned 3, so l = 3
[8, 10]       10: left is null, l = 0
[8, 10, 14]   14: both sides null
[8, 10]       14 returned 1, so r = 1
[8]           10 returned 2, so r = 2
[]            8 returned 6
```

Calls on `null` are left out: each one returns 0 at once.

Two things to notice. The stack always holds exactly **one path** from the root to the node being worked on, so it never grows beyond the height of the tree (plus one frame for a `null` call). That is why DFS needs O(h) memory, not O(n). And when 1 returns, the frame for 3 is exactly as it was left: it knows it was waiting for its left side and moves on to the right.

## Returning up: answers from the children
`Count` shows the first direction in which information moves: **up**. Each call returns one fact about its own subtree, and the parent combines the two facts it receives. The combining can only happen **after** both calls have returned.

```fig
node  from left  from right  returns
1     0          0           1
6     0          0           1
3     1          1           3
14    0          0           1
10    0          1           2
8     3          2           6
```

The rows are in the order the calls finish: children always before their parent.

To design one of these, ask: what single value does my parent need from me? Only the base value and the return line change. Height is `1 + Math.Max(l, r)` with base 0. A sum is `l + r + node.val` with base 0. "Is every node valid" is `l && r` plus a check on this node, with base `true`.

One trap: what the parent needs is not always the final answer. The longest path between any two nodes bends at some node and uses the left height plus the right height. But a parent can extend only **one** side of a child, so the function still returns the height and records `l + r` in a field.

## Height or a failure signal in one pass
A tree is **height-balanced** when, at **every** node, the heights of the two subtrees differ by at most 1. The direct check calls a separate height function at every node, which walks the same subtrees again and again: O(n^2) on a chain.

One pass is enough, because a postorder call already holds both heights when it finishes. Let the function return either the height of its subtree or -1, meaning "something below me is unbalanced". A real height is never negative, so -1 cannot be mistaken for one. A special value used as a signal like this is a **sentinel**.

```cs
int Check(TreeNode node) {
    if (node == null) return 0;
    int l = Check(node.left);
    if (l == -1) return -1;
    int r = Check(node.right);
    if (r == -1) return -1;
    if (Math.Abs(l - r) > 1) return -1;
    return 1 + Math.Max(l, r);
}
```

The tree is balanced when `Check(root) != -1`. Here is the example tree with one more node, 15, added as the right child of 14:

```fig
node  l   r    returns
1     0   0    1
6     0   0    1
3     1   1    2
15    0   0    1
14    0   1    2
10    0   2    -1  differ by 2
8     2   -1   -1  passed up
```

Node 10 has no left child (height 0) and a right subtree of height 2, so it fails. The root does not compare anything: it sees the -1 and hands it on.

The two early returns are what carry a failure to the top. Leave them out and -1 goes into the arithmetic as if it were a height. Take a chain 1, 2, 3, 4 that only goes left. Node 2 sees heights 2 and 0 and returns -1. The root then computes `Math.Abs(-1 - 0)`, which is 1, passes its own test and returns 1: "balanced". The early returns also save work, because after a failure on the left the right side is never visited.

Balanced does not mean that all leaves are at nearly the same depth. A balanced tree of 12 nodes can have leaves at depth 3 and at depth 5. That is why the test compares two heights at every node and not the depths of the leaves.

## Passing down: knowledge from ancestors
The second direction is **down**. A node cannot see its ancestors, so when the answer depends on them, the parent hands the child what it needs as a **parameter**. Example: collect the sum of every root-to-leaf path.

```cs
void PathSums(TreeNode node, int sum,
              List<int> res) {
    if (node == null) return;
    sum += node.val;
    if (node.left == null
        && node.right == null) {
        res.Add(sum);
        return;
    }
    PathSums(node.left, sum, res);
    PathSums(node.right, sum, res);
}
```

```fig
call              sum after +=
PathSums(8, 0)    8
PathSums(3, 8)    11
PathSums(1, 11)   12   leaf: record
PathSums(6, 11)   17   leaf: record
PathSums(10, 8)   18
PathSums(14, 18)  32   leaf: record

res = [12, 17, 32]
```

Each frame has its **own copy** of `sum`, because an `int` is passed by value. The call for node 1 raises its copy to 12 and returns, but the frame for 3 still holds 11 and hands that same 11 to node 6. Nothing has to be undone. `res` is the opposite case: a `List` is a reference, so every frame adds to the one shared list, which is what collecting needs.

Here the work happens **before** the recursive calls, the reverse of `Count`. Note the leaf test: both children `null`. Node 10 has one child, so it is not a leaf and records nothing.

## The three visit orders
A call touches its node at three moments: before going left, between left and right, and after right. Where you put the work gives the three classic orders.

```cs
void Visit(TreeNode node, List<int> res) {
    if (node == null) return;
    // preorder: res.Add(node.val) here
    Visit(node.left, res);
    // inorder: res.Add(node.val) here
    Visit(node.right, res);
    // postorder: res.Add(node.val) here
}
```

```fig
preorder   8 3 1 6 10 14   node first
inorder    1 3 6 8 10 14   node between
postorder  1 6 3 14 10 8   node last
```

- **Preorder**: every parent before its children. The order for passing state down, for copying a tree, and for serialising it (writing it out as text from which it can be rebuilt later).
- **Postorder**: every child before its parent. The order whenever a node needs its children's answers, as in `Count`.
- **Inorder**: left subtree, node, right subtree. Its main use is the binary search tree.

A binary search tree (BST) keeps every value in a node's left subtree smaller than the node and every value in its right subtree larger. The example tree is one, which is why its inorder came out sorted. BSTs get their own section below.

## The same walk with your own stack
Recursion borrows the runtime's call stack, and that stack is small. A tree shaped like a chain hundreds of thousands of nodes deep can overflow it, and in .NET a stack overflow cannot be caught: the process dies. The fix is to hold the pending nodes yourself in a `Stack<TreeNode>`.

```cs
List<int> Preorder(TreeNode root) {
    var res = new List<int>();
    if (root == null) return res;
    var st = new Stack<TreeNode>();
    st.Push(root);
    while (st.Count > 0) {
        TreeNode node = st.Pop();
        res.Add(node.val);
        if (node.right != null) {
            st.Push(node.right);
        }
        if (node.left != null) {
            st.Push(node.left);
        }
    }
    return res;
}
```

The right child is pushed **first**. A stack hands back the newest item, so the left child comes out first, as preorder requires.

```fig
stack, top on right   pop   push
[8]                   8     10, 3
[10, 3]               3     6, 1
[10, 6, 1]            1     nothing
[10, 6]               6     nothing
[10]                  10    14
[14]                  14    nothing

output: 8 3 1 6 10 14
```

Inorder needs a different loop, because a node must wait on the stack until its left side is done. Push everything down the left edge, pop a node, visit it, then repeat from its right child.

```cs
var st = new Stack<TreeNode>();
TreeNode cur = root;
while (cur != null || st.Count > 0) {
    while (cur != null) {
        st.Push(cur);
        cur = cur.left;
    }
    cur = st.Pop();
    res.Add(cur.val);
    cur = cur.right;
}
```

On the example this pushes 8, 3, 1, pops 1 and 3, pushes 6, and ends with 1 3 6 8 10 14. The test needs both parts: at the start only `cur` is set, and after a node with no right child only the stack has work. The BST section below stops this loop early to find the k-th smallest value.

## Binary search trees
A **binary search tree** (BST) is a binary tree with one rule about its values. At **every** node, everything in its left subtree is smaller than the node and everything in its right subtree is larger. The rule covers whole subtrees, not just the two children. The example tree obeys it:

```fig
        8
       / \
      3   10
     / \    \
    1   6    14

under 8, left:   1 3 6    all < 8
under 8, right:  10 14    all > 8
under 3:   1 on the left, 6 on the right
```

The rule turns a lookup into a walk down **one path**. Compare the target with the node: equal means found, smaller means it can only be on the left, larger only on the right. Each step throws away a whole subtree, the way {{binary-search}} throws away half an array. Inserting is the same walk: the new value becomes a leaf at the spot where the search for it runs off the tree.

```cs
bool Contains(TreeNode node, int x) {
    while (node != null) {
        if (x == node.val) return true;
        node = x < node.val
            ? node.left : node.right;
    }
    return false;
}

TreeNode Insert(TreeNode node, int x) {
    if (node == null) {
        return new TreeNode { val = x };
    }
    if (x < node.val) {
        node.left = Insert(node.left, x);
    } else if (x > node.val) {
        node.right = Insert(node.right, x);
    }
    return node;
}
```

```fig
Contains 6   8: smaller, go left
             3: larger, go right
             6: found
Contains 9   8: larger, go right
             10: smaller, go left
             null: not there
Insert 9     same walk as Contains 9;
             the null becomes node 9,
             the left child of 10
```

Both read one node per level, so they cost O(h), where h is the height. `Insert` returns the root of the subtree it was given, so the call is `root = Insert(root, 9)`, which also covers an empty tree. A value that is already there is left alone: a BST normally holds each value once.

**Inorder gives sorted order.** Inorder visits the whole left subtree, then the node, then the whole right subtree. In a BST that reads: everything smaller, the node, everything larger, and the same is true inside each subtree. So the values come out ascending. After the insert the inorder is 1 3 6 8 9 10 14. That also gives the **k-th smallest** value: run the stack-based inorder loop from the previous section and stop at the k-th pop.

```cs
cur = st.Pop();
if (--k == 0) return cur.val;
cur = cur.right;
```

**Checking that a tree is a BST.** Comparing each node with its two children is not enough. Below, 9 is a correct right child of 3, yet it sits in the left subtree of 8:

```fig
        8
       / \
      3   10
     / \
    1   9

call                    result
InRange(8, -inf, +inf)  passes
InRange(3, -inf, 8)     passes
InRange(1, -inf, 3)     passes
InRange(9, 3, 8)        9 >= 8: false
```

The rule involves every ancestor, so each node has to be told the range its ancestors allow. That is the pass-down flow, and it is `InRange(node, lo, hi)` in the lesson's template: going left, the node's value becomes the new upper bound; going right, the new lower bound. Node 9 inherits "above 3" from its parent and "below 8" from the root, and fails the second.

Node 10 is never visited, because `&&` stops at the first `false`. The other test for a BST is that its inorder is strictly increasing; here it reads 1 3 9 8 10.

## Balanced trees and C#'s sorted types
O(h) is only as good as the height, and the height depends on the order in which the values arrived:

```fig
insert 1 2 3 4 5    insert 3 1 4 2 5

1                       3
 \                     / \
  2                   1   4
   \                   \   \
    3                   2   5
     \
      4             height 3
       \
        5
height 5
```

Sorted input is the worst case: every value goes to the right of the one before, the tree is a chain with h = n, and a search is a scan of a linked list. Insert 1,000 values in ascending order and the height is 1,000.

A tree is **balanced** when, at every node, the two subtrees have nearly the same height, as in the section on the failure signal. Then each step down discards about half of what is left, and the height is about log2(n). The count behind that: h full levels hold 1 + 2 + 4 + ... = 2^h - 1 nodes, so 10 levels hold 1,023 values and 20 levels hold over a million.

```fig
BST with n values   balanced      chain
height h            about log n   n
search, insert      O(log n)      O(n)
k-th smallest       O(log n + k)  O(n)
inorder, all        O(n)          O(n)
```

A **balanced search tree** (also called self-balancing) is a BST that repairs its own shape during every insert and delete by re-hanging a few nodes, so its height stays O(log n) whatever order the values arrive in. Red-black tree and AVL tree are the names of two such schemes. You will not be asked to implement the rebalancing in a coding round. You need to know that it exists and what it buys.

C#'s `SortedSet<T>` and `SortedDictionary<K, V>` are balanced search trees, and that is where their costs come from. `Add`, `Remove` and `Contains` each walk one path from the root: O(log n). `Min` and `Max` are the nodes farthest left and farthest right. `foreach` is an inorder walk, which is why it yields the values in sorted order. The {{csharp-collections}} lesson covers the calls.

A BST handed to you as a `TreeNode` in a problem comes with no such promise. Unless the problem says it is balanced, the honest cost of a search is O(h), and h can be n.

## Choosing the direction, and look-alikes
Before writing any code, ask two questions. What does a node need **from its children**? That becomes the return type. What does it need **from its ancestors**? Those become the parameters.

```fig
problem             direction
height, size, sum   up: return a value
path sum to a leaf  down: sum so far
valid BST           down: allowed range
longest path        up, plus a field
balanced            up: height or -1
```

What it gets confused with. If the question talks about levels, rows or the **nearest** node to the root, use breadth-first search (BFS), taught in {{bfs-tree}}: it visits the tree level by level, so it reaches nodes in order of depth, while DFS may dive into the deepest branch first.

On a general graph (things connected in any pattern, not only parent to child; see {{dfs-graph}}) the same recursion needs a `visited` set, because a graph can loop back or reach a node by two routes. A tree cannot.

## Costs to know by heart
```fig
time, any order         O(n)
call stack, balanced    O(log n)
call stack, chain       O(n)
BST search or insert    O(h)
```

Time is O(n) because each node is entered once and does constant work besides its two calls. Memory is the deepest the stack gets, the height h. A **balanced** tree, where the two sides of every node have similar heights, has about log2(n) levels. A chain, where every node has one child, has n. The bound breaks when a node does more than constant work, for example calling a separate height function from every node: O(n^2) on a chain.
