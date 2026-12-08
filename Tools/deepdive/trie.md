## The problem: questions about prefixes
A **prefix** is the beginning of a string: "te" is a prefix of "tea" and of "ten". Some tasks are all about prefixes. Autocomplete: which stored words start with what the user typed? Validation: can the letters so far still become a word? Counting: how many words start with "te"?

A `HashSet<string>` answers "is exactly this word stored" quickly, but it is blind to prefixes. A hash set finds a key through its hash, a number computed from the whole string (the {{hash-tables}} lesson), and the hash of "te" says nothing about "tea". To answer a prefix question it must test every stored word, which is O(n * L) for n words of length L, on every query.

A **trie** (said "try", also called a prefix tree) answers the same question in O(L), where L is the length of the prefix. The number of stored words does not matter.

## What a trie looks like
A trie is a tree (nodes linked from parent to child, starting at one root; {{dfs-tree}} introduces the words) in which every step down uses up **one character**. The root stands for the empty string, and every other node stands for the string spelled by the path from the root to it. Here are the words tea, ten, to, in and inn:

```fig
          (root)
          /    \
         t      i
        / \      \
       e   o*     n*
      / \          \
     a*  n*         n*

* = a stored word ends at this node
```

Walking root, t, e, n spells "ten". The five words have 13 letters between them but the trie has only 8 nodes below the root, because "tea" and "ten" share the nodes for t and e, and "in" and "inn" share i and n. A shared prefix is stored once.

The stars matter. The node for "te" exists, but nobody inserted "te": it is only on the way to other words. And "in" is a word although its node is not at the bottom. So a path existing does not make it a word, and each node needs a flag, `isWord`, that says "a stored word ends exactly here".

## What is inside a node
A node does **not** store its letter. It holds an array of 26 links, one slot per letter, and the flag. The letter is implied by **which slot** of the parent points to the node.

```cs
class TrieNode {
    public TrieNode[] next = new TrieNode[26];
    public bool isWord;
}
```

A character becomes a slot number by subtracting `'a'`, because characters are numbers underneath: `'a' - 'a'` is 0, `'e' - 'a'` is 4, `'t' - 'a'` is 19.

```fig
the root after the five inserts

slot:    0  ...  8  ...  19  ...  25
letter:  a       i       t        z
link:    -       *       *        -

- is null: no word goes this way
* is a link to a child node
```

A `null` slot means no stored word continues with that letter. This layout is why each step costs O(1): there is no searching among the children, only one array index.

## Insert, traced
Start at the root. For each character: work out its slot, create a node there if the slot is `null`, then move into that child. After the last character, set `isWord` on the node you are standing on.

```fig
Insert("tea") into an empty trie
 t  slot 19  null: create  move down
 e  slot 4   null: create  move down
 a  slot 0   null: create  move down
 mark isWord            3 new nodes

Insert("ten")
 t  slot 19  exists        move down
 e  slot 4   exists        move down
 n  slot 13  null: create  move down
 mark isWord            1 new node
```

"to" then adds 1 node, "in" adds 2 and "inn" adds 1: 8 in total, the picture above.

Two details carry all the bugs. Create a node **only when the slot is null**: replacing an existing child cuts off every word stored below it. And set the flag **after** the loop, on the last node only: setting it inside the loop would turn "t" and "te" into words.

## Search and prefix, traced
Both lookups do the same walk: follow one slot per character, and give up the moment a needed slot is `null`. They differ only in the final question. **Search** asks: did the walk finish, and is `isWord` set there? **StartsWith** asks only: did the walk finish?

```fig
query  walk             Search  Starts
ten    t e n, a word    true    true
te     t e, no flag     false   true
in     i n, a word      true    true
tex    t e, x is null   false   false
at     a is null        false   false
```

"te" is the row to remember: the path exists, so it is a prefix, but the flag is off, so it is not a word. With the lesson's `Trie` class:

```cs
var trie = new Trie();
trie.Insert("tea");
trie.Insert("ten");
trie.Insert("in");
bool a = trie.Search("ten");      // true
bool b = trie.Search("te");       // false
bool c = trie.StartsWith("te");   // true
bool d = trie.StartsWith("tex");  // false
```

## Pattern 1: every word with a prefix
Autocomplete. Walk to the node of the prefix. Every word that starts with the prefix lives in the subtree under that node, so explore it depth-first (DFS: go all the way down one child before trying the next, the walk taught in {{dfs-tree}}). A `StringBuilder` holds the letters of the current path: append one going down, remove it coming back up.

```cs
List<string> WithPrefix(TrieNode root,
                        string prefix) {
    var res = new List<string>();
    var node = root;
    foreach (char c in prefix) {
        node = node.next[c - 'a'];
        if (node == null) return res;
    }
    var sb = new StringBuilder(prefix);
    Collect(node, sb, res);
    return res;
}
void Collect(TrieNode node, StringBuilder sb,
             List<string> res) {
    if (node.isWord) res.Add(sb.ToString());
    for (int i = 0; i < 26; i++) {
        if (node.next[i] == null) continue;
        sb.Append((char)('a' + i));
        Collect(node.next[i], sb, res);
        sb.Length--;
    }
}
```

```fig
WithPrefix(root, "t")

visit "t"     not a word
visit "te"    not a word
visit "tea"   word: add
visit "ten"   word: add
visit "to"    word: add

result: tea, ten, to
```

`(char)('a' + i)` turns a slot number back into its letter, and `sb.Length--` removes the last character so the next sibling starts from the right path. The results come out in alphabetical order for free, because the slots are scanned from a to z.

## Pattern 2: a count in every node
"How many stored words start with te?" Collecting them all just to count is wasteful. Add `public int count;` to the node and raise it on every node an insert moves into. (`??=` assigns only when the slot is `null`, so an existing child is kept.)

```cs
foreach (char c in word) {
    int i = c - 'a';
    node.next[i] ??= new TrieNode();
    node = node.next[i];
    node.count++;
}
node.isWord = true;
```

```fig
          (root)
          /    \
        t:3    i:2
        / \       \
     e:2   o:1    n:2
     / \            \
  a:1   n:1         n:1
```

Each node now knows how many words pass through it. Walk t, e and read 2: an O(L) answer with no exploring. The general idea: a node is the place to keep anything that is true of **all words sharing that prefix**. A count is one example. The complete word, stored at its end node, is another.

The counts also make deletion simple. For a word that is stored, walk it again and lower each count. A child whose count drops to 0 has no word left below it: set its slot to `null` and stop. If the walk reaches the end, clear `isWord` there.

## Pattern 3: a node as search state
Harder problems walk the trie **in step with** another search. The search carries a trie node that means "the letters chosen so far spell the path to here". Taking the next letter moves to that child. A `null` child means no stored word starts this way, so the search drops that branch at once, for every word together.

A wildcard is the smallest case: `.` matches any letter, so at a dot you try every child that exists and succeed if any one works.

```fig
match ".o" against the trie

.  try child i: i has no o     fail
   try child t: t has o, word  true
```

The first child failed and the second succeeded. Returning after the first child would have been wrong: a dot must try them all. Finding words in a grid of letters (the last worked problem: trace each word through neighbouring cells) is the same idea in two dimensions: the grid walk carries the node, and one walk tests all the words at once.

## How to recognise it
- Many prefix queries against a set of words: "starts with", autocomplete, suggestions.
- "The shortest or longest stored word that begins this string".
- A dictionary plus a letter-by-letter search (a grid, a wildcard) that should stop on dead prefixes.

What it gets confused with. For exact membership only, a `HashSet<string>` does the same job with less memory and no code. For a word list that never changes, sorting it and doing a {{binary-search|binary search}} for the prefix also works. And a trie indexes words from their **first** character: it does not find a pattern in the middle of a long text.

## Costs to know by heart
```fig
Insert                  O(L)
Search, StartsWith      O(L)
count under a prefix    O(L)
words under a prefix    O(L + subtree)
nodes, worst case       T
memory per node         26 links
```

L is the length of the key and T the total number of characters inserted. Each character costs one array index, so the basic operations are O(L) however many words are stored. Listing words also pays for the subtree it explores, 26 slots per node visited. With no shared prefixes every character gets its own node, hence T nodes at worst.

Memory is the price. Every node owns 26 references, about 200 bytes on a 64-bit runtime, even when it has a single child. For a large or unknown alphabet, use a `Dictionary<char, TrieNode>` per node: it pays only for the children that exist, at the cost of hashing on every step.
