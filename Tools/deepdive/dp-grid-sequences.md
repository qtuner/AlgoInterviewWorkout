## When one index is not enough
In 1D dynamic programming one number described a subproblem: "the first i houses". Some problems need two numbers: your row and column in a grid, or how far you have read into each of two strings. Then the table has two dimensions, and a cell is `dp[i, j]`.

Nothing else changes. You still say what a cell means (the **state**), how it is built from smaller cells (the **recurrence**), which cells are known from the start (the **base cases**), the fill order, and where the answer sits. If those words are new, read the step-by-step part of the {{dp-1d}} lesson first; this one builds on it.

The cost formula is also the same: number of states times work per state. A table of m rows and n columns filled with O(1) work per cell costs O(m * n).

## Grid paths: the easiest 2D table
A robot starts in the top-left cell of a grid and may only move **right** or **down**. How many different routes reach the bottom-right cell?

Ask about the **last move**. The robot enters a cell either from the cell above or from the cell to its left. Every route into the cell ends one of those two ways, so the count is the sum of the two.

**State**: `dp[r, c]` is the number of routes from the start to cell (r, c). **Recurrence**: up plus left. **Base cases**: every cell in the top row and the left column is 1, because there is only one way to get there, a straight line. **Order**: row by row, left to right, so up and left are always filled. **Answer**: the bottom-right cell.

```fig
       c0  c1  c2  c3
  r0    1   1   1   1
  r1    1   2   3   4
  r2    1   3   6  10

dp[2, 2] = up 3 + left 3 = 6
answer   = dp[2, 3] = 10
```

```cs
int Paths(int rows, int cols) {
    var dp = new int[rows, cols];
    for (int r = 0; r < rows; r++) {
        for (int c = 0; c < cols; c++) {
            if (r == 0 || c == 0) {
                dp[r, c] = 1;
            } else {
                dp[r, c] = dp[r - 1, c]
                         + dp[r, c - 1];
            }
        }
    }
    return dp[rows - 1, cols - 1];
}
```

Other grid problems keep this exact fill pattern and change only the recurrence. Cheapest path: the cell's own cost plus the **smaller** of up and left. Blocked cells: a blocked cell is 0 routes, and the top row and left column are no longer all 1, because nothing beyond a block on that edge can be reached. Set only the start cell to 1 and let every other open cell add up and left, counting a neighbour outside the grid as 0.

This works because moves only go right and down, so a cell never depends on something filled later. If the robot could move in all four directions there is no valid fill order, and the problem is a graph search (breadth-first search, BFS, which the {{bfs-matrix}} lesson teaches), not a DP.

## Two strings: what the table means
The second family compares two strings. The standard example is the **longest common subsequence** (LCS). A subsequence is what remains after deleting any characters without reordering the rest: `cat` is a subsequence of `chart`. The LCS of two strings is the longest string that is a subsequence of both. For `cart` and `chat` it is `cat`, length 3.

**State**: `dp[i, j]` is the LCS length of the **first i characters** of `s` and the **first j characters** of `t`. Read that twice: i and j are lengths of prefixes, not positions.

That choice has two consequences you will see in every two-string solution. The table is (m + 1) by (n + 1), because a prefix can have length 0 up to the whole string. And row 0 and column 0 mean "an empty prefix", which makes the base cases trivial: the LCS of anything with an empty string is 0.

The price is an offset. The last character of the first i characters of `s` is `s[i - 1]`, not `s[i]`. Loops run from 1, and the code compares `s[i - 1]` with `t[j - 1]`.

## The recurrence: compare the last characters
To fill `dp[i, j]`, look at the last character of each prefix: `s[i - 1]` and `t[j - 1]`.

**They are equal.** Then that character can be the last character of the common subsequence. Use it, and what remains is the same problem on both prefixes with that character removed: `dp[i - 1, j - 1] + 1`. That is the cell on the **diagonal**. Pairing two equal characters is never worse than skipping one of them, so up and left need no check here.

**They differ.** Then they cannot both be the last character of the common subsequence, so at least one of them is not needed. Either drop the last character of `s`, which is `dp[i - 1, j]`, the cell **above**. Or drop the last character of `t`, which is `dp[i, j - 1]`, the cell to the **left**. Keep the larger.

```fig
          ""   c   h   a   t
   ""      0   0   0   0   0
   c       0   1   1   1   1
   a       0   1   1   2   2
   r       0   1   1   2   2
   t       0   1   1   2   3

row a, col a: match
   diagonal 1 + 1 = 2
row a, col t: differ
   max(up 1, left 2) = 2
answer: bottom right = 3  (cat)
```

Every cell is filled from cells above it or to its left, so row by row, left to right is a valid order. The answer is the bottom-right cell: all of `s` against all of `t`. The lesson's template is exactly these two branches.

## Edit distance: same table, three moves
**Edit distance** is the smallest number of single-character edits (insert, delete or replace) that turn `s` into `t`. Turning `sea` into `eat` takes 2: delete the `s`, add a `t`.

**State**: `dp[i, j]` is the fewest edits that turn the first i characters of `s` into the first j characters of `t`. **Base cases** are no longer zero: `dp[i, 0] = i`, because turning i characters into nothing takes i deletes, and `dp[0, j] = j`, because building j characters from nothing takes j inserts.

Look at the last characters again. If they are **equal**, nothing needs paying for them: `dp[i - 1, j - 1]`. If they **differ**, pay 1 for one of three edits and take the cheapest:

- **Replace** the last character of `s` with the last of `t`. Both are now settled: `dp[i - 1, j - 1]`, the diagonal.
- **Delete** the last character of `s`. The first i - 1 characters must still become all j: `dp[i - 1, j]`, up.
- **Insert** the last character of `t` at the end. All i characters must still become the first j - 1: `dp[i, j - 1]`, left.

```fig
          ""   e   a   t
   ""      0   1   2   3
   s       1   1   2   3
   e       2   1   2   3
   a       3   2   1   2

row e, col e: match, diagonal = 1
row a, col t: differ
   1 + min(diag 2, up 3, left 1) = 2
answer: bottom right = 2
```

```cs
int EditDistance(string s, string t) {
    int m = s.Length, n = t.Length;
    var dp = new int[m + 1, n + 1];
    for (int i = 0; i <= m; i++) dp[i, 0] = i;
    for (int j = 0; j <= n; j++) dp[0, j] = j;
    for (int i = 1; i <= m; i++) {
        for (int j = 1; j <= n; j++) {
            if (s[i - 1] == t[j - 1]) {
                dp[i, j] = dp[i - 1, j - 1];
            } else {
                int best = Math.Min(
                    dp[i - 1, j - 1],
                    Math.Min(dp[i - 1, j],
                             dp[i, j - 1]));
                dp[i, j] = 1 + best;
            }
        }
    }
    return dp[m, n];
}
```

## The three neighbours, in words
Two-string problems are all built from the same three neighbours. Knowing what each one **means** lets you write a recurrence you have never seen before.

```fig
 diagonal          up
 dp[i-1, j-1]      dp[i-1, j]

 left              this cell
 dp[i, j-1]        dp[i, j]
```

- **Diagonal**: the last character of both strings is handled together (a match, or a replace).
- **Up**: the last character of `s` is handled alone (skipped or deleted).
- **Left**: the last character of `t` is handled alone (skipped or inserted).

So the method for a new problem is: decide what happens when the last characters match, decide what happens when they differ, and set row 0 and column 0 to the answer for an empty string.

One variation changes where the answer is. If the state means "ending exactly here" instead of "best so far", a mismatch resets the cell to 0 and the answer is the **largest cell in the table**. Longest common **substring** (the characters must be adjacent) works this way: match is diagonal + 1, mismatch is 0.

Another variation changes the fill order. With **one** string, i and j can mark the ends of a piece `s[i..j]`. Longest palindromic subsequence: if `s[i] == s[j]` the ends wrap a shorter piece, `dp[i + 1, j - 1] + 2`; otherwise drop one end: the larger of `dp[i + 1, j]` and `dp[i, j - 1]`. A single character is 1. These cells read row i + 1, the row **below**, so i must count down from the last index to 0 while j counts up from i. The answer is `dp[0, m - 1]`, the whole string.

## Follow-up: print the subsequence itself
The table stores lengths, but a common follow-up asks for the string. Walk backwards from the bottom-right cell and redo each decision. If the two last characters match, that character is part of the answer: keep it and step to the diagonal. If they differ, step to whichever of up and left is larger (either one on a tie). Stop at row 0 or column 0.

```fig
cart and chat, using the LCS table

(4, 4) t = t   keep t, go diagonal
(3, 3) r, a    up 2 >= left 1, go up
(2, 3) a = a   keep a, go diagonal
(1, 2) c, h    up 0 < left 1, go left
(1, 1) c = c   keep c, go diagonal

kept t, a, c   reversed: cat
```

```cs
var chars = new List<char>();
int i = m, j = n;
while (i > 0 && j > 0) {
    if (s[i - 1] == t[j - 1]) {
        chars.Add(s[i - 1]);
        i--;
        j--;
    } else if (dp[i - 1, j] >= dp[i, j - 1]) {
        i--;
    } else {
        j--;
    }
}
chars.Reverse();
return new string(chars.ToArray());
```

The characters are found last to first, hence the reverse. The walk takes at most m + n steps. The same idea recovers the route in a grid or the list of edits: start at the answer cell and follow the neighbour that produced each value.

## C# for 2D tables
C# has two kinds of 2D array and interview code uses both.

```cs
// Rectangular: one block, [row, col]
var dp = new int[3, 4];      // all zeros
dp[2, 3] = 7;
int rows = dp.GetLength(0);  // 3
int cols = dp.GetLength(1);  // 4

// Jagged: an array of row arrays
var grid = new int[3][];
for (int r = 0; r < 3; r++) {
    grid[r] = new int[4];
}
grid[2][3] = 7;
int rows2 = grid.Length;     // 3
int cols2 = grid[0].Length;  // 4
```

Problem inputs usually arrive jagged (`int[][] grid`, indexed `grid[r][c]`). For your own table the rectangular form is less typing: one `new`, already zero-filled, indexed `dp[r, c]`. Mixing the two index styles is a compile error, so decide which one each variable is.

A new `int[,]` is all zeros and a new `bool[,]` is all `false`. When the table needs another starting value, such as a large number for a minimum, fill it in a loop; `Array.Fill` works only on one-dimensional arrays.

## Saving space with one row
Each row reads only the row directly above it. So the whole table is not needed for the final number: one row, updated in place, is enough. Here is the path count again with a single array.

```cs
int Paths(int rows, int cols) {
    var dp = new int[cols];
    Array.Fill(dp, 1);
    for (int r = 1; r < rows; r++) {
        for (int c = 1; c < cols; c++) {
            dp[c] += dp[c - 1];
        }
    }
    return dp[cols - 1];
}
```

Just before `dp[c]` is updated it still holds the value from the row above (that is **up**), and `dp[c - 1]` was already updated in this row (that is **left**). Adding them is the same recurrence in O(cols) space.

Two-string problems also need the diagonal, which is the old value of `dp[j - 1]` and has just been overwritten. Carry it in a variable `prev`: before overwriting `dp[j]`, save its old value, and pass that on as the diagonal for the next column. Longest common subsequence with one row:

```cs
var dp = new int[n + 1];
for (int i = 1; i <= m; i++) {
    int prev = 0;          // dp[i - 1, 0]
    for (int j = 1; j <= n; j++) {
        int old = dp[j];   // dp[i - 1, j]
        if (s[i - 1] == t[j - 1]) {
            dp[j] = prev + 1;
        } else {
            dp[j] = Math.Max(dp[j],
                             dp[j - 1]);
        }
        prev = old;
    }
}
return dp[n];
```

Write the full table first. Shrink it only if asked or if you have time, and mention the cost: with one row you can no longer walk back through the table to recover the actual path or subsequence, as the follow-up above does.

## Recognising it, and the cost
- A grid where moves only go right and down (or otherwise only "forward"), asking for a count, a minimum or a maximum.
- Two strings or arrays that are compared, aligned or transformed: common subsequence, edit distance, whether one interleaves or matches the other.
- Your brute-force recursion has two changing arguments, such as (i, j). Two changing arguments means a 2D table.

Time is (m + 1) * (n + 1) cells times O(1) each: O(m * n). Two strings of 1,000 characters make a million cells, which is fine. Space is O(m * n) for the full table and O(min(m, n)) with one row laid along the shorter string.

Do not confuse subsequence with substring. **Subsequence** may skip characters and usually needs this 2D table. **Substring** means adjacent characters, and many substring problems are a sliding window instead (see {{sliding-window-longest}}).
