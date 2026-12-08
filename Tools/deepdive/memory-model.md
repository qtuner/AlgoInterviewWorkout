## Two places data lives: stack and heap
When a C# program runs, its data sits in two areas of memory. Knowing which one holds what explains nearly every "why did my list change?" bug.

The **stack** holds one **frame** for every method call that is in progress. A frame is a small block containing that call's parameters and local variables. Calling a method puts a new frame on top; returning removes it, and its variables are gone. The stack is fast, automatic and small: typically about 1 MB.

The **heap** is a large pool for **objects**: everything created with `new` (arrays, lists, dictionaries, instances of your classes) and every string. An object stays on the heap for as long as something still refers to it, which can be long after the method that created it has returned.

```cs
void Demo() {
    int count = 3;
    int[] nums = { 10, 20, 30 };
}
```

```fig
stack frame of Demo     heap
+---------------+
| count = 3     |
| nums  = ref --+---->  [10, 20, 30]
+---------------+
```

`count` holds the number 3 itself. `nums` does not hold the array. It holds a **reference**: the address of the array object on the heap, drawn as an arrow. That difference is the whole topic.

Asked "stack versus heap?", say: the stack holds the parameters and local variables of the calls in progress and is cleaned up automatically when a call returns; the heap holds objects, which live until nothing refers to them any more.

## Value types and reference types
Every C# type is one of two kinds, and the kind decides what a variable of that type holds.

- **Value types**: the variable holds the data itself. `int`, `long`, `double`, `bool`, `char`, every `enum`, every `struct`, and tuples such as `(int r, int c)`.
- **Reference types**: the variable holds a reference to an object on the heap, or `null`, meaning no object. Every `class`, every array (`int[]` too, although its elements are value types), `string`, `List<T>`, `Dictionary<K, V>`.

A quick test: declared with `class`, or an array, or a string? Reference type. Declared with `struct`, or a built-in number, `bool` or `char`? Value type.

A value is stored wherever its variable is. A local `int` is in the stack frame. An `int` field of an object is inside that object, on the heap. The ints of an `int[]` are inside the array object, on the heap. So "value types live on the stack" is only half true.

The sentence to say when asked for the difference: a value-type variable holds its data directly and assignment copies the data; a reference-type variable holds a reference to an object on the heap, so assignment copies the reference and both variables see the same object.

## What assignment copies
Assignment always copies **what is in the variable**. That one rule covers everything. For a value type the variable contains the data, so the data is copied and the two variables are independent. For a reference type the variable contains a reference, so the reference is copied and both variables now point at the **same object**. A second name for the same object is called an **alias**.

```cs
int a = 5;
int b = a;         // copies the number
b++;               // a is still 5

int[] p = { 5 };
int[] q = p;       // copies the reference
q[0]++;            // p[0] is now 6
```

```fig
a = 5     b = 6

p ---+
     +--->  [6]     one array, two names
q ---+
```

Two different actions get confused. **Changing the object** (`q[0] = 9`, `list.Add(x)`, `node.val = 1`) is seen through every alias, because there is only one object. **Re-pointing a variable** (`q = new int[1]`) changes that one variable only; `p` still points at the old array.

```cs
var x = new List<int> { 1, 2 };
var y = x;
y.Add(3);                // x.Count is 3
y = new List<int>();     // x.Count is still 3
```

## What a method call copies
Passing an argument is an assignment to the parameter, so the same rule applies. By default C# passes arguments **by value**: the parameter receives a copy of what the caller's variable holds. For a reference type that is a copy of the reference, so the method works on the caller's object.

```cs
void Change(int[] arr, int n) {
    arr[0] = 99;        // the caller sees this
    n = 99;             // the caller does not
    arr = new int[3];   // nor this
    arr[1] = 7;         // goes to the new array
}

int[] data = { 1, 2, 3 };
int k = 5;
Change(data, k);
// data is [99, 2, 3] and k is 5
```

Three consequences worth saying aloud in an interview. A method **can** change the contents of an array or list it was given: `Array.Sort(a)` inside your method reorders the caller's array, a side effect you should mention or avoid by copying first. A method **cannot** make the caller's variable point somewhere else. And a method can never change a caller's `int`, `bool` or struct.

## ref and out: passing the variable itself
Sometimes you do want a method to change the caller's variable. `ref` passes the **variable itself** instead of a copy of its contents: the parameter becomes another name for the caller's variable. Both the declaration and the call must say `ref`.

```cs
void Swap(ref int a, ref int b) {
    int t = a;
    a = b;
    b = t;
}

int x = 1, y = 2;
Swap(ref x, ref y);     // x is 2, y is 1
```

`out` is the same mechanism with rules that suit an extra return value: the caller's variable does not have to be assigned beforehand, and the method **must** assign it before it returns. It is the pattern behind every `Try...` method.

```cs
if (int.TryParse("42", out int n)) {
    // n is 42 here
}
if (dict.TryGetValue(key, out var val)) {
    // val is the stored value
}
```

Asked for the difference: with `ref` the caller passes an existing value that the method may read and replace; with `out` the method must produce the value and may not read it first.

You rarely need `ref` in interview code. To change what is inside an object, the plain reference is enough. To swap two array elements, the tuple form needs no helper: `(a[i], a[j]) = (a[j], a[i]);`.

## Aliasing bugs you will actually write
**Bug 1: the same list stored many times.** Code that collects many answers often keeps one working list and adds it to the results:

```cs
var res = new List<List<int>>();
var cur = new List<int>();
foreach (int x in new[] { 1, 2, 3 }) {
    cur.Add(x);
    res.Add(cur);        // stores a reference
}
// wanted: [1]  [1,2]  [1,2,3]
// got:    [1,2,3]  [1,2,3]  [1,2,3]
```

`res` holds three references to **one** list, so every entry shows that list's final contents. The fix is to store a **snapshot**, a copy made at that moment: `res.Add(new List<int>(cur));`. Backtracking solutions (searches that build each candidate answer in one working list, adding and removing items as they go; see {{backtracking-basic}}) hit this constantly with `res.Add(path)`.

**Bug 2: one row shared by every row of a grid.**

```cs
var row = new int[3];
var grid = new int[2][];
grid[0] = row;
grid[1] = row;           // the same array again
grid[0][0] = 7;          // grid[1][0] is 7 too
```

```fig
grid --->  [ ref , ref ]
              |     |
              +--+--+
                 v
             [7, 0, 0]
```

The fix is `new int[cols]` inside the loop, once per row. The same trap hides in `Array.Fill(g, new List<int>())` and in `Enumerable.Repeat(new int[3], n)`: the `new` runs once, and every slot receives the same reference.

**Bug 3: a copy that is not deep enough.** `Clone()`, `ToArray()`, `ToList()` and `new List<T>(other)` make a **shallow copy**: a new outer container whose items are copied by the usual rule. For an `int[]` that is a complete copy. For an `int[][]` or a `List<List<int>>` the items are references, so the new outer container still shares every inner row. A **deep copy** copies the inner rows as well:

```cs
var deep = new int[g.Length][];
for (int r = 0; r < g.Length; r++) {
    deep[r] = (int[])g[r].Clone();
}
```

## Strings: references that act like values
`string` is a reference type: a string variable holds a reference to an object on the heap, and assigning it copies only the reference. But a string is **immutable**: once created, its characters never change. `s[0] = 'x'` does not compile, and methods such as `ToUpper`, `Replace`, `Trim` and `Substring` return a **new** string and leave the original alone.

```cs
string a = "hi";
string b = a;       // same object, for now
b += "!";           // builds a NEW string for b
a.ToUpper();        // result thrown away
// a is "hi" and b is "hi!"
```

Because nobody can change a string, sharing one is harmless, and strings never cause aliasing bugs. The price is that every "change" allocates a new string, which is why building text in a loop needs `StringBuilder`. The common slip is forgetting to keep the result: write `s = s.Trim();`, not `s.Trim();`.

`==` on strings compares the characters, not the references, so `a == b` does what you expect.

## struct versus class
A `class` is a reference type and a `struct` is a value type. The fields can look identical; the copying does not.

```cs
struct PointS { public int X, Y; }
class PointC { public int X, Y; }

var s1 = new PointS { X = 1 };
var s2 = s1;        // copies both fields
s2.X = 9;           // s1.X is still 1

var c1 = new PointC { X = 1 };
var c2 = c1;        // copies the reference
c2.X = 9;           // c1.X is 9
```

The struct trap is changing a copy without noticing. Reading `list[0]` from a `List<T>` of structs hands you a **copy**, so `var p = list[0]; p.X = 5;` changes only `p`; the list is unchanged until you write it back with `list[0] = p;`. (Writing `list[0].X = 5` directly is a compile error for exactly this reason.) An **array** element is different: `arr[0].X = 5` changes the element in place. Tuples are structs, so all of this applies to `(int x, int y)` as well.

The interview answer to "struct or class?": use a class by default. A struct suits small, simple values (a point, a pair of indices) that are cheap to copy and have no identity of their own, and it is best made immutable. A struct cannot inherit from another struct or class, a struct variable can never be `null`, and an array of structs stores the values side by side in one block instead of as references to separate objects.

## null and default values
`null` is the value of a reference variable that points at no object. Using a member through it (`.Length`, `.Count`, `[0]`, any method call) throws `NullReferenceException`, the most common runtime error in C#.

What makes null easy to hit is **default values**. The fields of a new object and the elements of a new array are filled in automatically: numbers get 0, `bool` gets `false`, a struct gets all of its fields defaulted, and **every reference type gets null**. That includes `string` (null, not an empty string), arrays and lists.

```cs
var counts = new int[3];       // [0, 0, 0]
var names = new string[2];     // [null, null]
var g = new List<int>[3];      // three nulls
var grid = new int[2][];       // two null rows

g[0].Add(1);                   // throws
int len = names[0].Length;     // throws
```

`new List<int>[3]` creates an array that can hold three lists. It creates no lists. You still need the loop: `for (int i = 0; i < 3; i++) g[i] = new List<int>();`. Jagged arrays are the same: each row has to be created.

Local variables are the exception: they get no default at all, and the compiler refuses to let you read a local before you have assigned it.

The tools for null: `x == null` to test; `x?.Count` to get null instead of an exception when `x` is null; `x ?? y` to use `y` when `x` is null. Together: `int n = list?.Count ?? 0;`.

## Equality: same object or same contents
"Are these equal?" has two meanings. **Reference equality**: the two variables point at the same object. **Value equality**: the contents match. Which one `==` gives you depends on the type.

```fig
type             == is true for
int, char, bool  equal values
string           equal characters
tuple (1, 2)     equal items
record           equal property values
your own class   the same object only
array, List<T>   the same object only
```

```cs
int[] a = { 1, 2 };
int[] b = { 1, 2 };
bool r1 = a == b;               // false
bool r2 = a.Equals(b);          // false
bool r3 = a.SequenceEqual(b);   // true

var t1 = (1, 2);
var t2 = (1, 2);
bool r4 = t1 == t2;             // true
```

This decides what works as a key. `HashSet<T>` and `Dictionary<K, V>` find keys with the key type's `Equals` and `GetHashCode` methods. For ints, strings, tuples and records those look at the contents, so a second `(2, 3)` finds the first one. For arrays and lists they look at the identity of the object: a `HashSet<int[]>` treats two arrays with equal contents as two different keys, and `Contains(new[] { 2, 3 })` is always false.

So a visited set of cells is a `HashSet<(int, int)>`, and a key built from an array's contents is a string made with `string.Join(",", arr)`.

A `record` is a type for which the compiler writes content-based `Equals`, `GetHashCode` and `==` for you: after `record Point(int X, int Y);`, the test `new Point(1, 2) == new Point(1, 2)` is true. With a plain `class Point` it is false unless you override `Equals` and `GetHashCode` yourself. A plain `struct` sits in between: its built-in `Equals` compares the fields, but `==` does not compile until you write the operator.

## Boxing and garbage collection
**Boxing** happens when a value type is stored in a variable of type `object` (or of an interface type). The runtime allocates a small object on the heap, copies the value into it, and the variable holds a reference to that box. Casting back with `(int)o` copies the value out again (unboxing). Boxing costs an allocation each time and it changes what `==` means: two boxes holding 5 are two different objects. Generic collections such as `List<int>` store the values directly and never box.

```cs
object o1 = 5;               // boxes
object o2 = 5;               // a second box
bool same = o1 == o2;        // false
bool eq = o1.Equals(o2);     // true
int n = (int)o1;             // unboxes: 5
```

**Garbage collection (GC).** You never free memory in C#. From time to time the garbage collector finds every object that is still **reachable** and reclaims all the others. Reachable means you can get to the object by following references from a **root**: a local variable or parameter of a method that is still running, or a static field. An object that no chain of references leads to is **unreachable**, and its memory can be reused.

```cs
var a = new int[1000];    // array 1
a = new int[10];          // array 1 is now
                          // unreachable
```

Two facts worth saying. The collector follows reachability and does not count references, so two objects that point at each other but are reachable from no root are both collected: cycles are not a problem. And a "memory leak" in C# means objects that are still reachable although nobody needs them, typically held by a static list or cache that only ever grows.

## Deep recursion, the stack and threads
Every call in progress occupies a stack frame, so a recursive method that is 100,000 levels deep has 100,000 frames alive at once. The stack is small, so deep recursion runs out of it. The runtime then throws `StackOverflowException`, which cannot be caught: the process ends.

How deep is safe depends on the size of the frames. A few thousand levels is fine; hundreds of thousands is not. That matters when the depth follows the input: a linked list (a chain of nodes, each holding a reference to the next; see {{linked-list}}) of 100,000 nodes handled recursively, a depth-first search (DFS; see {{dfs-tree}}) on a tree that is one long chain, a flood fill (spreading from one grid cell to every cell connected to it; see {{bfs-matrix}}) over a grid of a million cells.

The fix is to move the pending work from the call stack to the heap: a loop with your own `Stack<T>` or `Queue<T>`, which can grow as far as memory allows.

The sentence for the interview: "The recursion depth is O(n) in the worst case, so for very large inputs I would switch to an explicit stack."

One last piece of vocabulary. Each **thread** (an independent line of execution inside the program; several can run at once) has its own stack, so every thread has its own local variables, but all the threads of a process share one heap. Two threads holding references to the same object can both change it, and that sharing is where threading bugs come from. The {{concurrency}} lesson continues from there.
