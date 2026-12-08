## The problem: deleting in place
You are asked to remove every copy of a value from an array, keep the rest in their original order, and use no second array. The same shape covers removing duplicates, dropping zeroes and filtering by any test.

The obvious tool is `List<int>.RemoveAt(i)`. It works, but each call slides every later element one slot to the left, which is O(n). Removing many elements that way is O(n^2): emptying a list of 100,000 items from the front moves about 5 billion elements in total.

The other obvious approach copies the keepers into a new array. That is O(n) time but also O(n) extra memory, and the interviewer's next sentence is "now do it with O(1) extra space". Two pointers moving in the same direction give one pass and no extra memory.

## A reader and a writer
Use two indices that both start at 0 and only move right. `fast` is the **reader**: it visits every element exactly once. `slow` is the **writer**: it marks the slot where the next element you keep will be stored, and it moves only when something is kept.

At every moment the array is split into three zones. Here is the array `[4, 7, 4, 4, 9, 7]` part of the way through removing the 4s:

```fig
        kept | scrap     | unread
value:   7   |  7  4  4  |  9  7
index:   0   |  1  2  3  |  4  5
                slow        fast
```

**Kept** is everything before `slow`: the finished result so far. **Scrap** runs from `slow` up to `fast`: values already read, free to overwrite. **Unread** starts at `fast`. Say this out loud in the interview, because the whole method follows from it.

## The filter, step by step
```fig
remove every 4 from [4, 7, 4, 4, 9, 7]

fast reads action   array        slow
0    4     skip     4 7 4 4 9 7  0
1    7     to a[0]  7 7 4 4 9 7  1
2    4     skip     7 7 4 4 9 7  1
3    4     skip     7 7 4 4 9 7  1
4    9     to a[1]  7 9 4 4 9 7  2
5    7     to a[2]  7 9 7 4 9 7  3

returns 3: the answer is 7 9 7
```

`slow` ends at 3. It is both the next write slot and the **count** of elements kept, so it is the value to return. The last three slots still hold old values (`4 9 7`). Arrays cannot shrink in C#, so the caller is told the new length and must ignore the rest.

## Why nothing unread is overwritten
A write goes to `a[slow]`. That is only safe if slot `slow` holds nothing you still need.

`slow` moves at most one step each time `fast` moves one step, and both start at 0, so `slow <= fast` always holds. The write therefore lands either in the scrap zone, on a value that was already read, or on the very slot being read (when `slow == fast`), which copies an element onto itself and changes nothing.

The cost follows from the same picture. `fast` passes each element once, each pass does one test and at most one write, and nothing is ever shifted. That is O(n) time and two integers of memory.

## The loop in C#
```cs
int RemoveValue(int[] a, int val) {
    int slow = 0;
    for (int fast = 0; fast < a.Length; fast++) {
        bool keep = a[fast] != val;
        if (keep) {
            a[slow] = a[fast];
            slow++;
        }
    }
    return slow;
}
```

Only the `keep` line changes from problem to problem:

- Drop zeroes: `a[fast] != 0`.
- Remove duplicates from a **sorted** array: keep a value when it differs from the last one kept, `slow == 0 || a[fast] != a[slow - 1]`. Sorting puts equal values next to each other, so one comparison is enough. That is the lesson's template.

Write first, then advance: `a[slow] = a[fast]; slow++;`. You will often see the two lines merged as `a[slow++] = a[fast];`, which means the same thing.

## Pattern: one pointer per sequence
The pointers do not have to share an array. A string `t` is a **subsequence** of `s` if you can delete characters from `s`, without reordering, and be left with `t`. Give each string its own forward-only pointer.

```cs
bool IsSubsequence(string t, string s) {
    int i = 0;
    for (int j = 0; j < s.Length; j++) {
        if (i < t.Length && s[j] == t[i]) {
            i++;
        }
    }
    return i == t.Length;
}
```

```fig
t = "ace", s = "abcde"

j  s[j]  wants  result
0  a     a      match, i = 1
1  b     c      no
2  c     c      match, i = 2
3  d     e      no
4  e     e      match, i = 3

i == t.Length, so true
```

`j` reads every character of `s`. `i` is the slow pointer: it advances only on a match and always points at the next character of `t` still wanted. Taking the **first** match available is safe, because an earlier match leaves more of `s` for the characters that follow.

Merging two sorted arrays has the same shape: one read pointer per input, and each step takes the smaller of the two front values.

## Linked lists: speed, not position
A singly linked list (a chain of nodes, taught in {{linked-list}}) has no indices and no length. Each `ListNode` knows only its `next`. To find the middle you could walk once to count and again to stop halfway. Two pointers do it in one walk by moving at different **speeds**: `slow` one node per step, `fast` two.

```cs
ListNode Middle(ListNode head) {
    ListNode slow = head, fast = head;
    while (fast != null && fast.next != null) {
        slow = slow.next;
        fast = fast.next.next;
    }
    return slow;
}
```

```fig
list: 1 -> 2 -> 3 -> 4 -> 5

step   slow  fast
start  1     1
1      2     3
2      3     5    fast.next is null

middle = 3
```

`fast` covers twice the distance, so when it reaches the end `slow` is halfway. With six nodes `fast` steps off the end (becomes `null`) after three steps and `slow` is on node 4, the second of the two middle nodes.

Both halves of the loop condition matter. `fast.next.next` throws if `fast.next` is `null`, and `fast != null` covers the empty list and even lengths.

To stop on the **first** of two middle nodes instead (what you want when cutting a list in half), loop while `fast.next != null && fast.next.next != null` on a non-empty list. With six nodes `slow` then stops on node 3.

## Cycles and head starts
A broken list may loop back on itself, so a plain walk never ends. Run the same slow and fast pointers. With no cycle `fast` reaches `null`. With a cycle `fast` can never leave it, and each step it gains one node on `slow`, so the gap shrinks by one until they land on the **same node**.

```fig
1 -> 2 -> 3 -> 4 -> 5 -> 6
          ^______________|

step  slow  fast  fast is behind by
1     2     3
2     3     5     2
3     4     3     1
4     5     5     0, they meet
```

Node 6 points back to node 3. Inside a loop, ahead and behind are the same thing: at step 2 `fast` is on 5 and needs two more hops (6, then 3) to reach `slow` on 3. Step 1 has no gap because `slow` has not entered the loop yet. The gap closes by exactly one per step, so `fast` cannot jump over `slow`.

The other trick is a **head start**. To reach the n-th node from the end, move `fast` forward n nodes first, then move both one node at a time. The gap stays n, so when `fast` is on the last node `slow` is n nodes behind it: the node just **before** the n-th from the end, which is the one you need in order to unlink it. The lesson's problems use both tricks.

## Telling it apart from its siblings
The cue for this variant: "in place", "O(1) extra space", "return the new length", or a singly linked list question about the middle, the end or a cycle.

- **Opposite ends** starts the pointers at both ends and needs sorted or symmetric data. Here both start at the front. See {{two-pointers-opposite}}.
- **Sliding windows** also move two indices rightwards, but there the elements **between** the indices are the candidate answer and you keep a sum or count of them. See the three window lessons: {{sliding-window-fixed|fixed size}}, {{sliding-window-longest|longest}}, {{sliding-window-shortest|shortest}}.
- Here the elements between `slow` and `fast` are scrap. Nothing about them is tracked.

A concrete pair: "remove the duplicates from a sorted array in place" is this topic. "Find the longest run with no duplicates" is a sliding window, because the answer is a contiguous stretch and its contents matter.

## Costs to know by heart
```fig
filter or dedupe in place   O(n)
subsequence check           O(n)
merge two sorted inputs     O(m + n)
middle node, cycle check    O(n)
extra space                 O(1)
RemoveAt inside a loop      O(n^2)
```

Every line has the same reason: each pointer only moves forward, so each element is read once and written at most once. On a list with a cycle, `slow` is caught before it finishes one lap, so the walk is still O(n). The last row is the trap: every `RemoveAt` shifts the tail.
