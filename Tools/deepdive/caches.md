## What a cache is and why it exists
Some answers are slow to get: a database query, a call to another service, a file read, a long calculation. A **cache** is a small, fast store, usually in memory, that keeps answers it has already fetched, so the next request for the same thing is served at once. In code it is a lookup from a **key** (what was asked) to a **value** (the answer): at heart, a `Dictionary`.

```cs
string GetUser(int id) {
    if (cache.TryGetValue(id, out string u)) {
        return u;               // fast path
    }
    u = LoadFromDatabase(id);   // slow path
    cache[id] = u;
    return u;
}
```

A bare dictionary has two problems. It grows for ever, and memory is limited, so a real cache has a **capacity** and must throw something out when it is full. And its copy can go out of date when the real data changes. Most of this topic is about the first problem: which entry do you throw out? You want the one least likely to be asked for again, nobody can see the future, so every policy is a guess based on past use.

Candidates report "implement an LRU cache" as one of the most frequently asked coding questions in Microsoft loops, usually followed by "add a TTL", "make it thread-safe", "what if you wanted LFU" and "how would you find out why it misses so much". It is popular because it is small enough for half an hour and still needs two data structures working together, careful pointer work and design judgement.

## The words you need
- **Hit**: the key was in the cache. **Miss**: it was not, so the slow source had to be asked.
- **Hit rate**: hits divided by all lookups. 70 hits and 30 misses is a 70% hit rate.
- **Capacity**: the most entries the cache may hold.
- **Eviction**: removing an entry to make room. The **eviction policy** is the rule that picks which one.
- **LRU** (least recently used): evict the entry unused for the longest time. **LFU** (least frequently used): evict the entry used the fewest times.
- **TTL** (time to live): how long an entry stays valid after it is written. **Expiry**: an entry's TTL running out.
- **Stale**: the cached copy no longer matches the real data.
- **Invalidation**: removing or replacing a cached entry because the real data changed.
- **Memoisation**: caching the results of a function, keyed by its arguments. Top-down dynamic programming, where a recursive function remembers each answer so that it is worked out only once ({{dp-1d}}), is exactly this.

Two words describe who keeps the cache and the real data in step. **Cache-aside**: your code talks to both, as in `GetUser` above. It reads the cache first, loads from the source on a miss and stores the result; when it changes data it writes to the source and removes the cached entry. **Write-through**: every write goes to the cache, and the cache itself writes it on to the source straight away. Reads then always find current data, at the price of every write paying for two.

## LRU: why it takes two structures
LRU bets that what was used recently will be used again soon. A **use** is a `Get` that finds the key, or any `Put`. When the cache is full and a new key arrives, the entry whose last use is furthest in the past goes. The interview requirement is that `Get` and `Put` both run in O(1).

Look at what each half of the job needs. Finding a key fast is a `Dictionary`: O(1). But a dictionary has no idea in what order its entries were used. Keeping entries in order of use means moving one to the "newest" end on every use and removing one from the "oldest" end on eviction. In an array or `List<T>`, moving an item from the middle to the front shifts everything in between: O(n). In a **doubly linked list**, a chain of nodes in which each node holds a reference to the one before it and the one after it ({{linked-list}}), it is a few reference assignments, O(1), provided you already hold the node.

"Provided you already hold the node" is where the two join: the dictionary maps each key to its **node** in the list, not to the value.

```fig
map: key -> node

 7 ---------------------.
 4 -------------.       |
 9 -----.       |       |
        v       v       v
 H <-> [9] <-> [4] <-> [7] <-> T
      newest          oldest
```

Why doubly linked: unlinking a node needs the node before it, and only a `prev` reference gives you that without a walk. Why each node stores its **key** as well as its value: eviction starts from the oldest node and must also delete that key from the dictionary.

The sentence to say: "A dictionary gives me O(1) lookup, a doubly linked list gives me O(1) reordering, and the dictionary stores the list's nodes, so I never have to search the list."

## Get and put, drawn
A cache of capacity 3 holding keys 9, 4 and 7, newest first. H and T are the two ends of the list.

```fig
start        H  9  4  7  T

Get(7)       hit: unlink 7, add at front
             H  7  9  4  T

Put(5, ..)   new key, cache full:
             evict the node before T (4)
             and drop key 4 from the map
             H  5  7  9  T

Put(9, ..)   existing key: new value,
             move to front, no eviction
             H  9  5  7  T

Get(4)       miss: return -1, no change
```

Four cases cover everything. `Get` on a missing key changes nothing. `Get` on a present key moves it to the front. `Put` on a present key replaces the value and moves it to the front. `Put` on a new key evicts the oldest first if the cache is full, then adds at the front. Notice that even `Get` changes the list. That fact comes back when two threads share the cache.

## Writing it by hand: sentinels
`H` and `T` above are **sentinels**: two empty nodes, `head` and `tail`, that are always in the list and never hold data (the dummy head from {{linked-list}}, at both ends). With them every real node always has a non-null `prev` and `next`, so the two list operations need no `if` at all. Without them each has four cases: empty list, only node, first node, last node.

```cs
class Node {
    public int key, val;
    public Node prev, next;
}

void Unlink(Node n) {
    n.prev.next = n.next;
    n.next.prev = n.prev;
}

void AddFront(Node n) {
    n.next = head.next;
    n.prev = head;
    head.next.prev = n;
    head.next = n;
}
```

`Unlink` makes the two neighbours point at each other. `AddFront` puts `n` between `head` and the old first node:

```fig
before    H <-> [9] <-> ...

1  n.next = head.next     n  -> [9]
2  n.prev = head          H <-  n
3  head.next.prev = n     n <-  [9]
4  head.next = n          H  -> n

after     H <-> [n] <-> [9] <-> ...
```

`head.next` is assigned **last**, because lines 1 and 3 still need the old first node, and `head.next` is the only reference to it.

The cache is then short. `Get`: look the key up; on a miss return -1; on a hit `Unlink`, `AddFront`, return the value. `Put`: if the key exists, `Unlink` its node; otherwise, if the cache is full, take `tail.prev`, `Unlink` it and remove its key from the dictionary, then create a node and register it; either way set the value and `AddFront`. The complete class is the lesson's template.

Two things to say while writing it. The class assumes a capacity of at least 1, so ask. And returning -1 for a miss comes from the classic statement of the question; a real cache would be generic and offer `bool TryGet(key, out value)`.

## A full trace
Capacity 3. The list is shown newest first.

```fig
call        returns  list      evicted
Put(1, 10)           1
Put(2, 20)           2 1
Put(3, 30)           3 2 1
Get(1)      10       1 3 2
Put(4, 40)           4 1 3     2
Get(2)      -1       4 1 3
Put(3, 33)           3 4 1
Put(5, 50)           5 3 4     1
Get(1)      -1       5 3 4
Get(4)      40       4 5 3
```

`Get(1)` saved key 1 from the first eviction: it moved to the front, so key 2 was the oldest when key 4 arrived. `Put(3, 33)` hit an existing key, so nothing was evicted even though the cache was full. That use of key 3 left key 1 at the back, and key 5 pushed it out.

## The shorter version with LinkedList<T>
.NET's `LinkedList<T>` is already a doubly linked list with O(1) `AddFirst`, `RemoveLast` and `Remove(node)`, so it can replace the hand-written nodes. Each list entry is a (key, value) tuple, and the dictionary stores the `LinkedListNode`.

```cs
class LRUCache {
    int cap;
    LinkedList<(int key, int val)> order = new();
    Dictionary<int,
        LinkedListNode<(int key, int val)>> map
        = new();
    public LRUCache(int cap) { this.cap = cap; }

    public int Get(int key) {
        if (!map.TryGetValue(key, out var n)) {
            return -1;
        }
        order.Remove(n);
        order.AddFirst(n);
        return n.Value.val;
    }
    public void Put(int key, int val) {
        if (map.TryGetValue(key, out var n)) {
            order.Remove(n);
        } else if (map.Count == cap) {
            map.Remove(order.Last.Value.key);
            order.RemoveLast();
        }
        map[key] = order.AddFirst((key, val));
    }
}
```

`order.Remove(n)` takes a node and is O(1); the overload that takes a value searches the list and is O(n). `AddFirst(n)` re-inserts that same node, and `AddFirst((key, val))` creates a node and returns it. In `Put` the `else if` matters: nothing is evicted when the key already exists.

`Put` swaps in a fresh node instead of editing the old one, for a C# reason: a tuple is a value type (reading or assigning it copies the whole value, see {{memory-model}}), so `n.Value` hands back a copy and `n.Value.val = val` does not compile. You would have to assign a whole tuple: `n.Value = (key, val)`.

Which version to write? Ask: "I can use `LinkedList<T>`, or write the list myself; which would you like to see?" Candidates report that interviewers often want the list by hand, which is why that is the template. Worked problem 4 of {{csharp-collections}} shows one more arrangement, a list of keys with two dictionaries.

## LFU: least frequently used
LFU keeps a **use count** per key and evicts the key with the smallest count. Among keys tied on the smallest count it evicts the least recently used one. It suits workloads where a few keys stay popular for a long time.

The O(1) design groups keys into **buckets** by count. Each bucket is a linked list of the keys with that count, most recently used first, so each bucket is a small LRU list. Three pieces of state:

- `items`: key to value, count and the key's node in its bucket
- `buckets`: count to the list of keys with that count
- `minFreq`: the smallest count that any key currently has

A use moves the key out of bucket `count` and to the front of bucket `count + 1`. An eviction removes the **last** key of bucket `minFreq`. `minFreq` never needs a search: a new key always has count 1, so adding one sets `minFreq = 1`; and if a use empties bucket `minFreq`, the key that just left it now has count `minFreq + 1`, so that is the new minimum.

```fig
capacity 3; bucket = count:[keys]

call    buckets            minFreq
Put(1)  1:[1]              1
Put(2)  1:[2 1]            1
Put(3)  1:[3 2 1]          1
Get(1)  1:[3 2] 2:[1]      1
Get(1)  1:[3 2] 3:[1]      1
Get(2)  1:[3] 2:[2] 3:[1]  1
Put(4)  1:[4] 2:[2] 3:[1]  1
        evicts 3, alone in bucket 1
Get(4)  2:[4 2] 3:[1]      2
        bucket 1 is empty: minFreq 2
Put(5)  1:[5] 2:[4] 3:[1]  1
        tie in bucket 2: evicts 2,
        its least recently used key
```

The weak spot of LFU shows if you go on: `Put(6)` would evict key 5, the newest entry, because new keys start at count 1. Meanwhile a key that was popular last week keeps its large count and is never evicted. Real LFU caches let counts fade over time. Worked problem 4 has the code.

## TTL: entries that expire
A **TTL** bounds how stale an entry can be: each entry is valid for a fixed time after it is written. Store the moment it stops being valid, `expires = now + ttl`, next to the value. The convention in this topic: an entry is valid while `now < expires` and expired once `now >= expires`.

Do not read the system clock inside the class. Pass the clock in as a function, so a test can move time by changing a variable instead of sleeping:

```cs
class TtlCache {
    Dictionary<string, (string val, long expires)>
        map = new();
    long ttl;
    Func<long> now;

    public TtlCache(long ttl, Func<long> now) {
        this.ttl = ttl;
        this.now = now;
    }
    public void Put(string key, string val) {
        map[key] = (val, now() + ttl);
    }
    public string Get(string key) {
        if (!map.TryGetValue(key, out var e)) {
            return null;
        }
        if (now() >= e.expires) {
            map.Remove(key);
            return null;
        }
        return e.val;
    }
}
```

```cs
long clock = 0;
var c = new TtlCache(10, () => clock);
c.Put("a", "x");            // expires at 10
clock = 9;
string s1 = c.Get("a");     // "x"
clock = 10;
string s2 = c.Get("a");     // null: expired
```

The lambda `() => clock` is an inline function. It reads the variable `clock` each time it is called, so the test controls time. Production code passes `() => Environment.TickCount64`, a millisecond counter that never jumps backwards (.NET 8 also has a `TimeProvider` class for this).

`Get` above does **lazy expiry**: an expired entry is removed only when someone asks for it. That is cheap, but an entry nobody reads again stays in memory and keeps occupying a slot. The other half is a **cleanup pass** that walks the entries from time to time and removes the expired ones. Real caches usually do both.

In the hand-written LRU a TTL is three changes: the node gains `public long expires;`, `Put` sets `n.expires = now() + ttl` before `AddFront`, and `Get`, after finding the node, first checks `now() >= n.expires` and if so unlinks it, removes the key and returns -1. Worked problem 2 is the full class on `LinkedList<T>`.

A cleanup pass over a `LinkedList<T>` must save the neighbour before removing a node, because `Remove` clears the removed node's `Previous` and `Next`:

```cs
var n = order.Last;
while (n != null) {
    var before = n.Previous;
    if (now() >= n.Value.expires) {
        order.Remove(n);
        map.Remove(n.Value.key);
    }
    n = before;
}
```

## Making it thread-safe
A **thread** is one independent path of execution, and a server runs many at once. If two threads call into the same cache at the same moment, their steps can interleave in any order. `AddFront` is four assignments; another thread running `Unlink` between the second and the third leaves nodes pointing at the wrong neighbours, and the list is corrupt from then on. `Dictionary` is not safe for simultaneous writes either.

The trap is thinking only `Put` writes. **`Get` writes too**: it moves the node to the front. So every operation changes shared state, and the fix is one **lock** that both methods take, so only one thread at a time is inside the cache:

```cs
class SafeCache {
    readonly object gate = new object();
    LRUCache inner = new LRUCache(1000);

    public int Get(int key) {
        lock (gate) { return inner.Get(key); }
    }
    public void Put(int key, int val) {
        lock (gate) { inner.Put(key, val); }
    }
}
```

- A **reader-writer lock** (`ReaderWriterLockSlim`) lets many readers in together while writers go alone. It does not help here, because an LRU `Get` is a writer: there are no pure readers to let in together.
- A `ConcurrentDictionary`, the library's thread-safe dictionary, does not help by itself either. The dictionary and the list must change together as one step, and two structures that are each safe are not safe as a pair.
- If the single lock becomes a bottleneck, split the cache into several smaller caches, each with its own lock, and pick one by a hash of the key, the number a dictionary computes from a key ({{hash-tables}}). This is called **sharding** or **lock striping**. Recency is then tracked per shard.

The sentence to say: "Even `Get` mutates the list, so I'd take one lock around both operations; a reader-writer lock buys nothing because there are no read-only operations." {{concurrency}} covers threads and locks in depth.

## More misses than hits: size or policy?
Candidates report this follow-up: the cache misses more than it hits; is it too small, or is the eviction policy wrong? Do not guess. Say what you would measure.

First sort the misses by cause. A key never requested before is a **cold miss**, and no cache of any size or policy could have served it. A key that was cached and has **expired** is a TTL question. A key that was cached and was **evicted** is the interesting kind. To count those, remember the keys (not the values) of recently evicted entries; a miss on one of them would have been a hit in a bigger or smarter cache.

Then record the sequence of requested keys and replay it offline against other capacities and policies. Only keys are needed, so this is cheap.

```fig
one recorded workload, LRU replay

capacity   hit rate
100        30%
200        59%
400        95%
800        95%
```

The hit rate climbs with capacity and then goes flat. That is a **size** problem: the **working set**, the keys in regular use (300 here), did not fit until the capacity passed it. The last 5% are one-off keys, cold misses, and no capacity fixes those.

```fig
a loop over 101 keys, capacity 100

policy     hit rate
LRU        0%
FIFO       0%
random     97%
```

Here the access pattern defeats the **policy**: the key LRU has just evicted is always the next one requested. FIFO (first in, first out) evicts whichever entry was added longest ago, and loses in the same way. Other patterns that defeat a policy: a one-off scan over every key flushes LRU's hot entries, and a change in which keys are popular leaves LFU clinging to old counts.

The sentence to say: "I'd split the misses into cold, expired and evicted, then replay the recorded keys at other capacities and with other policies. If more capacity fixes it, it was size. If another policy at the same capacity fixes it, it was the policy."

## Other policies, and the costs
- **FIFO** (first in, first out): evict the entry that was **added** longest ago, however often it is used. A queue plus a dictionary. `Get` does not reorder anything.
- **Random**: evict any entry. No bookkeeping at all, and on many workloads its hit rate is not far behind LRU.
- **LRU**: the usual default. Good when recent use predicts the next use.
- **LFU**: good when popularity is stable. Slow to forget, and hard on new keys.

```fig
design                get       put
LRU, dict + list      O(1)      O(1)
LRU, List<T> order    O(n)      O(n)
LRU, singly linked    O(n)      O(n)
LFU, count buckets    O(1)      O(1)
LFU, min-heap         O(log n)  O(log n)
TTL check on access   O(1)      O(1)
cleanup pass          O(n) per pass
```

The min-heap row is LFU with its keys kept in a heap ordered by count, a structure that hands back its smallest item and pays O(log n) for every change ({{heap}}). Every design stores O(capacity) entries. The O(1) rows share one idea: a dictionary takes you straight to the node, and a doubly linked list lets you move or remove that node without touching any other.
