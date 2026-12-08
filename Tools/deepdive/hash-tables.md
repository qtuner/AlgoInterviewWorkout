## The problem: find by key without scanning
You hold a million user records and keep getting asked "is user 8841 here, and what is their score?". With a plain list you compare against the records one by one: O(n) per question. Keeping the list sorted and binary searching (halving the range still to be searched at every step; see {{binary-search}}) brings that down to O(log n), but then every insert has to shift elements to keep the order.

A **hash table** answers in O(1) on average: about the same handful of steps whether it holds ten keys or ten million. In C# it is `Dictionary<K, V>` (key to value) and `HashSet<T>` (keys only). The {{csharp-collections}} lesson covers how to call them. This lesson is about how they work inside, which is what an interviewer wants when they ask "how does a hash map work, can you build one?", and about the problem patterns that all rest on that one fast lookup.

```fig
                find      add
unsorted list   O(n)      O(1)
sorted array    O(log n)  O(n)
hash table      O(1)*     O(1)*

* on average; explained below
```

## The trick: compute where the key lives
An array can jump straight to slot `i`. So turn the key into an array index, and storing and finding both become one jump. That takes two steps.

A **hash function** turns a key into an `int`, called its **hash code**. The same key always gives the same number, however often you ask. In C# every object has one: `key.GetHashCode()`.

The table is an array of slots called **buckets**, and its length is the **capacity**. The bucket for a key is `hash code % capacity`: the remainder after dividing by 8 is one of 0 to 7, so it always names a bucket.

```fig
key "cat"
  hash function   ->  98262
  98262 % 8       ->  bucket 6
```

A hash function for a string mixes every character with its position. This one multiplies by 31 at each step. It is here only to make the idea concrete: .NET uses a different, stronger function.

```cs
int Hash(string s) {
    int h = 0;
    foreach (char c in s) {
        h = h * 31 + c;   // overflow just wraps
    }
    return h;
}
// Hash("cat") is 98262
// Hash("act") is 96402
```

Three things matter about a hash function: it is **deterministic** (same key, same code), it is fast, and it **spreads** keys evenly over the buckets. Adding up the character codes would also be a legal hash function, but a poor one: `cat` and `act` would both give 312 and always share a bucket.

Two C# details. Hash codes can be negative, and `%` keeps the sign of its left side (`-7 % 8` is -7, not an index). So the sign bit is cleared first: `(hash & 0x7fffffff) % capacity`, where `0x7fffffff` is the `int` with every bit set except the sign bit. And in modern .NET a string keeps its hash code only for one run of the program; the next run gives it a different one, on purpose. So never save hash codes, and never rely on the order in which a dictionary lists its keys.

## Collisions, and chaining
There are far more possible keys than buckets, so sooner or later two different keys land in the same bucket. That is a **collision**. It is normal, not an error, and every hash table needs a plan for it.

Plan one is **chaining**: each bucket holds a small list (a chain) of all the entries that landed there. Below are four id-to-name entries in a table of capacity 8. An `int` key is its own hash code, so the index is `key % 8`.

```fig
19 % 8 = 3     42 % 8 = 2
11 % 8 = 3     27 % 8 = 3

0:
1:
2: (42,Bo)
3: (19,Ann) (11,Cy) (27,Di)
4:
5:
6:
7:
```

To **find** key 27: compute bucket 3, then walk that chain comparing keys with `Equals`: 19 no, 11 no, 27 yes. To **add**: walk the chain first; if the key is already there replace its value, otherwise append a new entry. To **remove**: find the entry in its chain and take it out.

Two different checks are at work, and you should be able to say so: the hash code picks the bucket, then `Equals` picks the entry inside the bucket. Equal hash codes do not mean equal keys.

This is the version to write when asked to implement a hash map, and it is the lesson's template. Textbooks draw each chain as a linked list, a chain of nodes that each point at the next (see {{linked-list}}); a `List` per bucket is the same idea and shorter to write. `Dictionary` and `HashSet` in .NET use chaining too.

## The other plan: open addressing
**Open addressing** keeps no chains: every entry sits directly in the array. If the key's own slot (its home slot) is taken, try another. The simplest rule is **linear probing**: try the next slot, then the next, wrapping around at the end. The same four keys:

```fig
19: slot 3 is free          -> 3
42: slot 2 is free          -> 2
11: 3 taken, 4 free         -> 4
27: 3 and 4 taken, 5 free   -> 5

slot: 0  1  2  3  4  5  6  7
key:  .  .  42 19 11 27 .  .
```

To find a key, start at its home slot and walk forward until you meet the key (found) or an **unused** slot (not there). Finding 27 checks slots 3, 4, 5. Looking for 35, whose home is also slot 3, checks 3, 4, 5, then reaches the unused slot 6 and stops.

That stopping rule makes removal awkward. Blank out slot 4 to remove 11, and a later search for 27 stops at the hole and wrongly reports it missing. So a removed slot is marked with a **tombstone**, a "deleted" marker: searches walk past it, inserts may reuse it.

The trade-off: chaining is simpler, removal is easy, and it copes with a crowded table. Open addressing keeps everything in one array, which is fast in practice, but it slows down sharply as the table fills, because taken slots clump into long runs (**clustering**). The fourth worked problem builds one.

## Load factor, resizing and the O(1) claim
The **load factor** is entries divided by capacity. With chaining and a hash function that spreads well, it is also the average chain length. Four entries in 8 buckets is 0.5. Put 4,000 entries in 8 buckets and every chain holds about 500: each lookup crawls.

So when the load factor passes a threshold (0.75 and 1 are common choices), the table **resizes**: it allocates a bigger array, usually double, and files every entry again. The index must be recomputed, because it depends on the capacity. This is called **rehashing**.

```fig
capacity 8       capacity 16
2: 42            3:  19      19 % 16
3: 19 11 27      10: 42      42 % 16
                 11: 11 27   11, 27 % 16
```

Added to the template, resizing is a few lines. `Bucket` reads `buckets.Length`, so once the new array is in place it files entries by the new capacity:

```cs
void Resize() {
    var old = buckets;
    buckets = new List<Entry>[old.Length * 2];
    foreach (var b in old) {
        if (b == null) continue;
        foreach (var e in b) {
            Bucket(e.key).Add(e);
        }
    }
}
```

A resize touches every entry: O(n). But doubling makes it rare. Growing from 16 to n entries re-files 16 + 32 + 64 + ... + n entries in total, which is less than 2n. Spread over the n inserts, that is a constant per insert. This is what **amortised O(1)** means: one insert can be slow, the average over a long run is constant. `List<T>.Add` grows the same way.

Now the cost claim can be stated properly. One operation costs: compute the hash code, jump to the bucket, compare against the entries in that one chain. With keys spread evenly and the load factor held below 1, a chain holds one or two entries on average, whatever n is. That is the O(1).

"On average" hides two conditions. First, the keys must spread. If every key had the same hash code, all n entries would sit in one chain, every operation would scan it, and the table would be a slow list: O(n) per operation, O(n^2) to insert n keys. Second, the insert that triggers a resize is O(n) by itself.

The spoken answer to "how does a hash map work?": "It is an array of buckets. The key's hash code, modulo the array length, picks a bucket. Keys that collide share the bucket in a small list and are told apart with Equals. When the table gets too full it doubles the array and files everything again. So lookup, insert and remove are O(1) on average, amortised for inserts, and O(n) in the worst case, when many keys collide."

Hashing the key is not free either. An `int` hashes in O(1). A string of length L costs O(L) to hash, and O(L) again to compare with `Equals`, so n lookups with long string keys cost O(n * L).

## What makes a good key in C#
A hash table calls two methods on a key: `GetHashCode()` to pick the bucket and `Equals()` to pick the entry. They must agree: **two keys that are equal must return the same hash code**. Otherwise an equal key is sent to a different bucket and never found. The reverse is not required: unequal keys may share a hash code, and that is just a collision.

- `int`, `long`, `char`, `string`: compared by value. Safe keys.
- Tuples such as `(int r, int c)`: compared item by item. Safe keys.
- A `record`: the compiler writes value-based `Equals` and `GetHashCode` for you.
- Arrays and `List<T>`: compared by **reference**. Two arrays with equal contents are different keys.
- Your own `class`: by reference, unless you override **both** methods.

```cs
class PtC { public int X, Y; }
record PtR(int X, int Y);

var a = new HashSet<PtC>();
a.Add(new PtC { X = 1, Y = 2 });
bool f1 = a.Contains(new PtC { X = 1, Y = 2 });
// false: a class compares by reference

var b = new HashSet<PtR>();
b.Add(new PtR(1, 2));
bool f2 = b.Contains(new PtR(1, 2));
// true: a record compares by value
```

When a list of things has to be a key, build a string or a tuple from it: letter counts become `string.Join(",", counts)`, a grid cell becomes `(r, c)`.

The second trap is a **mutable key**: an object whose hash code depends on fields that can change. The table files an entry under the hash code the key had when it was added. Change a field afterwards and the same object hashes to a different place, so the lookup searches where the entry is not.

```cs
class Pt {
    public int X, Y;
    public override bool Equals(object o) =>
        o is Pt p && p.X == X && p.Y == Y;
    public override int GetHashCode() =>
        X * 31 + Y;
}

var set = new HashSet<Pt>();
var pt = new Pt { X = 1, Y = 2 };
set.Add(pt);               // filed under 33
pt.X = 5;                  // now hashes to 157
bool f3 = set.Contains(pt);
// false: the entry is lost inside the set
```

The rule: never change a key while it is in a table. Strings, numbers and tuples of them cannot go wrong this way, which is one more reason to prefer them.

## Pattern: seen it, or seen its partner?
Every hashing pattern is the same move: while scanning, **remember what you have passed in a table, so that a question about the past costs O(1) instead of a rescan**.

The plainest form is a **seen set**. Does any value repeat? Walk the array; if the value is already in the set the answer is yes, otherwise add it.

```cs
var seen = new HashSet<int>();
foreach (int x in nums) {
    if (!seen.Add(x)) return true;
}
return false;
```

`Add` returns `false` when the value was already present, so one call tests and inserts.

**Complement lookup** asks about a partner instead of a twin. Two Sum: find two positions whose values add up to `target`. Standing on `x`, the only value that helps is `target - x`, so ask the table whether that value has gone by. Store value to index, so you can say where it was.

```fig
nums = [8, 3, 11, 5, 6], target = 14

i  x   need  map before    action
0  8   6     {}            store 8:0
1  3   11    {8:0}         store 3:1
2  11  3     {8:0, 3:1}    found: 1, 2
```

Look first, store second. Stored first, then with target 16 the 8 at index 0 would find **itself** as its own partner. One pass, O(n) time and O(n) extra space, against O(n^2) for trying every pair.

## Pattern: counting
A **frequency map** is a dictionary from item to how many times it occurred. Build it in one pass, then answer from the counts: the most common item, whether two strings use the same letters, which items occur exactly once.

First non-repeating character: count everything, then walk the **string** again and return the first position whose character has count 1.

```cs
int FirstUnique(string s) {
    var cnt = new Dictionary<char, int>();
    foreach (char c in s) {
        cnt[c] = cnt.GetValueOrDefault(c) + 1;
    }
    for (int i = 0; i < s.Length; i++) {
        if (cnt[s[i]] == 1) return i;
    }
    return -1;
}
```

```fig
s = "swiss"
counts:  s:3  w:1  i:1

i  char  count
0  s     3      keep going
1  w     1      return 1
```

The second pass goes over the string, not over the dictionary, because the question is about position and a dictionary promises no order. Two O(n) passes are still O(n).

When the keys are known to be lowercase letters, an `int[26]` indexed by `c - 'a'` does the same job with no hashing at all: every key has its own slot, so there are no collisions. The space is then O(1), because 26 does not grow with the input.

## Pattern: grouping by a computed key
To collect items that belong together, invent a **key that is identical for every member of a group and different between groups**, and use it in a dictionary from key to list. All the thinking is in choosing the key.

Anagrams are words made of the same letters. Sorting a word's letters gives the same string for every word in the group, so that string is the key.

```fig
word  key (letters sorted)
tea   aet
ate   aet
bat   abt
eat   aet
tab   abt

aet -> [tea, ate, eat]
abt -> [bat, tab]
```

```cs
var groups =
    new Dictionary<string, List<string>>();
foreach (string w in words) {
    char[] cs = w.ToCharArray();
    Array.Sort(cs);
    string key = new string(cs);
    if (!groups.TryGetValue(key, out var g)) {
        g = new List<string>();
        groups[key] = g;
    }
    g.Add(w);
}
```

Other keys built the same way: `r - c` for cells on one diagonal, `(r / 3, c / 3)` for the 3 by 3 box of a Sudoku cell, a word's length, a number's remainder when divided by k. The key has to be a type that compares by value, which is why the sorted letters are turned back into a `string` and not left as a `char[]`.

## Pattern: where was it, and runs
Storing **value to index** instead of the bare value lets you ask how far back something was. Are there two equal values at most `k` positions apart? Keep each value's latest index.

```fig
nums = [7, 2, 5, 7, 2, 2], k = 2

i  x  last  gap  action
0  7  -     -    store 7:0
1  2  -     -    store 2:1
2  5  -     -    store 5:2
3  7  0     3    too far, store 7:3
4  2  1     3    too far, store 2:4
5  2  4     1    1 <= 2: true
```

Overwrite the index every time. The latest occurrence is the closest one to whatever comes next, so an older index can never give a better answer.

**Longest consecutive run**: in an unsorted array, how long is the longest run of values x, x + 1, x + 2 and so on? Sorting gets there in O(n log n). A set gets there in O(n): put every value in a `HashSet`, then count upward only from values that **start** a run, meaning `x - 1` is not in the set.

```fig
nums = [9, 1, 4, 7, 3, 2, 8]

x  x-1 there?  action
9  yes         skip
1  no          count 1 2 3 4: length 4
4  yes         skip
7  no          count 7 8 9: length 3
3  yes         skip
2  yes         skip
8  yes         skip

answer: 4
```

The skip is what keeps it linear. Without it every value would start its own count and a long run would be walked again and again: O(n^2). With it each run is walked once, from its first value.

## When hashing is the wrong tool
- The input is **sorted** and you want a pair: two pointers, one index at each end moving inward ({{two-pointers-opposite}}), find it with O(1) extra space.
- You need **order**: the smallest key, the nearest key above x, all keys in a range. A hash table has none. Use a sorted array with binary search, or `SortedSet<T>`, which is a balanced {{dfs-tree|binary search tree}}.
- You need the k largest, or the minimum of a changing collection: that is a heap, a structure that always hands back its smallest or largest item ({{heap}}).
- The keys are a small dense range (letters, digits, 0 to n - 1): a plain array is simpler and faster.
- The question is about subarray **sums**: a set of values is not enough. Store running prefix sums, the totals from the start of the array up to each position, in a map (the {{prefix-sum}} lesson).
- Memory is tight: a table costs O(n) extra space.

The honest summary: hashing buys time with memory. Two Sum drops from O(n^2) to O(n) by spending O(n) space. When the interviewer follows up with "now without the extra space", the usual answer is to sort and use two pointers: O(n log n) time and no table. Say what that costs you: sorting loses the original positions.

## Costs to know by heart
```fig
find, add, remove         O(1) average
the same, worst case      O(n)
one add that resizes      O(n), rare
n adds, resizes included  O(n) total
hash a string, length L   O(L)
space for n entries       O(n)
seen set, two sum, counts O(n) time
longest consecutive run   O(n) time
group n words of length L O(n L log L)
```

Each "average" assumes a hash function that spreads the keys and a table that resizes. Name both when you claim O(1).
