## A grid is a graph you never build
A **graph** is a set of things (**nodes**) and the connections between them (**edges**). A grid is a graph in disguise: every cell is a node, and a cell is connected to the cells it touches. A maze, a map of land and water, a board with obstacles are all this graph.

```fig
       c=0 c=1 c=2 c=3
r=0     .   .   .   .
r=1     #   #   .   .
r=2     .   .   .   .
r=3     .   #   #   .

.  open (0)     #  wall (1)
```

A cell is named by its row and column, **row first**: `grid[r][c]`. Rows count downward from the top, so (0,0) is the top-left corner and (3,3) the bottom-right. In C#, `rows = grid.Length` and `cols = grid[0].Length`.

An ordinary graph problem (see {{bfs-graph}}) starts by building a list of neighbours for every node. A grid needs no such list, because the neighbours of (r, c) can be computed: (r+1, c), (r-1, c), (r, c+1), (r, c-1). You only have to throw away the ones that fall off the grid or hit a wall.

## Finding a cell's neighbours
Writing four nearly identical `if` blocks is how typos happen. The standard trick is two small arrays that hold the row change and the column change of each direction, and one loop over them:

```cs
int[] dr = { 1, -1, 0, 0 };
int[] dc = { 0, 0, 1, -1 };

for (int d = 0; d < 4; d++) {
    int nr = r + dr[d];
    int nc = c + dc[d];
    if (nr < 0 || nr >= rows ||
        nc < 0 || nc >= cols) {
        continue;
    }
    if (grid[nr][nc] == 1) continue;
    // (nr, nc) is a usable neighbour
}
```

Index `d` picks one direction: down, up, right, left. For the corner cell (0,0) of the grid above:

```fig
d   dr  dc   neighbour   verdict
0    1   0   (1, 0)      wall
1   -1   0   (-1, 0)     outside
2    0   1   (0, 1)      usable
3    0  -1   (0, -1)     outside
```

The bounds test must come **before** anything reads `grid[nr][nc]`. C# does not wrap negative indexes: `grid[-1]` throws `IndexOutOfRangeException`. Note `>=`, not `>`: the last valid row is `rows - 1`.

Other move sets only change the arrays. Eight directions (diagonals count) or the eight L-shaped moves of a chess knight need 8 entries in each array and `d < 8`.

## BFS spreads in rings
**Breadth-first search (BFS)** explores outward from a start cell: first the start, then every cell one move away, then every cell two moves away. Here is the number of moves BFS assigns to each cell of our grid, starting at (0,0):

```fig
 0  1  2  3
 #  #  3  4
 6  5  4  5
 7  #  #  6
```

The engine is a **queue**, a first in, first out line: `Enqueue` adds at the back, `Dequeue` removes from the front. Each cell taken from the front adds its new neighbours at the back. So all of ring 1 is in line before anything from ring 2, all of ring 2 before ring 3, and so on.

That ordering is why BFS gives **shortest** paths when every move costs the same. A cell at distance d has a neighbour at distance d - 1, and that neighbour is handled before any cell farther out, so the cell is first reached by a route of exactly d moves.

Look at (2,0). It is two rows below the start, yet its number is 6, because the wall forces the long way round. BFS found that with no special logic. A depth-first search (DFS, the walk of {{dfs-graph}}, which follows one route as far as it goes before trying another) would also reach it, but by whatever route it happened to try first.

## The queue, step by step
A queue entry is a cell, so the queue holds tuples. A second grid of flags, `seen`, records which cells have already been put in the queue.

```cs
var seen = new bool[rows, cols];
var q = new Queue<(int r, int c)>();
q.Enqueue((0, 0));
seen[0, 0] = true;
while (q.Count > 0) {
    var (r, c) = q.Dequeue();
    // for each usable neighbour (nr, nc):
    //     if (seen[nr, nc]) continue;
    //     seen[nr, nc] = true;
    //     q.Enqueue((nr, nc));
}
```

`Enqueue((0, 0))` has double parentheses: the inner pair builds the tuple. `var (r, c) = q.Dequeue()` unpacks it into two ints. `new bool[rows, cols]` is a rectangular array indexed with a comma, `seen[r, c]`, unlike the jagged `grid[r][c]`. The first steps on our grid:

```fig
take    adds           queue after
(0,0)   (0,1)          (0,1)
(0,1)   (0,2)          (0,2)
(0,2)   (1,2) (0,3)    (1,2) (0,3)
(1,2)   (2,2) (1,3)    (0,3) (2,2) (1,3)
(0,3)   nothing        (2,2) (1,3)
```

The last row is the important one. Cell (0,3) has an open neighbour (1,3), but (1,2) already put it in the queue and marked it, so it is not added again. That only works because a cell is marked **when it is enqueued**. If you mark at dequeue time, (1,3) is still unmarked while it waits and (0,3) adds a second copy.

Without the visited marks at all, the search never ends: (0,0) adds (0,1), which adds (0,0) again. A tree walk ({{bfs-tree}}) needs no marks because you only move from parent to child. On a grid every move can be undone by the opposite move.

## Pattern 1: fewest steps
To know how many moves have been made, process the queue one ring at a time (a ring is also called a **level**). At the top of the `while` loop the queue holds exactly one ring. Save `int size = q.Count`, dequeue exactly `size` cells, then add 1 to `steps`. Use the saved value: the queue grows while you work through the ring.

```fig
steps 0   ring (0,0)
steps 1   ring (0,1)
steps 2   ring (0,2)
steps 3   ring (1,2) (0,3)
steps 4   ring (2,2) (1,3)
steps 5   ring (2,3) (2,1)
steps 6   ring (3,3) (2,0)   target
```

The target (3,3) comes out of the queue while `steps` is 6, so the answer is 6. If the queue empties first, the target is walled off: return -1. The lesson's template is this loop.

Read the question carefully: 6 is the number of **moves**. If it asks for the number of cells on the path, that is 7, and the counter starts at 1.

## Pattern 2: counting regions (flood fill)
"How many islands" asks for the number of groups of connected land cells. Scan the grid row by row. Each time the scan meets a land cell that has not been handled, that is a new island: count it, then run a BFS from it that **sinks** the whole island, overwriting each land cell with water as it is enqueued. Sinking is the visited mark, so no `seen` grid is needed.

```fig
1 1 0 0 1
1 0 0 1 1       1 land, 0 water
0 0 1 0 0
1 0 0 0 0

scan hits (0,0)  count 1  sinks 3
scan hits (0,4)  count 2  sinks 3
scan hits (2,2)  count 3  sinks 1
scan hits (3,0)  count 4  sinks 1
```

When the scan reaches (0,1) it is already water, so it cannot start a second count for the first island. Cell (2,2) is its own island: it touches (1,3) only at a corner, and with four directions a diagonal is not a connection.

The floods do not multiply the cost. Over the whole run each land cell is enqueued once, so scan plus floods is still one pass over the grid.

## Pattern 3: many starting cells at once
"Fire spreads from every burning cell each minute", "how far is each cell from the nearest exit", "how long until all the fruit has rotted": these have several starting cells. Running one BFS per start costs (number of starts) times (grid size).

Instead put **every** start in the queue before the loop and mark them all. Then run the same loop. Ring 1 is every cell one move from **any** start, ring 2 is two moves from the nearest one, and so on. With starts at (0,0) and (2,4) on an open grid:

```fig
 0  1  2  3  2
 1  2  3  2  1
 2  3  2  1  0

ring sizes: 2, 4, 6, 3
```

Each cell is claimed by whichever wave reaches it first, and that wave came from its nearest start. One way to see why this is legal: imagine one extra hidden cell connected to all the starts. An ordinary BFS from that cell has exactly the starts as its first ring.

Nothing else changes, and the cost is one pass over the grid no matter how many starts there are. When time matters ("how many minutes"), the ring counter is the clock.

## BFS, DFS or something else?
- Fewest moves on a grid, every move costing the same: BFS with a ring counter.
- Count, measure or recolour regions: flood fill. BFS and DFS both work here.
- Spreading from several cells, or distance to the nearest of many: multi-source BFS, the loop of Pattern 3 with every start queued first.
- Regions that touch the border are special: start the flood from the border cells.
- Moves only go right and down: dynamic programming, taught in {{dp-grid-sequences}}, which fills a table cell by cell from the cells above and to the left. Nothing can loop back and every path has the same length.
- Cells have different entry costs: {{bfs-graph|Dijkstra's algorithm}}, a shortest-path search in which the cell with the smallest total cost so far is always taken next. BFS counts moves, not cost.
- Land is added over time and you report the count after each change: {{union-find|union find}}, a structure that merges groups as cells are joined.

## Costs
```fig
BFS from one start        O(rows * cols)
flood fill, all regions   O(rows * cols)
BFS from many starts      O(rows * cols)
seen grid                 O(rows * cols)
queue, worst case         O(rows * cols)
```

The reason is the same every time: marking at enqueue means each cell enters the queue at most once, and each cell taken out checks a fixed number of neighbours (4 or 8). In graph terms there are rows * cols nodes and at most four edges per node.

Marking at dequeue breaks the bound badly. A cell waiting unmarked is added again by every neighbour handled meanwhile, and each copy adds its own unmarked neighbours again when its turn comes, so the copies multiply from ring to ring. On an open 10 by 10 grid that loop makes 184,755 enqueues for 100 cells: a cell goes in once for every shortest path that leads to it.

If you are allowed to modify the input, overwrite a visited cell (turn it into a wall, or into water) and drop `seen`. The queue is still needed: with many starts it can hold every cell.
