## The problem: the nearest bigger value
For every element of an array, find the first element to its **right** that is larger. This is the **next greater element**. If nothing to the right is larger, the answer is -1.

```fig
index:  0  1  2  3   4   5
a:      5  3  1  4   6   2
next:   6  4  4  6  -1  -1
```

The 3 at index 1 looks right, skips the 1 and stops at the 4. The 6 and the last 2 find nothing bigger.

The obvious code scans to the right from every index until it meets a larger value. On a falling array such as 9, 8, 7, 6 and so on, every scan runs to the end, so the cost is O(n^2). The scans also repeat each other: above, 3 and 1 both walk forward to discover the same 4.

## Turn it around: who is still waiting?
Walk the array once, left to right, and keep the elements that have **not found their answer yet**. Call them waiting. When a new value `x` arrives, ask the question from the other side: for which waiting elements is `x` the answer? Every waiting element smaller than `x` has just met its first bigger value, so record `x` for it and remove it. Then `x` starts waiting too.

Two facts make this cheap. First, **the waiting values never increase from oldest to newest**. If a waiting value were smaller than one that arrived after it, that later arrival would already have answered and removed it.

Second, because of that order, the newest waiting value is the smallest one. So compare `x` with the **newest only**. If `x` does not beat it, `x` beats nothing older either, and you stop. If `x` does beat it, remove it and look at the next newest.

Adding and removing only at the newest end is exactly a **stack** (last in, first out; the newest item is the **top**). **Monotonic** means the values run in one direction only, here downwards from the bottom to the top. That is the whole technique: a stack whose contents you keep sorted by popping before you push.

## Trace: the stack after every element
```fig
a = [5, 3, 1, 4, 6, 2]
stack: bottom on left, top on right

x=5  stack empty, no pop   [5]
x=3  5 > 3, no pop         [5, 3]
x=1  3 > 1, no pop         [5, 3, 1]
x=4  pop 1, pop 3          [5, 4]
     answer for both is 4
x=6  pop 4, pop 5          [6]
     answer for both is 6
x=2  6 > 2, no pop         [6, 2]

end: 6 and 2 were never popped: -1
```

Look at `x=4`. It pops 1, then 3, then meets 5 and stops. Stopping there is safe because everything under the 5 is at least 5. After the pops the 4 is pushed, and the stack is in decreasing order again.

Whatever is still on the stack when the array ends never met a bigger value. Those elements keep the default answer.

## The C# code, with indices on the stack
The type is `Stack<int>`. Four members are all you need:

```cs
var st = new Stack<int>();
st.Push(7);
st.Push(9);
int top = st.Peek();   // 9, still on the stack
int x = st.Pop();      // 9, now removed
int left = st.Count;   // 1
```

`Peek` and `Pop` throw `InvalidOperationException` on an empty stack, so test `st.Count > 0` first.

Real solutions push **indices**, not values. An index gives you the value through `a[idx]` and also the position, which you need to write the answer into the right slot or to measure a distance. Here is the distance version: for each day, how many days until a warmer one (0 if never).

```cs
int[] DaysUntilWarmer(int[] t) {
    int n = t.Length;
    int[] res = new int[n];
    var st = new Stack<int>();
    for (int i = 0; i < n; i++) {
        while (st.Count > 0
               && t[st.Peek()] < t[i]) {
            int j = st.Pop();
            res[j] = i - j;
        }
        st.Push(i);
    }
    return res;
}
```

For `t = [5, 3, 1, 4, 6, 2]` it returns `[4, 2, 1, 1, 0, 0]`. The loop is a `while`, not an `if`, because one arrival can answer several waiting days. The `Count` test comes first so that `&&` skips the `Peek` on an empty stack. The `Push` is unconditional: every index goes on exactly once.

## Why a loop inside a loop is still O(n)
A `while` inside a `for` looks like O(n^2). Count stack operations instead of loop iterations. Every index is **pushed exactly once**, by the single `Push` at the bottom of the `for` body. Every index is **popped at most once**, because nothing that was popped is ever pushed again.

So the whole run does at most n pushes and n pops. Each pass through the `while` body is one pop, so the body runs at most n times in total, however those pops are spread over the `for` iterations. In the trace above: 6 pushes and 4 pops for 6 elements.

One arrival can be expensive, like the 6 that popped twice, but it pays by removing elements that can never cost anything again. This kind of bound, the total over the whole run rather than per step, is called **amortised**. Memory is O(n): a falling input never pops, so every index ends up on the stack.

## The four variants
There are two choices: greater or smaller, and next (to the right) or previous (to the left).

The comparison in the `while` decides what gets popped: pop smaller tops for a "greater" question, pop larger tops for a "smaller" question. Where you read the answer decides the side. For **next**, the answer belongs to the index being popped, and it is the arriving element. For **previous**, the answer belongs to the arriving element, and it is the top that remains **after the pops, before the push**.

```fig
question      pop while  answer
next greater  top <  x   popped gets x
next smaller  top >  x   popped gets x
prev greater  top <= x   x gets new top
prev smaller  top >= x   x gets new top
```

The previous rows pop on equality too. What remains after the pops is exactly what was not popped, so popping `<=` leaves only strictly greater values. Popping with `<` would leave equal values and give the previous greater-or-equal element. With duplicates in the input, this one character decides the result.

```cs
while (st.Count > 0
       && a[st.Peek()] <= a[i]) {
    st.Pop();
}
res[i] = st.Count > 0 ? a[st.Peek()] : -1;
st.Push(i);
```

```fig
previous greater, a = [5, 3, 1, 4, 6, 2]

x=5  no pop      top: none   -1
x=3  no pop      top: 5       5
x=1  no pop      top: 3       3
x=4  pop 1, 3    top: 5       5
x=6  pop 4, 5    top: none   -1
x=2  no pop      top: 6       6
```

Record a distance instead of a value and the same loop answers the stock **span** question ("for how many days in a row, ending today, was the price no higher?"): the span is `i - st.Peek()`, or `i + 1` when the stack is empty.

## Next greater, scanned from the right
You will also meet next greater written as a loop from the **last** index down to 0. It is the previous-greater code mirrored: when you walk right to left, what you have already passed is what lies to the **right** in the array, so "previous" in the walk means "next" in the array.

```cs
for (int i = n - 1; i >= 0; i--) {
    while (st.Count > 0
           && a[st.Peek()] <= a[i]) {
        st.Pop();
    }
    res[i] = st.Count > 0 ? a[st.Peek()] : -1;
    st.Push(i);
}
```

```fig
a = [5, 3, 1, 4, 6, 2], right to left

i=5 x=2  no pop     top: none  -1
i=4 x=6  pop 2      top: none  -1
i=3 x=4  no pop     top: 6      6
i=2 x=1  no pop     top: 4      4
i=1 x=3  pop 1      top: 4      4
i=0 x=5  pop 3, 4   top: 6      6
```

In this style the stack does not hold elements waiting for an answer. It holds **candidates**: values to the right that could still be somebody's answer. A candidate no bigger than `a[i]` is popped because `a[i]` now stands in front of it and hides it from everything further left.

The answers are the same as the left-to-right version (6, 4, 4, 6, -1, -1) and so is the O(n) cost. Use whichever you can derive more easily; the lesson's template is the left-to-right one.

## Both sides at once: the histogram
Bars of width 1 stand side by side with heights `h`. Find the largest rectangle that fits inside them. The widest rectangle that uses a bar's full height stretches left and right until it hits a **shorter** bar, so every bar needs its previous smaller and its next smaller bar.

One stack of rising heights gives both at the moment of a pop. The arriving shorter bar `i` is the right wall. The index left on top of the stack, directly under the popped bar, is the left wall. The width between the walls is `i - left - 1`. An empty stack means nothing shorter exists on the left: use -1.

```fig
h = [3, 5, 4, 2], then a final 0

i=0 h=3  push            [0]
i=1 h=5  push            [0, 1]
i=2 h=4  pop 1 (h=5)
         walls 0 and 2   5 x 1 = 5
         push            [0, 2]
i=3 h=2  pop 2 (h=4)
         walls 0 and 3   4 x 2 = 8
         pop 0 (h=3)
         walls -1 and 3  3 x 3 = 9
         push            [3]
i=4 h=0  pop 3 (h=2)
         walls -1 and 4  2 x 4 = 8

best = 9
```

The extra height 0 after the last bar is a **sentinel**: an artificial bar of height 0, so the normal loop pops every bar still waiting. Without it you need a second loop to empty the stack.

With equal heights the bar under the popped one can be just as tall, which makes that width too small. It does no harm: the equal bar is popped later with the full width, and only the maximum counts.

The same two walls answer counting questions. A bar at index `j` is the minimum of every subarray that starts after its left wall and ends before its right wall `i`: that is `(j - left) * (i - j)` subarrays. In `[3, 1, 2]` the 1 has walls -1 and 3, so it is the minimum of 2 * 2 = 4 subarrays. Ties are not counted twice, because the loop pops on `>`: the right wall is strictly smaller while the left wall may be equal.

## Window maximum: the same idea on a deque
"The largest value in every window of `k` neighbours" needs one more move: an index must also leave when the window slides past it, and that happens at the **oldest** end. A stack cannot remove there, so use a **deque** (double-ended queue), which adds and removes at both ends. In C# that is a `LinkedList<int>`.

Keep the values decreasing as before, but pop on `<=`: a waiting value that is older and no bigger can never be a maximum again. The oldest survivor, at the front, is the maximum of the current window.

```cs
var dq = new LinkedList<int>();
for (int i = 0; i < a.Length; i++) {
    while (dq.Count > 0
           && a[dq.Last.Value] <= a[i]) {
        dq.RemoveLast();
    }
    dq.AddLast(i);
    if (dq.First.Value <= i - k) {
        dq.RemoveFirst();
    }
    if (i >= k - 1) {
        res[i - k + 1] = a[dq.First.Value];
    }
}
```

```fig
a = [5, 3, 4, 1, 2], k = 3
deque shown as values, front on left

i=0 x=5             [5]
i=1 x=3             [5, 3]
i=2 x=4  pop 3      [5, 4]   max 5
i=3 x=1  5 leaves   [4, 1]   max 4
i=4 x=2  pop 1      [4, 2]   max 4
```

`res` has `a.Length - k + 1` slots, one per window. Each index enters once and leaves once, so this is O(n) too. For the window **minimum**, flip the test to `>=`.

## How to recognise it
- The words "next", "previous" or "nearest" next to "greater", "smaller", "warmer", "taller".
- "How many days until", "how long has it been the highest", "how far can this bar extend".
- Your brute force scans outwards from each index and stops at the first bigger or smaller value.
- Building the smallest or largest result by deleting items in order: pop while the top is worse than the arrival.
- The maximum or minimum of every window of `k` neighbours: the deque version.

What it gets confused with. Matching brackets uses a **plain stack**: you pop when a closer matches, not by comparing sizes. The k largest values overall is a job for a **heap**, a structure that always hands back its smallest or largest item (see {{heap}}): position does not matter there, and a monotonic stack throws away values a heap must keep.

For a circular array, run the loop over `2 * n` positions, read `a[i % n]`, and push only while `i < n`. The second lap exists only to pop.

## Costs to know by heart
```fig
one pass over n elements  O(n) time
one element, amortised    O(1)
one element, worst case   O(n) pops
stack size, worst case    O(n)
circular, two laps        O(n) time
window maximum, deque     O(n) time
```

The O(n) rests on each index being pushed once and popped at most once, and on `Push`, `Pop` and `Peek` being O(1). Faking the stack with string concatenation, or with a `List` whose top is kept at the front (`Insert(0, x)` and `RemoveAt(0)` shift every item), makes each operation O(n) and brings the O(n^2) back.
