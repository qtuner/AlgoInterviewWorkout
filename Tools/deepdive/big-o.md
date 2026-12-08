## What Big-O measures
Two solutions can both be correct and one of them still fails the interview, because on the large input it would run for an hour. **Big-O** is the vocabulary for that difference. It does not measure seconds. It describes how the amount of work **grows** as the input grows.

The input size is called **n**. You decide what n means and you say it out loud: the length of the array, the number of characters in the string, the number of nodes in the tree. Two inputs get two letters (n and m). A **step** is any small piece of work that takes the same time however big the input is: one comparison, one addition, one array read such as `a[i]`, one assignment.

```cs
int Sum(int[] a) {
    int sum = 0;              // 1 step
    for (int i = 0; i < a.Length; i++) {
        sum += a[i];          // runs n times
    }
    return sum;               // 1 step
}
```

Count it loosely. The loop body runs n times, and each pass is a handful of steps (compare `i`, read `a[i]`, add, increment). Outside the loop there are a couple more. Call it 3n + 2. Big-O keeps only the part that matters when n is large and writes **O(n)**, said "order n" or "linear". Double the array and the work doubles.

## Why constants and small terms drop
Compare three made-up step counts as n grows:

```fig
n          3n + 10    100n     n * n
10         40         1,000    100
100        310        10,000   10,000
1,000      3,010      10^5     10^6
1,000,000  3,000,010  10^8     10^12
```

Two things to see. First, the `+ 10` stops mattering almost at once. That is why **lower terms drop**: in n^2 + n, the n is noise next to n^2. Second, 100n is worse than n * n for small n, the two meet at n = 100, and from then on n * n loses by a wider margin every time n grows. A constant factor (3 or 100) changes the speed by a fixed ratio. A higher power changes the **shape** of the growth. That is why **constants drop**: 3n and 100n are both written O(n).

The rule: keep the fastest-growing term and delete its constant. 5n^2 + 3n + 8 is O(n^2). n + log n is O(n). n^2 / 2 is O(n^2). Terms in **different variables** both stay: n + m cannot be simplified unless you know how n and m relate.

What the label buys you is a prediction. Make the input 10 times bigger: O(n) does 10 times the work, O(n^2) does 100 times, O(log n) does three or four more steps. What it does not tell you is which of two O(n) solutions is faster. Interviewers care about the class first.

## Fast classes: 1, log n, n, n log n
Seven classes cover nearly every interview answer. Each has a shape you can spot in code. The first four are the ones you are usually aiming for.

```cs
// O(1): no loop over the input
int last = a[n - 1];

// O(log n): halve until nothing is left
for (int k = n; k > 1; k /= 2) steps++;

// O(n): visit each item once
for (int i = 0; i < n; i++) sum += a[i];

// O(n log n): sort first, then one pass
Array.Sort(a);
```

**O(1), constant.** The work does not depend on n: arithmetic, `a[i]`, `dict[key]`, `stack.Push(x)`. A fixed number of O(1) steps is still O(1).

**O(log n), logarithmic.** Every step throws away half of what is left. log2(n) is the number of times you can halve n before you reach 1: about 10 for a thousand, 20 for a million, 30 for a billion. Binary search (finding a value in a sorted array by halving the range left to search; see {{binary-search}}) is here, and so are adding to and removing from a heap (a structure that always hands back its smallest item; see {{heap}}). A loop whose variable doubles (`k *= 2`) counts the same way.

**O(n), linear.** Each item is touched a fixed number of times: one loop, or three loops one after another.

**O(n log n).** A log n job done n times, or a sort. `Array.Sort` and `List.Sort` are O(n log n), so any solution that sorts is at least this. In practice it is only a little slower than linear: a million items is about 20 million steps.

## Slow classes: n^2, 2^n, n!
```cs
// O(n^2): every pair
for (int i = 0; i < n; i++) {
    for (int j = i + 1; j < n; j++) {
        if (a[i] + a[j] == t) cnt++;
    }
}

// O(2^n): every subset (skip it or take it)
void Pick(int i) {
    if (i == n) { cnt++; return; }
    Pick(i + 1);
    Pick(i + 1);
}
```

**O(n^2), quadratic.** A full loop inside a full loop: every pair of items. Fine for a thousand items, hopeless for a hundred thousand.

**O(2^n), exponential.** Each item doubles the work, because the code tries both choices for it (in or out). Adding **one** item doubles the running time. Usable up to n of about 20 to 25.

**O(n!), factorial.** Trying every ordering: n choices for the first position, n - 1 for the second, and so on. 10! is 3.6 million, 13! is already 6 billion, 20! is about 2 * 10^18. Usable up to n of about 10.

```fig
n      log n  n log n  n^2    2^n
10     3      33       100    1,024
20     4      86       400    1,048,576
100    7      664      10^4   10^30
1,000  10     10^4     10^6   10^301
10^6   20     2*10^7   10^12  (never)
```

Read the table across the row for n = 100: the first four columns are nothing to a computer and the last one is more steps than there are atoms in your body. The jump from polynomial (n^2) to exponential (2^n) is the big cliff.

## Reading loops
- Loops one after another **add**. A loop over `a` and then a loop over `b` is O(n + m).
- A loop inside a loop **multiplies**. n outer passes times m inner passes is O(n * m).
- An inner loop that starts at `i + 1` runs (n - 1) + (n - 2) + ... + 1 = n(n - 1) / 2 times. Half of n^2 is still O(n^2).
- A loop variable that halves or doubles runs O(log n) times.
- A loop whose body calls a method costs passes times **the method's cost**, not passes times 1.

The rule people get wrong is "nested means multiply". It only holds when the inner loop starts over on every outer pass. Here it does not:

```cs
// longest stretch with sum <= k (a[i] >= 0)
int l = 0, sum = 0, best = 0;
for (int r = 0; r < a.Length; r++) {
    sum += a[r];
    while (sum > k) {
        sum -= a[l];
        l++;
    }
    best = Math.Max(best, r - l + 1);
}
```

Do not ask how often the `while` body can run per outer pass. Ask how often it can run **in total**. Each run moves `l` one place right, `l` never moves back, and it cannot pass the end of the array. So the body runs at most n times over the whole method: n outer passes plus at most n inner moves is O(n).

```fig
a = [3, 1, 4, 1, 2], k = 5

r  a[r]  sum after  l  inner moves
0  3     3          0  0
1  1     4          0  0
2  4     5          1  1
3  1     5          2  1
4  2     3          3  1

inner moves in total: 3 (never over n)
```

A loop of this shape is called a sliding window (see {{sliding-window-longest}}). The same argument covers two pointers walking toward each other from the two ends of an array ({{two-pointers-opposite}}), merging two sorted arrays, and a stack where every item is pushed once and popped at most once ({{mono-stack}}). And the opposite trap is a single loop that hides a second one:

```cs
foreach (int x in a) {              // n passes
    if (list.Contains(x)) cnt++;    // O(m) each
}
// O(n * m), although only one loop shows
```

## Recursion: calls times work per call
For a recursive method, total time = (number of calls) x (work inside one call, not counting the calls it makes). To count the calls, draw the **call tree**: one node per call, with the calls it makes as its children.

```cs
long Ways(int n) {     // ways to climb n stairs
    if (n <= 1) return 1;
    return Ways(n - 1) + Ways(n - 2);
}
```

```fig
               W(4)
             /      \
         W(3)        W(2)
        /    \      /    \
     W(2)   W(1)  W(1)  W(0)
    /    \
  W(1)  W(0)
```

Nine calls for n = 4, and the tree keeps nearly doubling with each extra level: `Ways(30)` makes 2.7 million calls. Each call does O(1) work of its own, so the time is O(2^n). (The exact growth is about 1.6^n. Saying O(2^n) is the accepted upper bound.)

**Depth** is a separate question, and it is what memory pays for. Every call that has not returned yet keeps a **stack frame**: a block holding its parameters and local variables. Only one root-to-leaf chain of the tree is alive at any moment, so the stack space is O(depth), not O(number of calls). `Ways(n)` is exponential in time but never more than n calls deep: O(n) space.

```fig
recursive calls made    calls   depth
f(n - 1)                n       n
f(n / 2)                log n   log n
f(n / 2) twice          2n      log n
f(n - 1) twice          2^n     n
n, then n - 1, ...      n!      n
```

If each call also loops, add that work up level by level. Merge sort (sort each half of the array, then merge the two sorted halves; see {{sorting-algorithms}}) makes two half-size calls and then does O(n) merging: every level of its tree handles n items in total and there are log n levels, so O(n log n).

Many of the calls above repeat: `W(2)` appears twice, and in a bigger tree thousands of times. **Memoisation** means storing each answer the first time it is computed and returning the stored value after that. The count then changes from "calls in the tree" to "distinct inputs times work for each": `Ways` has only n + 1 distinct inputs, so with a memo it is O(n) time.

## Space: what else you allocate
Space complexity counts the **extra** memory your code uses, as a function of n. The input itself is not counted. Three things are:

- Structures you create. A `HashSet` that may hold every item is O(n). A `bool[rows, cols]` is O(rows * cols). A few `int` variables are O(1).
- The recursion stack: O(deepest chain of calls), even though you never wrote `new`.
- The output, when you build one. Say it separately: "O(n) for the result, O(1) beyond that".

A recursive walk over a tree (nodes that each have child nodes below them; see {{dfs-tree}}) uses O(h) stack, where h is the height, the number of levels: about log n for a balanced tree, one whose branches are all about equally deep, and n for a tree that is one long chain. Returning all subsets of n items means 2^n lists of up to n items each: O(n * 2^n) just for the output.

Time and space trade against each other. Finding a duplicate with two loops is O(n^2) time and O(1) space. With a `HashSet` it is O(n) time and O(n) space. Say which one you chose and why.

## Amortised cost: how a List grows
A `List<T>` is an array with spare room at the end. `Add` writes into the next free slot: O(1). When the array is full, `Add` first allocates an array **twice as large** and copies every item across, which is O(n) for that one call. So is `Add` O(1) or O(n)?

In .NET the first `Add` allocates room for 4 items, and the capacity doubles each time it runs out:

```fig
Add number  capacity   items copied
1 to 4      4          0
5           4 -> 8     4
6 to 8      8          0
9           8 -> 16    8
10 to 16    16         0
17          16 -> 32   16

17 Adds = 17 writes + 28 copies
```

Because the capacity doubles, the copies are 4 + 8 + 16 + ... and that sum always stays below 2n. So n Adds cost fewer than 3n steps **in total**: O(n) for all of them, O(1) each when you spread the cost out. That spread-out cost over a whole sequence of operations is called the **amortised** cost. The sentence to say: "`Add` is amortised O(1); a single `Add` can be O(n) when it resizes."

Amortised is not the same as average case. Nothing here depends on luck or on the data: the total is guaranteed. The same argument covers `StringBuilder.Append`, `Stack.Push` and `Queue.Enqueue`, and it is the same reasoning as the forward-only pointer earlier: one pass may be expensive, but all the passes together are bounded.

## Best, average and worst case
The same code can cost different amounts on different inputs of the same size.

```cs
int IndexOf(int[] a, int t) {
    for (int i = 0; i < a.Length; i++) {
        if (a[i] == t) return i;
    }
    return -1;
}
```

- **Best case**: `t` is the first item. One step, O(1).
- **Worst case**: `t` is last or missing. n steps, O(n).
- **Average case** (`t` equally likely anywhere): about n / 2 steps, which is still O(n).

Unless you are told otherwise, a complexity quoted in an interview is the **worst case**.

Textbooks also write **big-Theta**, using the Greek capital letter theta, a circle with a bar across it. Strictly, O(n) is only a ceiling: the work grows no faster than n, so a single loop is also O(n^2), just not usefully. Theta of n is a **tight** bound: the work grows exactly this fast, in proportion to n, neither faster nor slower. Interviews almost always just say O and mean the tight bound, so quote the smallest class that is true.

Two average-case results are quoted so often that you should know them with their caveat. Operations on `Dictionary` and `HashSet`, which are hash tables (see {{hash-tables}}), are O(1) **on average** and O(n) in the worst case, when many keys collide, that is, land in the same slot (bucket) of the table.

Quicksort, a sorting method explained in the {{sorting-algorithms}} lesson, is O(n log n) on average and O(n^2) in the worst case. .NET's `Array.Sort` protects itself against that bad case, so quote O(n log n) for it.

## Hidden costs in C#
One line of C# can hide a loop. These are the calls that turn an O(n) solution into O(n^2) with no nested loop in sight:

```fig
call                       cost
s += x, s1 + s2            O(length)
s.Substring(i, len)        O(len)
s.Contains, s.IndexOf      O(n)
list.Contains, IndexOf     O(n)
list.Insert(0, x)          O(n)
list.RemoveAt(0), Remove   O(n)
list.Add, RemoveAt(last)   O(1) *
set.Contains, dict[key]    O(1) average
a.Max(), a.Min(), a.Sum()  O(n)
Array.Sort, list.Sort      O(n log n)
new List<int>(other)       O(n)

* amortised for Add
```

Strings are the worst offender. A `string` can never be changed after it is created, so `s += c` builds a whole new string and copies the old one into it. In a loop that is 1 + 2 + 3 + ... + n character copies: O(n^2).

```cs
// O(n^2): copies the result on every pass
string res = "";
foreach (char c in s) res += c;

// O(n): appends into a growing buffer
var sb = new StringBuilder();
foreach (char c in s) sb.Append(c);
string res2 = sb.ToString();
```

`List.Insert(0, x)` shifts every existing item one place to the right. `List.Contains` scans from the front. `Substring` copies the characters it returns. Sorting inside a loop multiplies n log n by the number of passes.

When a hidden O(n) call sits inside a loop, the fix is nearly always one of three: move the call out of the loop (sort once, before it), switch the structure (`HashSet` for membership, `StringBuilder` for building text, `Queue` for removing from the front), or do the work at the cheap end (`Add` at the back, then `Reverse` once).

## From input size to a target complexity
Problem statements give limits such as "n up to 10^5". Those limits are a hint about the intended solution. The rule of thumb is about 10^8 simple steps per second. Work out n, n^2 and so on for the largest input and see which class fits.

```fig
n up to          slowest that passes
10               O(n!)
20               O(2^n), even O(2^n * n)
300              O(n^3)
1,000 to 5,000   O(n^2)
100,000          O(n log n)
1,000,000        O(n), O(n log n)
1,000,000,000    O(log n) or O(1)
```

How to use it. n = 100,000 means a pair loop is about 10^10 steps, well over a minute: the interviewer wants a hash table, a sort, two pointers or a heap. n = 20 says the opposite: nobody expects better than exponential, so trying every subset is the intended answer. n = 1,000,000,000 means you cannot even loop from 1 to n in time: look for a formula or a binary search.

When the interviewer gives no limit, ask: "How large can the input get?" It is a normal question and the answer picks your algorithm.

## Saying it in the interview
A complete answer has four parts: name the variables, give the time, give the space, and give each a one-clause reason. For example: "Let n be the number of intervals. Sorting is O(n log n) and the merge pass is O(n), so time is O(n log n). Space is O(n) for the output list and O(1) beyond that."

- Name every variable: n items, m queries, k for a window or heap size, L for the length of a string, V and E for the nodes and edges of a graph (items joined by connections; see {{dfs-graph}}), rows and cols for a grid, h for the height of a tree.
- Different inputs get different letters. Two arrays are O(n + m) or O(n * m), never just O(n).
- Strings inside collections multiply. Comparing or hashing a string of length L costs O(L), so sorting n such strings is O(n * L * log n).
- Quote the worst case, and say "on average" or "amortised" when that is what you mean (hash lookups, `List.Add`).
- Give the brute force first, then the improvement: "all pairs is O(n^2); with a set it is O(n) time for O(n) space".

When the interviewer asks "can you do better?", they are asking for a lower class or less memory, not a smaller constant.
