## What a linked list is
An array keeps its items side by side in one block of memory, which is why `a[5]` is instant: the machine computes where item 5 sits. A **linked list** keeps each item in its own small object, called a **node**, and every node holds a reference to the node after it. The nodes can be anywhere in memory. The references are what put them in order.

```cs
class ListNode {
    public int val;        // the item
    public ListNode next;  // the node after
}
```

```fig
head
 |
 v
[3] -> [7] -> [5] -> null
```

Each box is one `ListNode` and each arrow is a `next` field. The first node is the **head**. The last node is the **tail**, and its `next` is `null`. The whole list is known through one variable that refers to the head, and an empty list is `head == null`. In an interview you are handed `head` and nothing else: no length, no index, no way to step backwards.

The words **pointer** and **reference** mean the same thing here: a variable that holds where a node is, not a copy of it. `ListNode b = a;` does not copy a node. Both names now refer to one node, so `b.val = 9` changes what `a.val` reads.

A **singly linked** list has only `next`. A **doubly linked** list also stores `prev`, a reference to the node before, so you can walk both ways and a node can be removed knowing only the node itself. The price is one more reference per node and twice the assignments on every change. Interview problems use singly linked lists unless they say otherwise.

```fig
singly:  [3] -> [7] -> [5]

doubly:  [3] <-> [7] <-> [5]
```

## List versus array: what each costs
`List<T>` is an array underneath, so it stands for the array column here.

```fig
                   List<T>  linked
read item i        O(1)     O(i)
add at the front   O(n)     O(1)
add at the end     O(1)     O(n)
insert or delete
at a known spot    O(n)     O(1)
search by value    O(n)     O(n)
```

An array pays for inserting and deleting: everything after the spot has to shift one slot. A linked list never shifts anything, it changes one or two references. But "a known spot" means you already hold a reference to the node **before** the spot, and getting there is a walk from the head. There is no way to jump to node i, so there is no {{binary-search|binary search}} either (that technique halves a sorted range by jumping to its middle).

Adding at the end of a singly linked list is O(n) because you must walk to the last node first. Keep a second variable that refers to the tail and it becomes O(1).

Memory: an `int` in an array takes 4 bytes. A node holding one `int` is a separate object with its own header plus the `next` reference, about 32 bytes on 64-bit .NET. The nodes are also scattered, and the processor is much faster at reading memory in a straight run than at hopping around, so walking a list is slower in practice than scanning an array of the same length.

So in everyday code `List<T>` usually wins. Linked lists earn their place when you hold references to nodes and need to unlink or splice in O(1) (an LRU cache, a store that throws out the entry used least recently when it is full, works this way; the {{caches|Caches}} lesson builds one), and in interviews, because rewiring references by hand shows whether you are careful.

## Walking a list
```cs
int Count(ListNode head) {
    int n = 0;
    ListNode cur = head;
    while (cur != null) {
        n++;
        cur = cur.next;
    }
    return n;
}
```

`cur` is a second reference that starts on the head and hops along. Hold on to this distinction, because every list bug comes back to it: `cur = cur.next` **moves you** and leaves the list untouched. `cur.next = something` **rewires the list** and leaves you where you are. Assigning to a local variable never changes the list. Only assigning to a node's field does.

The loop condition decides where you stop:

```fig
while (cur != null)
  visits every node, ends with
  cur == null (off the end)

while (cur.next != null)
  stops ON the last node, but
  throws if the list is empty
```

Use the first to visit everything. Use the second when you need the last node itself, for example to append after it, and check for the empty list first.

Each time you write `x.next` or `x.val`, ask: can `x` be `null` here? If it can, the program throws `NullReferenceException`. That is the commonest linked-list bug, and the loop condition is what has to rule it out.

## Insert and delete: rewiring pointers
Insert a new node 9 after the node `p` (the 7):

```fig
before        [3] -> [7] -> [5]
                      p

1: node.next = p.next
              [3] -> [7] -> [5]
                             ^
                     [9] ----'

2: p.next = node
              [3] -> [7]    [5]
                      |      ^
                      v      |
                     [9] ----'

result        [3] -> [7] -> [9] -> [5]
```

```cs
var node = new ListNode { val = 9 };
node.next = p.next;  // 1: hook up the new node
p.next = node;       // 2: then redirect p
```

The order matters. `p.next` is the only reference to the rest of the list. Do step 2 first and `p.next` is the new node, so nothing refers to `[5]` any more. Step 1 would then run `node.next = node`: the new node points at itself, and a walk from the head goes round it forever. The rule that prevents this: **before you overwrite a `next`, make sure something else still refers to what it pointed at**, either another node's field or a local variable you saved first.

Deleting is one assignment. To remove the node after `p`, make `p` skip it:

```fig
before     [3] -> [7] -> [5]
            p

p.next = p.next.next

after      [3] ---------> [5]
           [7] is unreachable
```

Nothing refers to `[7]` now, so the garbage collector reclaims it; in C# there is nothing to free. Notice what you needed: the node **before** the one being removed. That is why list code carries a `prev` reference, and why removing the head (which has no node before it) is a special case.

One trick worth knowing: if you are handed only the node `n` to delete, not the one before it, copy the next node's value into `n` and unlink the next node instead: `n.val = n.next.val; n.next = n.next.next;`. It cannot work on the last node.

## The dummy head
Task: remove every node whose value is 6. The head itself may have to go, perhaps several times in a row, so code written the obvious way needs one loop for the head and another for the rest.

A **dummy head** is an extra node you create and place in front of the real head. It carries no data. It is also called a **sentinel**: a node that exists only to remove special cases. Now every real node has a node before it, so one rule covers them all, and the answer at the end is `dummy.next`, which is correct even if the old head was removed or nothing is left.

```cs
ListNode RemoveAll(ListNode head, int x) {
    var dummy = new ListNode { next = head };
    ListNode prev = dummy;
    while (prev.next != null) {
        if (prev.next.val == x) {
            prev.next = prev.next.next;
        } else {
            prev = prev.next;
        }
    }
    return dummy.next;
}
```

```fig
remove 6 from 6 -> 1 -> 6 -> 6 -> 2
D is the dummy

prev  prev.next  action   list after
D     6          unlink   1 6 6 2
D     1          advance  1 6 6 2
1     6          unlink   1 6 2
1     6          unlink   1 2
1     2          advance  1 2
2     null       stop

return D.next:  1 -> 2
```

`prev` always stands on the node before the one being examined. After an unlink `prev` does **not** advance, because the node that just became `prev.next` has not been examined yet (rows 3 and 4: two 6s in a row). Advancing in both branches is the classic bug here.

Reach for a dummy whenever the first node might change: deleting, inserting before the head, merging, or building a new list from nothing.

## Reversing a list
Turn 1 -> 2 -> 3 into 3 -> 2 -> 1 without creating nodes. Every arrow has to flip, so walk the list and point each node's `next` at the node behind it. That takes three references:

- `prev`: the head of the part already reversed (starts as `null`)
- `cur`: the node whose arrow is flipped in this pass
- `next`: a saved copy of `cur.next`, because the flip destroys the only way forward

```cs
ListNode Reverse(ListNode head) {
    ListNode prev = null, cur = head;
    while (cur != null) {
        ListNode next = cur.next;  // save
        cur.next = prev;           // flip
        prev = cur;                // step
        cur = next;                // step
    }
    return prev;
}
```

```fig
start   prev: null
        cur:  1 -> 2 -> 3

pass 1  prev: 1
        cur:  2 -> 3

pass 2  prev: 2 -> 1
        cur:  3

pass 3  prev: 3 -> 2 -> 1
        cur:  null     loop ends
```

Each pass moves one node from the front of `cur`'s list to the front of `prev`'s list. Between them the two lists always hold every node, which is why nothing is lost. `prev` starts as `null` so that the old head, which becomes the new tail, ends up with `next == null`. Return `prev`: `cur` is `null` by then, and `head` still refers to the old first node, which is now the last one.

The recursive version says: reverse everything after the head, then hang the head on the end.

```cs
ListNode ReverseRec(ListNode head) {
    if (head == null || head.next == null) {
        return head;
    }
    ListNode newHead = ReverseRec(head.next);
    head.next.next = head;
    head.next = null;
    return newHead;
}
```

```fig
ReverseRec(1 -> 2 -> 3)
  ReverseRec(2 -> 3)
    ReverseRec(3)     returns 3
  back at 2:  3 -> 2
back at 1:    3 -> 2 -> 1
```

When the inner call returns, `head.next` still refers to the node that used to come second, and that node is now the **last** node of the reversed rest. `head.next.next = head` hangs the head after it. `head.next = null` makes the head the new tail; leave it out and the head and the old second node point at each other, a loop with no end.

The recursion holds one call frame per node (the block of stack memory every unfinished call keeps, explained in {{memory-model}}), so it uses O(n) extra memory and a very long list can overflow the stack. The loop uses O(1). Write the loop unless you are asked for recursion.

## Merging and building with a tail
Merge two sorted lists into one sorted list, reusing the nodes. The idea is the one used for sorted arrays: look at the two fronts, take the smaller, move on. What is new is how the result is built: a dummy node to start from, and a `tail` reference that always stands on the last node of the result.

```cs
ListNode Merge(ListNode a, ListNode b) {
    var dummy = new ListNode();
    ListNode tail = dummy;
    while (a != null && b != null) {
        if (a.val <= b.val) {
            tail.next = a;
            a = a.next;
        } else {
            tail.next = b;
            b = b.next;
        }
        tail = tail.next;
    }
    tail.next = a ?? b;
    return dummy.next;
}
```

```fig
a: 1 -> 3 -> 8     b: 2 -> 3 -> 9

a  b  take      result so far
1  2  1 from a  1
3  2  2 from b  1 2
3  3  3 from a  1 2 3
8  3  3 from b  1 2 3 3
8  9  8 from a  1 2 3 3 8
-  9  a ran out: attach rest of b

result: 1 2 3 3 8 9
```

`a ?? b` means `a`, unless `a` is `null`, then `b`. When the loop ends one list has run out. What remains of the other is already linked and sorted, so one assignment attaches all of it. `<=` takes from `a` on a tie, so equal values keep their original order.

**Adding two numbers** builds a list the same way. Each list is a number with one digit per node, **lowest digit first**: 478 is 8 -> 7 -> 4. That order is a gift, because addition by hand starts at the units and the units are at the heads. Add the two digits and the carry, append a node holding `sum % 10`, and carry `sum / 10` to the next column. Keep going while either list has digits **or a carry is left over**.

```fig
478 + 59     a: 8 -> 7 -> 4
             b: 9 -> 5

a  b  carry  sum  digit  new carry
8  9  0      17   7      1
7  5  1      13   3      1
4  -  1      5    5      0

result: 7 -> 3 -> 5   (537)
```

The full code is worked problem 2.

## Reversing part of a list
Reverse only positions `left` to `right` (counting from 1) and leave the rest alone: 1 2 3 4 5 6 with left 2 and right 5 becomes 1 5 4 3 2 6.

Walk to the node just **before** the range and call it `before`. A dummy guarantees it exists even when the range starts at the head. `cur` is the first node of the range, and it never changes: it sinks to the back as the others pass it. Again and again, take the node right after `cur`, unlink it, and insert it right after `before`.

```cs
ListNode ReverseBetween(ListNode head,
                        int left, int right) {
    var dummy = new ListNode { next = head };
    ListNode before = dummy;
    for (int i = 1; i < left; i++) {
        before = before.next;
    }
    ListNode cur = before.next;
    for (int i = 0; i < right - left; i++) {
        ListNode move = cur.next;
        cur.next = move.next;
        move.next = before.next;
        before.next = move;
    }
    return dummy.next;
}
```

```fig
left = 2, right = 5
before = node 1, cur = node 2

start    1 [2 3 4 5] 6
move 3   1 [3 2 4 5] 6
move 4   1 [4 3 2 5] 6
move 5   1 [5 4 3 2] 6
```

The three assignments are a delete followed by an insert: `cur.next = move.next` unlinks `move`, `move.next = before.next` points it at the current front of the range, and `before.next = move` makes it the new front. Each `next` is overwritten only after its old target is safe somewhere else, the same rule as before. Note that `move.next` is set to `before.next`, not to `cur`: they are the same node only in the first pass.

**Reversing in groups of k** is this job repeated. With k = 3, the list 1 2 3 4 5 6 7 8 becomes 3 2 1 6 5 4 7 8; a leftover shorter than k stays as it is. For each group: check that k nodes exist, reverse them, reconnect the group to what comes before and after, and the old first node of the group, now its last, is the `before` of the next group. Worked problem 4 has the code.

```fig
k = 3    1 2 3 4 5 6 7 8

group 1  [3 2 1] 4 5 6 7 8
group 2  3 2 1 [6 5 4] 7 8
7 8      fewer than 3 left: keep
```

## Three classics that combine the moves
**Palindrome.** Does the list read the same in both directions, like 1 2 3 2 1? You cannot walk backwards, so make the back half walk forwards: find the middle with a slow and a fast pointer (one node per step and two per step, so the slow one is halfway when the fast one runs off the end; taught in {{two-pointers-same}}), reverse from the middle on, then walk in from both ends comparing values. O(n) time and O(1) extra space. Worked problem 1 has the code.

```fig
1 -> 2 -> 3 -> 2 -> 1     middle = 3

reverse from the middle on:
1 -> 2 -> 3 <- 2 <- 1

compare from both ends: 1 1, 2 2, 3 3
```

**Intersection.** Two lists join and share their last nodes: the same node objects, not just equal values. Find the first shared node.

```fig
a: 1 -> 2 -> 3
              \
               8 -> 9
              /
b:      5 ---'
```

If both lists had the same length you would walk them together and compare references. They do not, so let each walker continue onto the **other** list when it runs out. Both then cover the same total distance, so they reach the shared part on the same step.

```cs
ListNode Intersection(ListNode a,
                      ListNode b) {
    ListNode p = a, q = b;
    while (p != q) {
        p = p == null ? b : p.next;
        q = q == null ? a : q.next;
    }
    return p;
}
```

```fig
step  p     q
0     1     5
1     2     8
2     3     9
3     8     null
4     9     1     q restarts on a
5     null  2
6     5     3     p restarts on b
7     8     8     same node: answer
```

`p != q` compares references, which is what "the same node" means. If the lists share nothing, both walkers become `null` on the same step, the loop ends and the method returns `null`.

**Copy with a random pointer.** Each node has `next` and also `random`, which may refer to any node in the list or be `null`. Produce a **deep copy**: all new nodes, whose references lead only to new nodes. The catch is that when you copy a node, the node its `random` refers to may not have a copy yet.

So make two passes with a `Dictionary` from each original node to its copy. Pass 1 creates every copy. Pass 2 sets each copy's `next` and `random` by looking up the copies of the original's `next` and `random`. Worked problem 3 has the code.

## C#'s own LinkedList<T>
.NET ships a ready-made **doubly** linked list, `LinkedList<T>`, whose nodes are `LinkedListNode<T>`. A problem that hands you a `ListNode` wants the pointer work done by hand. `LinkedList<T>` is for when a list is a tool inside something bigger.

```cs
var list = new LinkedList<int>();
list.AddLast(2);               // 2
list.AddLast(3);               // 2 3
LinkedListNode<int> n =
    list.AddFirst(1);          // 1 2 3
list.AddAfter(n, 9);           // 1 9 2 3
list.Remove(n);                // 9 2 3
int a = list.First.Value;      // 9
int b = list.Last.Value;       // 3
list.RemoveLast();             // 9 2
int c = list.Count;            // 2
```

- `AddFirst`, `AddLast`, `AddBefore(node, x)`, `AddAfter(node, x)`: O(1); each returns the new node
- `Remove(node)`, `RemoveFirst()`, `RemoveLast()`: O(1)
- `Remove(value)` and `Find(value)`: O(n), they search from the front
- `First` and `Last`: the end nodes, or `null` when the list is empty
- `node.Value`, `node.Next`, `node.Previous`: `Next` is `null` on the last node
- `Count`: O(1), the list keeps a counter
- There is no indexer: `list[i]` does not compile

The fast operations need the **node**. Keep the node that `AddFirst` returns, usually in a `Dictionary`, and removal is O(1). Search by value and it is O(n). That pairing of a dictionary with a linked list is the LRU cache: see worked problem 4 of {{csharp-collections}} and the {{caches|Caches}} lesson.

## Habits that prevent null bugs
- Draw boxes and arrows for a three-node example before writing code, and redraw after every assignment.
- Name references by their role: `prev`, `cur`, `next`; `dummy` and `tail`; `slow` and `fast`.
- Before every `x.next` or `x.val`, ask whether `x` can be `null`. The loop condition has to rule it out.
- Save before you overwrite: copy `cur.next` into a local before assigning to `cur.next`.
- Use a dummy whenever the first node might change, and return `dummy.next`.
- Decide what to return by asking which reference is on the first node **now**: `prev` after a reverse, `dummy.next` after a build.
- Test by hand: the empty list, one node, two nodes, and a change at the head and at the tail.

A sentence worth saying out loud in the interview: "I'll put a dummy node in front so the head is not a special case, and when I'm done I'll check the empty list and a single node."

## Costs and which move to reach for
```fig
walk, count, search     O(n)
reach node i            O(i)
insert or delete at a
  node you hold         O(1)
reverse with a loop     O(n), O(1) space
reverse by recursion    O(n), O(n) stack
merge two sorted lists  O(n + m)
reverse in groups of k  O(n), O(1) space
copy with random        O(n), O(n) space
palindrome check        O(n), O(1) space
intersection            O(n + m)
```

All of these touch each node a fixed number of times, so the time is linear. The extra space is O(1) whenever you only rewire nodes that already exist, and O(n) when you create something per node: a dictionary entry, a copy, or a call frame.

- The first node may change or vanish: dummy head, return `dummy.next`
- The order must flip, in whole or in part: the three-reference reverse
- Two sorted inputs, or a result built node by node: dummy plus `tail`
- Middle, n-th from the end, or a cycle (a list that loops back on itself): slow and fast pointers ({{two-pointers-same}})
- Compare the two ends: find the middle, reverse the back half
- k sorted lists: a min-heap of the heads, a container that always hands back its smallest item ({{heap}})
- O(1) removal with a handle to the item: a doubly linked list plus a dictionary
