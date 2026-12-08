## The problem: list every possibility
Some questions want **every** answer, not one: every subset of a set, every ordering of a list, every legal way to place queens on a board. No trick lets you skip candidates, because each one must appear in the output. The job is to visit all of them, each exactly once, without losing track.

Nested loops cannot do it. Two loops list pairs and three list triples, but the number of loops would have to change with the input. Recursion (a method that calls itself, practised in {{dfs-tree}}) solves that: each call makes **one decision** and hands the rest to the next call. **Backtracking** is that recursion plus one habit: after trying a choice, undo it and try the next.

## The decision tree
Draw the choices as a tree. The top is the **root**, the empty start. Each line going down is a **branch**, one choice. Each point is a **node**, the partial answer built so far. A node with nothing below it is a **leaf**.

Here is the tree for all subsets of `[1, 2, 3]`. The rule at every node: you may add any element that sits **later** in the array than the last one you added.

```fig
              []
       /       |      \
     [1]      [2]     [3]
    /   \      |
 [1,2] [1,3] [2,3]
   |
[1,2,3]
```

Eight nodes, and they are exactly the eight subsets. The code never builds this tree in memory. It walks it **depth-first**: go down as far as possible, step back up one level, take the next branch. Stepping back up is the "backtrack".

## Choose, explore, un-choose
The walk keeps one list, `path`, holding the choices on the route from the root to where you are now. Going down a branch adds to the end of the list. Coming back up removes that same last item.

```cs
void Dfs(int[] a, int start,
         List<int> path, List<IList<int>> res) {
    res.Add(new List<int>(path));     // save
    for (int i = start; i < a.Length; i++) {
        path.Add(a[i]);               // choose
        Dfs(a, i + 1, path, res);     // explore
        path.RemoveAt(path.Count - 1);  // undo
    }
}
```

Started with `Dfs(a, 0, new List<int>(), res)` on `[1, 2, 3]`, every step looks like this:

```fig
step       path after   saved
start      []           []
add 1      [1]          [1]
add 2      [1,2]        [1,2]
add 3      [1,2,3]      [1,2,3]
remove 3   [1,2]
remove 2   [1]
add 3      [1,3]        [1,3]
remove 3   [1]
remove 1   []
add 2      [2]          [2]
add 3      [2,3]        [2,3]
remove 3   [2]
remove 2   []
add 3      [3]          [3]
remove 3   []
```

Read the middle column from top to bottom: `path` grows on the way down the tree, shrinks on the way up, and is empty again at the end. That is the rule that makes backtracking correct: **when a call returns, `path` is exactly as it was when the call began**. Every loop iteration can then trust the list. Leave out the remove and the next branch inherits a leftover element, so every later answer is wrong.

## Why you save a copy
There is one `path` list for the whole search. `res.Add(path)` would not store its current contents. It stores a **reference** to that one list (a pointer to it, not its contents; see {{memory-model}}), the same reference every time. The search then keeps changing the list and finally empties it.

```fig
res.Add(path)
  8 entries, all the same list:
  [] [] [] [] [] [] [] []

res.Add(new List<int>(path))
  [] [1] [1,2] [1,2,3]
  [1,3] [2] [2,3] [3]
```

`new List<int>(path)` is the copy constructor: a new list with the same items, a snapshot the search can no longer touch. The four calls you need:

- `path.Add(x)`: append at the end, O(1)
- `path.RemoveAt(path.Count - 1)`: remove the last item, O(1)
- `new List<int>(path)`: independent copy, O(length of path)
- `path.Count`: how many choices deep you are

## The start index: each set once
Why only later elements? Because `[1, 2]` and `[2, 1]` are the same subset and you want it once. Passing `i + 1` to the next level forces choices to be made in index order, so `[2, 1]` can never be built. What you pass down decides the kind of tree. Choosing 2 items from `[1, 2, 3]`:

```fig
pass i + 1   [1,2] [1,3] [2,3]

pass i       [1,1] [1,2] [1,3]
             [2,2] [2,3] [3,3]

pass 0       all 9 pairs, with both
             [1,2] and [2,1]
```

`i + 1` gives combinations: each element at most once. `i` lets the same element be chosen again, which is what "unlimited supply" problems need. Passing 0 throws the order rule away.

Equal values in the input need one more line. For `[1, 2, 2]` the plain code emits `[1, 2]` twice, once per 2. Sort first so equal values are neighbours, then skip a value equal to the one just tried at this level: `if (i > start && a[i] == a[i - 1]) continue;`. The test is `i > start`, not `i > 0`, so the first 2 at each level is still allowed and `[2, 2]` survives. That leaves 6 subsets instead of 8.

## Orderings need a used array
An ordering (a **permutation**) is different: `[1, 2]` and `[2, 1]` are both wanted. So every level may pick **any** element that is not already in the path. The loop starts at 0 every time, and a `bool[] used` remembers what is taken.

```fig
              []
      /        |        \
    [1]       [2]       [3]
    /  \      /  \      /  \
 [1,2][1,3][2,1][2,3][3,1][3,2]
   |    |    |    |    |    |
  123  132  213  231  312  321
```

Choosing now changes two things, so undoing must restore both, in reverse order:

```cs
for (int i = 0; i < a.Length; i++) {
    if (used[i]) continue;
    used[i] = true;
    path.Add(a[i]);
    Dfs(a, used, path, res);
    path.RemoveAt(path.Count - 1);
    used[i] = false;
}
```

Only the six leaves are complete orderings. So here the copy is saved only when `path.Count == a.Length`, followed by `return`. Subsets saved at every node because every node was an answer.

## Pruning: cut dead branches early
**Pruning** means refusing to walk into a branch that cannot contain an answer. It never changes the result, only the work. Task: pick numbers from `[2, 3, 5, 8]`, each at most once, that add up to 8. Carry down `need`, the amount still missing, and stop when the next number is already too big.

```cs
void Dfs(int[] a, int start, int need,
         List<int> path, List<IList<int>> res) {
    if (need == 0) {
        res.Add(new List<int>(path));
        return;
    }
    for (int i = start; i < a.Length; i++) {
        if (a[i] > need) break;       // prune
        path.Add(a[i]);
        Dfs(a, i + 1, need - a[i], path, res);
        path.RemoveAt(path.Count - 1);
    }
}
```

```fig
path     need   what happens
[]       8
[2]      6
[2,3]    3      5 > 3, stop
[2,5]    1      8 > 1, stop
[2]      6      8 > 6, stop
[3]      5
[3,5]    0      save
[3]      5      8 > 5, stop
[5]      3      8 > 3, stop
[8]      0      save
```

A path shows up a second time when the search has come back to it and tries its next number. That is 8 calls where the full subset tree has 16 nodes. For the numbers 1 to 10 with target 10 it is 43 calls instead of 1,024.

The line says `break`, not `continue`, because the array is sorted: if this number is too big, every later one is too. On unsorted input you could only skip one choice with `continue`. That is why so many solutions begin with `Array.Sort`.

## Backtracking on a grid
The path does not have to be a list. Word Search asks whether a word can be traced through a grid of letters by moving up, down, left or right, using each cell **at most once**. The choices made so far are the cells already walked, and the cheapest place to record them is the grid itself: overwrite a cell with `'#'` on the way in and put its letter back on the way out.

```cs
bool Dfs(char[][] g, string w,
         int r, int c, int k) {
    if (k == w.Length) return true;
    if (r < 0 || r >= g.Length) return false;
    if (c < 0 || c >= g[0].Length) return false;
    if (g[r][c] != w[k]) return false;
    g[r][c] = '#';                 // choose
    bool found =
        Dfs(g, w, r + 1, c, k + 1)
        || Dfs(g, w, r - 1, c, k + 1)
        || Dfs(g, w, r, c + 1, k + 1)
        || Dfs(g, w, r, c - 1, k + 1);
    g[r][c] = w[k];                // un-choose
    return found;
}
```

`k` is the number of letters already matched, so `k == w.Length` means the whole word is placed. That test comes first: after the last letter the next call may be off the grid, and it must still report success. A marked cell holds `'#'`, which equals no letter, so the mismatch test also turns away cells that are already on the path. The caller tries `Dfs(g, w, r, c, 0)` from every cell and stops at the first `true`.

```fig
grid   a a      word: aab
       b a

step              k   grid after
start at (0,0)
mark (0,0) a      0   #a / ba
mark (0,1) a      1   ## / ba
no b beside it        dead end
restore (0,1)         #a / ba
restore (0,0)         aa / ba
start at (0,1)
mark (0,1) a      0   a# / ba
mark (1,1) a      1   a# / b#
mark (1,0) b      2   a# / ##
k = 3                 found
```

Cells are written (row, column). Restoring the letter is the un-choose step, the same move as `path.RemoveAt`: the mark means "on the **current** path", so it has to go when the path backs out. Without the two restores in the trace, cell (0,1) would still hold `'#'` when the second start reaches it, and the answer would wrongly be `false`. The restore also runs after a success, so the caller gets its grid back unchanged.

This search returns only a `bool`, yet it is still backtracking and cannot be memoised (memoising means storing each call's answer for reuse, the subject of {{backtracking-aggregation}}): whether a cell may be used depends on which cells this path has already taken. Each of the R * C starts explores at most 4 * 3^(L-1) paths for a word of length L (4 first moves, then 3, because the cell just left is marked), so the time is O(R * C * 3^L).

## Cutting a string into pieces
Sometimes the choice is **where the next piece ends**. Palindrome Partitioning lists every way to cut a string so that each piece is a palindrome (it reads the same in both directions). `start` is the index where the next piece begins. The loop tries every `end` from `start` to the last character, and each piece `s[start..end]` that is a palindrome is one branch. The next level begins at `end + 1`.

```cs
void Dfs(string s, int start,
         List<string> path,
         List<IList<string>> res) {
    if (start == s.Length) {
        res.Add(new List<string>(path));
        return;
    }
    for (int end = start; end < s.Length; end++) {
        if (!IsPal(s, start, end)) continue;
        path.Add(s.Substring(start,
                             end - start + 1));
        Dfs(s, end + 1, path, res);
        path.RemoveAt(path.Count - 1);
    }
}
bool IsPal(string s, int i, int j) {
    while (i < j) {
        if (s[i] != s[j]) return false;
        i++;
        j--;
    }
    return true;
}
```

```fig
s = "aab"

start  piece  path after
0      a      [a]
1      a      [a, a]
2      b      [a, a, b]   save
1      ab     not a palindrome
0      aa     [aa]
2      b      [aa, b]     save
0      aab    not a palindrome

result: [a, a, b] and [aa, b]
```

Three details. The leaf test is `start == s.Length`: the pieces have used up the whole string. `Substring` takes a start and a **length**, and the inclusive range `start..end` has `end - start + 1` characters. And a failed piece is skipped with `continue`, not `break`: "ab" is not a palindrome, but the longer "aba" is.

The worst case is a string of n equal letters, where every piece is a palindrome. Each of the n - 1 gaps between letters is either cut or not, so there are 2^(n-1) partitions, and copying each one costs up to n: O(n * 2^n).

## Where the exponential cost comes from
Count the answers. Each element of a subset is either in or out: two options, n times over, so 2^n subsets. An ordering has n options for the first slot, n - 1 for the second, and so on down to 1: n! (n factorial) orderings.

```fig
 n   subsets 2^n   orderings n!
 3             8              6
 5            32            120
10         1,024      3,628,800
15        32,768    1.3 * 10^12
20     1,048,576    2.4 * 10^18
```

Every answer is copied, and a copy costs up to n, so listing all subsets is O(n * 2^n) and all orderings O(n * n!). No algorithm can be faster than the size of its own output. Memory is the opposite story: apart from the result, the search holds one path and one chain of calls, both only as deep as the tree, O(n).

## Recognising it, and what it is not
- The words "all", "every", "list each" or "generate": the output is the full set of solutions.
- An answer is built one choice at a time, and a half-built answer can be checked.
- Tiny limits, n up to about 10 or 20: the setter expects exponential time.

If only a count, a yes/no or a best value is wanted, do not list anything: let each call return a value and add a memo, a table of answers already computed ({{backtracking-aggregation}}). If the question is the fewest moves, breadth-first search ({{bfs-graph}}) finds the nearest answer first. If one choice is provably safe, a greedy rule ({{greedy-sort}}) needs no search at all.

## Costs to know by heart
```fig
all subsets of n        O(n * 2^n)
all orderings of n      O(n * n!)
palindrome partitions   O(n * 2^n)
grid word search        O(R * C * 3^L)
choose k of n           O(k * C(n, k))
memory besides output   O(depth)
Add, RemoveAt(last)     O(1)
copy the path           O(length)
```

C(n, k) is the number of ways to choose k items out of n: 6 for n = 4 and k = 2.
