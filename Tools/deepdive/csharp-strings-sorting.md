## Strings cannot be changed
A C# `string` is **immutable**: once created, its characters never change. Every call that looks like it edits a string (`+`, `ToUpper`, `Replace`, `Trim`, `Substring`) builds and returns a **new** string and leaves the original alone.

```cs
string s = "cat";
s.ToUpper();             // result thrown away
string t = s.ToUpper();  // t "CAT", s "cat"
// s[0] = 'b';           does not compile
```

The trap this sets is `s += c` inside a loop. Each `+=` copies everything built so far into a fresh string, so building n characters copies 1 + 2 + ... + n characters in total. That is O(n^2) for a job that should be O(n).

```fig
final length   characters copied
1,000          about 500 thousand
100,000        about 5 billion
```

## StringBuilder: build once, convert once
A `StringBuilder` (in `System.Text`) is a growable buffer of characters: the string version of `List<T>`. `Append` adds to the end in O(1) amortised, and one `ToString()` at the end makes the real string.

```cs
var sb = new StringBuilder();
sb.Append('a');          // a
sb.Append("bc");         // abc
sb.Append(42);           // abc42
int len = sb.Length;     // 5
char c = sb[1];          // 'b'
sb[0] = 'X';             // Xbc42
sb.Length--;             // Xbc4
string res = sb.ToString();
```

`Append` accepts chars, strings and numbers. `sb.Length--` drops the last character, which is how you undo a step in backtracking, a search that builds a candidate answer piece by piece and removes the last piece to try a different one (see {{backtracking-basic}}). `sb.Insert(0, x)` shifts everything and is O(n), so to build back to front, append and reverse at the end.

When the final length is known, a `char[]` does the same job: fill it by index and finish with `new string(arr)`.

## A char is a number
`char` holds a character code, and the codes run in order: `'a'` is 97 up to `'z'` at 122, `'A'` is 65, `'0'` is 48 up to `'9'` at 57. Subtracting two chars gives the distance between them, which turns letters and digits into array indices.

```cs
int i = 'd' - 'a';            // 3
int digit = '7' - '0';        // 7
char ch = (char)('a' + 3);    // 'd'
int oops = 'a' + 3;           // 100
string s1 = "" + 'a' + 'b';   // "ab"
string s2 = 'a' + 'b' + "";   // "195"
```

The rule: arithmetic on chars produces an `int`. Getting a letter back needs the `(char)` cast. Without it, `sb.Append('a' + 3)` appends the text 100. The last line shows the same thing: `'a' + 'b'` is 97 + 98 before any string is involved.

The standard use is a counting array, which is faster and simpler than a dictionary when the keys are letters:

```cs
int[] cnt = new int[26];
foreach (char c in "banana") {
    cnt[c - 'a']++;
}
// cnt[0] is 3 (a), cnt[1] is 1 (b),
// cnt[13] is 2 (n)
```

Reading digits into a number is the same arithmetic: for each digit `c`, `num = num * 10 + (c - '0')`.

Character tests are static methods that take the char: `char.IsDigit(c)`, `char.IsLetter(c)`, `char.IsLetterOrDigit(c)`, `char.ToLower(c)`, `char.ToUpper(c)`.

## Taking strings apart
```cs
string s = "hello world";
int n = s.Length;              // 11
char c = s[4];                 // 'o'
string a = s.Substring(6);     // "world"
string b = s.Substring(0, 5);  // "hello"
string d = s[3..8];            // "lo wo"
int at = s.IndexOf('w');       // 6
int no = s.IndexOf('z');       // -1
bool has = s.Contains("lo");   // true
string[] p = s.Split(' ');     // 2 parts
string j = string.Join("-", p);
                               // "hello-world"
int v = int.Parse("42");       // 42
string t = v.ToString();       // "42"
string z = new string('a', 3); // "aaa"
```

`Substring(start, length)`: the second argument is a **count**, not an end index. In Java and JavaScript it is an end index, so this is the bug you will write after time away. A range `s[i..j]` does take an end, which is excluded. Both make a copy, so each costs O(length).

`==` on strings compares the characters, so no `Equals` call is needed. `<` and `>` do not compile for strings. Use `string.CompareOrdinal(a, b)`, which returns a negative number, zero or a positive number.

To sort or reverse the characters, go through a `char[]` and back:

```cs
char[] cs = "listen".ToCharArray();
Array.Sort(cs);
string key = new string(cs);   // "eilnst"
Array.Reverse(cs);
string rev = new string(cs);   // "tsnlie"
```

`cs.ToString()` does not do this. It returns the type name, `System.Char[]`.

## Sorting in place
`Array.Sort(arr)` and `list.Sort()` reorder the container itself, ascending, in O(n log n). They return nothing, so there is no result to assign.

```cs
int[] a = { 5, 2, 9, 1 };
Array.Sort(a);               // 1, 2, 5, 9
Array.Reverse(a);            // 9, 5, 2, 1
var list = new List<int> { 3, 1, 2 };
list.Sort();                 // 1, 2, 3
```

These sorts are **not stable**. A stable sort keeps items that compare as equal in their original relative order. With plain ints nobody can tell the difference. With records sorted on one field it decides which of two tied records comes first.

Strings sort by culture rules by default (roughly dictionary order). For raw character-code order pass a comparer: `Array.Sort(words, StringComparer.Ordinal)`. The two differ on case: ordinal puts `Zebra` before `apple`, because `'Z'` is 90 and `'a'` is 97.

## Writing a comparison
To sort by anything else, pass a **comparison**: a function that takes two items `x` and `y` and returns an `int`. Negative means `x` goes first, positive means `y` goes first, zero means a tie. Every built-in type has a `CompareTo` that returns exactly that.

```cs
string[] w = { "pear", "fig", "apple", "kiwi" };
Array.Sort(w, (x, y) => {
    int c = x.Length.CompareTo(y.Length);
    if (c != 0) return c;
    return string.CompareOrdinal(x, y);
});
// fig, kiwi, pear, apple
```

The `(x, y) => { ... }` passed to `Array.Sort` is a **lambda**: a function written inline with no name. Its parameters go on the left of `=>` and its body on the right; when the body is a single expression the braces and `return` can be dropped, as in `(x, y) => x.CompareTo(y)`.

That is the pattern for two keys: compare by the first, and only on a tie let the second decide. For descending order swap the sides: `y.Length.CompareTo(x.Length)`. `list.Sort` takes the same lambda.

To sort and still know where each value came from, sort an array of **indices** by the values they point at:

```cs
int[] a = { 30, 10, 20 };
int[] idx = { 0, 1, 2 };
Array.Sort(idx,
    (i, j) => a[i].CompareTo(a[j]));
// idx is 1, 2, 0
```

Never write a comparison as a subtraction such as `(x, y) => x - y`. It looks equivalent and it overflows:

```fig
x =  2,000,000,000
y = -2,000,000,000

x - y should be   4,000,000,000
int wraps it to    -294,967,296

negative means "x first": wrong
```

## OrderBy: a sorted copy, and stable
LINQ is the set of query methods that work on any sequence, such as `OrderBy`, `Where`, `Select` and `Count` (`using System.Linq`). It sorts another way. `OrderBy` takes a function that picks the key, leaves the source untouched and returns a new sequence. It **is** stable. `ThenBy` adds a tie-breaker, and `OrderByDescending` reverses.

```cs
string[] w = { "pear", "fig", "apple", "kiwi" };
string[] byLen = w
    .OrderBy(x => x.Length)
    .ToArray();
// fig, pear, kiwi, apple
```

Compare with the previous result: pear and kiwi tie on length and stay in their input order, pear first.

Two traps. The result is lazy: nothing is sorted until something reads it, and it sorts again on every read, so end with `ToArray()` or `ToList()`. And calling `w.OrderBy(...)` without using the result does nothing at all.

In an interview, default to `Array.Sort` with a lambda (in place, no extra memory). Reach for `OrderBy` when ties must keep their order.

## Integer arithmetic that bites
An `int` is 32 bits and holds about plus or minus 2.1 billion. Going past either end does not throw. It wraps around silently.

```cs
int big = int.MaxValue;     // 2147483647
int w = big + 1;            // -2147483648
int a = 100000, b = 100000;
long bad = a * b;           // 1410065408
long good = (long)a * b;    // 10000000000
int q = -7 / 2;             // -3
int r = -7 % 3;             // -1
int m = ((-7 % 3) + 3) % 3; // 2
double h = 7 / 2;           // 3
double h2 = 7 / 2.0;        // 3.5
```

The multiplication is done in the type of its **operands**. The type of the variable on the left does not matter, so `a * b` overflows as an `int` before it is widened. Cast one operand first.

`/` between two ints drops the fraction, rounding toward zero. `%` takes the sign of its left side, so a remainder used as an index needs the `((x % m) + m) % m` fix.

When to switch to `long`: values up to a billion that you add or multiply, or a sum over 100,000 such values. For a midpoint write `l + (r - l) / 2`, because `l + r` can wrap even when both are valid.

## Arrays: fill, alias, copy
```cs
int[] a = new int[4];           // 0, 0, 0, 0
Array.Fill(a, -1);              // all -1
int[] alias = a;                // same array
int[] copy = (int[])a.Clone();  // new array
alias[0] = 7;                   // a[0] is 7
int first = copy[0];            // still -1
int[] part = a[1..3];           // new, 2 items
```

Assignment never copies an array, a list or a `StringBuilder`. It gives you a second name for the same object. That is also why filling a jagged array with one shared row makes every row change together: allocate each row with its own `new`.

## Costs to know by heart
```fig
s += x in a loop, n times   O(n^2)
StringBuilder, n appends    O(n)
Substring, ToCharArray      O(length)
==, CompareOrdinal          O(length)
Array.Sort, List.Sort       O(n log n)
sort n strings, length L    O(n L log n)
OrderBy + ToArray           O(n log n)
count letters with int[26]  O(n)
```

Sorting cost is counted in comparisons, and a comparison is not always O(1): two strings of length L take O(L) to compare, which is where the extra L comes from. `Array.Sort` works in place. `OrderBy` needs O(n) extra space for its copy.
