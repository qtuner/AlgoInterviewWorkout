namespace AlgoReps.Core;

/// The scratchpad: a loose editor for trying C# that compiles and runs, with starter snippets
/// for the collections and arrays an interview leans on. Each snippet is a complete program.
public static class Scratch
{
    public const string Starter = """
        // Scratchpad: try anything here, then press F5 to compile and run it.
        // Top-level statements work as written; System, System.Linq, System.Text and
        // System.Collections.Generic are already imported. Pick a snippet above to start from.

        int[] nums = [5, 3, 8, 1];
        Array.Sort(nums);
        Console.WriteLine(string.Join(", ", nums));

        """;

    public static readonly IReadOnlyList<(string Title, string Code)> Snippets =
    [
        ("Arrays", """
            // Arrays: fixed length, fast index. Sort, search, copy, reverse.
            int[] a = [5, 3, 8, 1, 9, 2];
            Console.WriteLine($"length {a.Length}, first {a[0]}, last {a[^1]}");

            Array.Sort(a);                                  // in place, O(n log n)
            Console.WriteLine(string.Join(" ", a));
            Console.WriteLine($"index of 8: {Array.BinarySearch(a, 8)}");   // sorted only
            Array.Reverse(a);
            Console.WriteLine(string.Join(" ", a));

            int[] copy = a[1..4];                           // range: elements 1, 2, 3
            Console.WriteLine(string.Join(" ", copy));

            var counts = new int[26];                       // a counting array for letters
            foreach (var ch in "banana") counts[ch - 'a']++;
            Console.WriteLine($"a appears {counts['a' - 'a']} times");

            int[,] grid = new int[3, 4];                    // 2D array, rows x columns
            grid[1, 2] = 7;
            Console.WriteLine($"rows {grid.GetLength(0)}, cols {grid.GetLength(1)}, grid[1,2] = {grid[1, 2]}");

            int[][] jagged = [[1, 2], [3], [4, 5, 6]];      // array of arrays
            Console.WriteLine($"jagged[2][1] = {jagged[2][1]}");

            """),
        ("List<T>", """
            // List<T>: a growable array. Add is O(1) amortised, Insert/RemoveAt in the middle is O(n).
            var list = new List<int> { 3, 1, 4, 1, 5 };
            list.Add(9);
            list.Insert(0, 2);
            list.Remove(1);                                 // first match only
            list.RemoveAt(list.Count - 1);
            Console.WriteLine(string.Join(" ", list));

            list.Sort();
            Console.WriteLine(string.Join(" ", list));
            Console.WriteLine($"contains 4: {list.Contains(4)}, index of 4: {list.IndexOf(4)}");

            list.Sort((x, y) => y.CompareTo(x));            // descending with a comparison
            Console.WriteLine(string.Join(" ", list));

            var words = new List<string> { "pear", "fig", "banana" };
            words.Sort((x, y) => x.Length.CompareTo(y.Length));   // by length
            Console.WriteLine(string.Join(" ", words));

            int[] asArray = list.ToArray();
            var fromArray = new List<int>(asArray);
            Console.WriteLine($"{asArray.Length} items copied, capacity {fromArray.Capacity}");

            """),
        ("Dictionary", """
            // Dictionary<K,V>: O(1) average lookup. Count, group, memoise.
            var freq = new Dictionary<char, int>();
            foreach (var ch in "mississippi")
                freq[ch] = freq.GetValueOrDefault(ch) + 1;  // no KeyNotFound on a new key
            foreach (var (ch, n) in freq) Console.WriteLine($"{ch}: {n}");

            if (freq.TryGetValue('s', out var s)) Console.WriteLine($"s appears {s} times");
            Console.WriteLine($"has z: {freq.ContainsKey('z')}");
            freq.Remove('m');

            var groups = new Dictionary<string, List<string>>();
            foreach (var w in new[] { "eat", "tea", "tan", "ate", "nat", "bat" })
            {
                var key = string.Concat(w.OrderBy(c => c));     // sorted letters as the key
                if (!groups.TryGetValue(key, out var g)) groups[key] = g = [];
                g.Add(w);
            }
            foreach (var (key, g) in groups) Console.WriteLine($"{key}: {string.Join(" ", g)}");

            // Keys ordered by value, highest first.
            foreach (var (ch, n) in freq.OrderByDescending(kv => kv.Value).ThenBy(kv => kv.Key))
                Console.WriteLine($"{ch} {n}");

            """),
        ("HashSet", """
            // HashSet<T>: membership in O(1) average; no duplicates, no order.
            var seen = new HashSet<int>();
            foreach (var x in new[] { 1, 2, 3, 2, 1, 4 })
                if (!seen.Add(x)) Console.WriteLine($"{x} is a duplicate");    // Add returns false if present
            Console.WriteLine($"{seen.Count} distinct: {string.Join(" ", seen)}");

            var a = new HashSet<int> { 1, 2, 3, 4 };
            var b = new HashSet<int> { 3, 4, 5 };
            var both = new HashSet<int>(a); both.IntersectWith(b);
            var either = new HashSet<int>(a); either.UnionWith(b);
            var onlyA = new HashSet<int>(a); onlyA.ExceptWith(b);
            Console.WriteLine($"both {string.Join(" ", both)} | either {string.Join(" ", either)} | only a {string.Join(" ", onlyA)}");

            // Longest run of consecutive ints: start counting only at a run's first number.
            int[] nums = [100, 4, 200, 1, 3, 2];
            var set = new HashSet<int>(nums);
            int best = 0;
            foreach (var x in set)
            {
                if (set.Contains(x - 1)) continue;
                int y = x;
                while (set.Contains(y + 1)) y++;
                best = Math.Max(best, y - x + 1);
            }
            Console.WriteLine($"longest run {best}");

            """),
        ("Stack and Queue", """
            // Stack<T> (last in, first out) and Queue<T> (first in, first out).
            var stack = new Stack<char>();
            foreach (var ch in "([]{})")
            {
                if ("([{".Contains(ch)) stack.Push(ch);
                else
                {
                    var open = stack.Count > 0 ? stack.Pop() : '?';
                    Console.WriteLine($"{open} closed by {ch}");
                }
            }
            Console.WriteLine($"balanced: {stack.Count == 0}");

            var queue = new Queue<string>();
            queue.Enqueue("first"); queue.Enqueue("second"); queue.Enqueue("third");
            Console.WriteLine($"peek {queue.Peek()}, count {queue.Count}");
            while (queue.Count > 0) Console.WriteLine(queue.Dequeue());

            // BFS over a small graph with a queue and a visited set.
            var edges = new Dictionary<int, int[]> { [0] = [1, 2], [1] = [3], [2] = [3], [3] = [] };
            var visited = new HashSet<int> { 0 };
            var next = new Queue<int>([0]);
            while (next.Count > 0)
            {
                var node = next.Dequeue();
                Console.WriteLine($"visit {node}");
                foreach (var n in edges[node]) if (visited.Add(n)) next.Enqueue(n);
            }

            // PriorityQueue<TElement, TPriority>: smallest priority out first.
            var pq = new PriorityQueue<string, int>();
            pq.Enqueue("medium", 5); pq.Enqueue("urgent", 1); pq.Enqueue("later", 9);
            while (pq.Count > 0) Console.WriteLine(pq.Dequeue());

            """),
        ("Strings", """
            // Strings are immutable: build with StringBuilder, or work on a char array.
            var s = "Hello, World";
            Console.WriteLine($"{s.Length} chars, upper {s.ToUpper()}, index of W {s.IndexOf('W')}");
            Console.WriteLine(s.Substring(7));             // from index 7
            Console.WriteLine(s[0..5]);                     // range
            Console.WriteLine(string.Join("|", s.Split(", ")));

            var chars = s.ToCharArray();
            Array.Reverse(chars);
            Console.WriteLine(new string(chars));

            var sb = new System.Text.StringBuilder();
            for (int i = 0; i < 5; i++) sb.Append(i).Append(' ');
            sb.Length--;                                    // drop the last space
            Console.WriteLine(sb.ToString());

            // Is it a palindrome, ignoring punctuation and case? Two pointers.
            var text = "A man, a plan, a canal: Panama";
            int lo = 0, hi = text.Length - 1;
            bool palindrome = true;
            while (lo < hi)
            {
                if (!char.IsLetterOrDigit(text[lo])) { lo++; continue; }
                if (!char.IsLetterOrDigit(text[hi])) { hi--; continue; }
                if (char.ToLower(text[lo]) != char.ToLower(text[hi])) { palindrome = false; break; }
                lo++; hi--;
            }
            Console.WriteLine($"palindrome: {palindrome}");
            Console.WriteLine($"'a' is {(int)'a'}, 'a' + 1 is {(char)('a' + 1)}, digit 7 is {'7' - '0'}");

            """),
        ("LINQ and sorting", """
            // LINQ reads well in an interview, but say its cost: each of these is O(n) or O(n log n).
            int[] nums = [5, 3, 8, 1, 9, 2, 8];
            Console.WriteLine($"sum {nums.Sum()}, max {nums.Max()}, avg {nums.Average():0.0}");
            Console.WriteLine(string.Join(" ", nums.Where(x => x % 2 == 0)));
            Console.WriteLine(string.Join(" ", nums.Select(x => x * x)));
            Console.WriteLine(string.Join(" ", nums.OrderBy(x => x).Distinct()));
            Console.WriteLine(string.Join(" ", nums.OrderByDescending(x => x).Take(3)));
            Console.WriteLine($"any > 8: {nums.Any(x => x > 8)}, all > 0: {nums.All(x => x > 0)}");
            Console.WriteLine($"first even: {nums.First(x => x % 2 == 0)}, count of 8: {nums.Count(x => x == 8)}");

            var people = new[] { ("Ana", 31), ("Bo", 25), ("Cy", 31), ("Di", 19) };
            foreach (var (name, age) in people.OrderBy(p => p.Item2).ThenBy(p => p.Item1))
                Console.WriteLine($"{name} {age}");
            foreach (var g in people.GroupBy(p => p.Item2))
                Console.WriteLine($"age {g.Key}: {string.Join(" ", g.Select(p => p.Item1))}");

            // Sorting with a custom comparison: intervals by start.
            List<int[]> intervals = [[5, 8], [1, 3], [2, 6]];
            intervals.Sort((x, y) => x[0].CompareTo(y[0]));
            Console.WriteLine(string.Join(" ", intervals.Select(i => $"[{i[0]},{i[1]}]")));

            """),
        ("Methods and recursion", """
            // Write a method, call it from the top, print the results. Local functions work too.
            Console.WriteLine(Fib(10));
            Console.WriteLine(string.Join(" ", TwoSum([2, 7, 11, 15], 9)));
            Console.WriteLine(Reverse("stressed"));

            int Fib(int n)
            {
                var memo = new Dictionary<int, int>();
                int Go(int k) => k < 2 ? k : memo.TryGetValue(k, out var v) ? v : memo[k] = Go(k - 1) + Go(k - 2);
                return Go(n);
            }

            int[] TwoSum(int[] nums, int target)
            {
                var seen = new Dictionary<int, int>();                  // value -> index
                for (int i = 0; i < nums.Length; i++)
                {
                    if (seen.TryGetValue(target - nums[i], out var j)) return [j, i];
                    seen[nums[i]] = i;
                }
                return [];
            }

            string Reverse(string s) => s.Length <= 1 ? s : Reverse(s[1..]) + s[0];

            """),
    ];
}
