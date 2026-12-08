## Process, thread, and why bother
A **process** is a running program. The operating system gives it its own private memory and keeps it isolated: one process cannot read or damage the memory of another. A **thread** is one path of execution inside a process: a current instruction plus a **call stack** (the local variables and return addresses of the methods it is in the middle of). Every process starts with one thread and can start more.

The fact that matters: all threads of a process **share its memory**. Each thread has its own stack, so its own local variables, but every thread sees the same **heap** (all objects created with `new`) and the same static fields. {{memory-model}} draws the stack and the heap in detail.

```fig
one process
+------------------------------------+
| heap: objects, static fields       |
|        (shared by all threads)     |
|                                    |
|  thread 1          thread 2        |
|  own stack         own stack       |
|  own locals        own locals      |
+------------------------------------+
```

Candidates report being asked "thread versus process" directly. A spoken answer: "A process is a running program with its own isolated memory. A thread is a unit of execution inside a process, and threads of one process share its heap. Sharing makes threads cheap to create and lets them exchange data directly, but it is also where race conditions come from. Processes are isolated, so a crash in one does not corrupt another, but they can only talk through the operating system."

There are two separate reasons to do several things at once. **Waiting**: a thread that asks the disk or the network for something has nothing to do until the reply arrives, and other work could proceed meanwhile (this is called I/O-bound work). **Parallelism**: a machine with eight cores can do eight computations at the same instant, but only if the work is split across threads (CPU-bound work).

**Concurrency** is the general word for tasks whose lifetimes overlap; parallelism is the special case where they run at literally the same moment.

```cs
var t = new Thread(() => {
    Console.WriteLine("on another thread");
});
t.Start();   // ask for the thread to start
t.Join();    // wait here until it finishes
```

`Start` returns at once: it only asks for the new thread to begin. The lambda may run before, after or in between whatever the starting thread does next, which is why `Join` is needed when the result matters.

The operating system's scheduler may pause any thread between any two machine instructions and let another one run (a **context switch**). You do not choose when. Every bug in this topic follows from that one sentence.

## The race condition, on count++
This class looks harmless. Two threads each call `Inc` 1,000 times, and the final count is often less than 2,000.

```cs
class Counter {
    private int count;
    public void Inc() { count++; }
    public int Value => count;
}
```

`count++` is not one step. The machine does three: **load** the field into a register, **add** 1 to the register, **store** the register back to the field. A thread can be paused between any two of them. Here is one unlucky schedule, read top to bottom:

```fig
count starts at 0

thread A        thread B        count
load (gets 0)                   0
                load (gets 0)   0
add  (has 1)                    0
                add  (has 1)    0
store 1                         1
                store 1         1

two increments, count is 1
```

Both threads read 0, so both write 1, and one increment is lost. A **race condition** is any bug where the result depends on how the threads happen to interleave. This shape, read then modify then write, is the most common one. With one increment each the result can be 1 or 2. With two increments each it can be 2, 3 or 4.

A race needs three ingredients: data that is **shared**, at least one thread that **writes** it, and **no coordination**. Remove any one and the code is safe. Do not share (local variables, one copy per thread). Do not write (an object that never changes after construction is safe to read from any number of threads). Or coordinate, which is the rest of this lesson.

A class is called **thread-safe** when it behaves correctly if several threads call its methods at the same time, without the callers doing anything special.

## lock: one thread at a time
A **critical section** is a stretch of code that must not be executed by two threads at once, because it reads and writes shared data. In C# you mark one with `lock`.

```cs
class Counter {
    private readonly object gate = new();
    private int count;

    public void Inc() {
        lock (gate) { count++; }
    }

    public int Value {
        get { lock (gate) { return count; } }
    }
}
```

Every .NET object can act as a lock. `lock (gate)` means: take the lock that belongs to `gate`; if another thread holds it, stop and wait (the thread is **blocked**) until it is released. So one thread finishes its whole load, add, store before the other starts. This is **mutual exclusion**.

What `lock` compiles to, in words: call `Monitor.Enter(gate)`, run the block inside a `try`, and call `Monitor.Exit(gate)` in the `finally`. Because of the `finally`, the lock is released however the block ends: normally, by `return`, or by an exception.

```cs
bool taken = false;
try {
    Monitor.Enter(gate, ref taken);
    count++;
} finally {
    if (taken) Monitor.Exit(gate);
}
```

- A lock protects data only if **every** access takes the **same** lock. That includes reads: `Value` locks too.
- Lock on a `private readonly object` that exists only for this purpose.
- Never lock on `this`: outside code can lock on your object too, and block you.
- Never lock on a string: equal literals are one shared object program-wide.
- Never lock on `typeof(X)`, and never on an object created inside the method (each call would get its own lock, so nobody ever waits).
- Keep the block short: no I/O and no calls to unknown code while holding it.
- The lock is **reentrant**: a thread that already holds it may take it again, so a locked method can call another locked method of the same object.

One more word interviewers like: an **invariant** is a statement about the data that is true whenever nobody is in the middle of an update, such as "the dictionary and the list hold the same keys". A lock lets one thread break the invariant for a moment without any other thread seeing the broken state.

## Interlocked and visibility
For a single number there is a cheaper tool than a lock. The CPU has instructions that do load, add, store as one indivisible step. **Atomic** means exactly that: no other thread can see it half done. .NET exposes them through `Interlocked`.

```cs
private int count;

public void Inc() {
    Interlocked.Increment(ref count);
}

// Interlocked.Add(ref total, 5);
// Interlocked.Exchange(ref x, 7);
// Interlocked.CompareExchange(
//     ref x, newValue, expected);
```

`Interlocked.Increment` returns the new value. `CompareExchange` writes `newValue` only if the variable still equals `expected`, and returns what was there before. `Interlocked` covers **one variable**. As soon as two fields must change together, you need a lock.

**Visibility** is the second, less obvious problem. Even when no update is lost, a thread is not guaranteed to see another thread's write to an ordinary field promptly, or ever: when code looks single-threaded, the compiler and CPU may keep the value in a register and not re-read memory. The classic victim is a worker that loops on `while (!stop) { }` while another thread sets `stop = true`; in an optimised build the loop can spin forever.

`lock`, `Interlocked` and the `volatile` keyword all force real, up-to-date reads and writes. `volatile` fixes visibility only: `count++` on a `volatile` field still loses updates. The working rule: every read and every write of shared mutable data goes through the same lock.

## Deadlock
Give every account its own lock, and lock both accounts to move money:

```cs
void Transfer(Account from, Account to,
              int amount) {
    lock (from.Gate) {
        lock (to.Gate) {
            from.Balance -= amount;
            to.Balance += amount;
        }
    }
}
```

Thread A moves money from x to y while thread B moves money from y to x:

```fig
thread A              thread B
Transfer(x, y)        Transfer(y, x)
lock x.Gate: ok
                      lock y.Gate: ok
lock y.Gate: waits
                      lock x.Gate: waits

A holds x and wants y
B holds y and wants x
neither can ever continue
```

That is a **deadlock**: a group of threads, each waiting for a lock that another one in the group holds. Nothing throws and no CPU is used; the program just stops responding. It needs unlucky timing, so it passes tests and appears in production.

A deadlock needs all four of these at once:

- Mutual exclusion: a lock can be held by only one thread.
- Hold and wait: a thread keeps one lock while waiting for another.
- No preemption: a lock cannot be taken away from its holder.
- Circular wait: A waits for B, and B (perhaps through others) waits for A.

Break any one and deadlock is impossible. The standard fix breaks the last: **lock ordering**. Decide one global order for the locks and always take them in that order. For accounts, lower id first:

```cs
void Transfer(Account from, Account to,
              int amount) {
    var first = from.Id < to.Id ? from : to;
    var second = first == from ? to : from;
    lock (first.Gate) {
        lock (second.Gate) {
            from.Balance -= amount;
            to.Balance += amount;
        }
    }
}
```

Now A and B both ask for the lower id first. One gets it; the other waits while holding nothing, so no cycle can form. The order must be based on something that never changes, such as an id. Other fixes, one line each: use a single lock for all accounts so no thread ever holds two; never call unknown code while holding a lock; or use `Monitor.TryEnter` with a timeout and back off when it fails.

## Waiting for a condition: Wait and Pulse
**Producer-consumer** is the classic exercise. Some threads (producers) create items, others (consumers) process them, and a queue between them (the **buffer**) evens out bursts. A **bounded** buffer has a maximum size, so producers that are faster than consumers are made to wait instead of filling memory. Two kinds of waiting: a consumer must wait while the queue is empty, and a producer must wait while it is full.

A lock alone cannot express that. A consumer that finds the queue empty has to wait, but it must **let go of the lock** while it waits, or no producer could get in to add an item. `Monitor.Wait` does exactly this.

- `Monitor.Wait(gate)`: release the lock, sleep until pulsed, take the lock again, return.
- `Monitor.Pulse(gate)`: wake one thread that is waiting on `gate`.
- `Monitor.PulseAll(gate)`: wake all of them.
- All three may only be called while holding the lock on `gate`.
- A pulse is not remembered: if nobody is waiting, it does nothing.

```cs
public T Dequeue() {
    lock (gate) {
        while (q.Count == 0) {
            Monitor.Wait(gate);
        }
        T item = q.Dequeue();
        Monitor.PulseAll(gate);
        return item;
    }
}
```

`Enqueue` is the mirror image: wait `while (q.Count == cap)`, add, `PulseAll`. The lesson's template is the full class.

Why the wait sits in a `while` and not an `if`: being woken means "something changed, look again". It does not mean "your condition is true now". A woken thread must first get the lock back, and another thread can get in before it. Here is the same code with `if`, one producer P and two consumers C1 and C2:

```fig
queue is empty; code uses "if"

C1: lock, sees empty, Wait
P:  lock, add item, PulseAll, unlock
C2: lock, sees 1 item, takes it,
    unlock
C1: wakes, gets the lock back,
    does not re-check,
    q.Dequeue() on an empty queue:
    InvalidOperationException
```

With `while`, C1 re-checks, sees the queue is empty again, and goes back to waiting.

Why `PulseAll` and not `Pulse`: producers and consumers wait on the same object. `Pulse` wakes one waiter, and it may be the wrong kind, for example a second consumer when only a producer could do anything. That thread re-checks and waits again, and the thread that could have run is never woken. With two producers, two consumers and a capacity of 1 this can leave all four asleep. `PulseAll` wakes everyone; those that cannot proceed go back to waiting.

## Ready-made tools, mutex and semaphore
Interviewers ask for the hand-written queue because it shows you understand waiting. In real code you would then name the library type. One line each:

- `BlockingCollection<T>`: a ready-made blocking queue. `Add` blocks when full, `Take` when empty.
- `SemaphoreSlim`: a count of permits. `Wait` takes one (blocking at zero), `Release` returns one.
- `Channel<T>`: an async queue. Its writer's `WriteAsync` and its reader's `ReadAsync` are awaited, so waiting blocks no thread (`async` and `await` are explained under Task, async and await below).
- `ConcurrentQueue<T>`: thread-safe but never waits. `TryDequeue` returns false when empty.

"Mutex versus semaphore" is another reported question. A **mutex** (mutual exclusion lock) admits one thread at a time and has an **owner**: the thread that took it is the one that must release it. C#'s `lock` is a mutex in this sense; the `Mutex` class is a heavier one that can also be shared between processes. A **semaphore** holds N permits and has **no owner**: up to N threads may be inside, and any thread may release a permit.

```cs
var slots = new SemaphoreSlim(3);

void Download(string url) {
    slots.Wait();           // take a permit
    try {
        Fetch(url);         // at most 3 here
    } finally {
        slots.Release();    // give it back
    }
}
```

A spoken answer: "A mutex lets one thread in and is released by its owner. A semaphore counts permits: it lets up to N in and has no owner, so it is the tool for limiting concurrency, such as at most three downloads at once."

## Thread-safe collections and check-then-act
`Dictionary`, `List` and `Queue` are **not** thread-safe. Two threads writing at once can lose items, throw, or corrupt the structure. Either guard them with a lock, or use the types in `System.Collections.Concurrent`: `ConcurrentDictionary<K, V>` and `ConcurrentQueue<T>`.

Their promise is narrow: **each single call is atomic**. A sequence of calls is not.

```cs
// stock is a ConcurrentDictionary<string, int>
// WRONG: three calls with gaps between them
if (!stock.ContainsKey(sku)) {
    stock[sku] = 1;
} else {
    stock[sku] = stock[sku] + 1;
}
```

```fig
stock["A1"] is 5

thread A           thread B
reads 5
                   reads 5
writes 6
                   writes 6

two units added, stock says 6
```

This is **check-then-act**: you decide based on a value that may be out of date by the time you act. It is the `count++` bug again, with method calls in place of machine instructions. The fix is one call that does the whole thing:

```cs
stock.AddOrUpdate(sku, 1, (k, old) => old + 1);
string name = names.GetOrAdd(id, k => Load(k));
bool first = seen.TryAdd(id, true);
```

- `AddOrUpdate(key, addValue, update)`: store `addValue` if the key is missing, otherwise store `update(key, old)`.
- `GetOrAdd(key, factory)`: return the stored value. If the key is missing, first call the function `factory(key)` and store its result. Every caller gets the same stored value.
- `TryAdd(key, value)`: add only if missing; the return value says whether this caller was the one that added.
- `TryRemove(key, out value)` and `TryGetValue(key, out value)`.

Under a race the function passed to `GetOrAdd` or `AddOrUpdate` may run more than once (only one result is kept), so it must not have side effects: it should only compute a value and change nothing else. And when one operation spans **two** structures, no concurrent collection can help: use a plain `Dictionary` and one lock.

## Making a cache thread-safe
Candidates report this follow-up: "how would you make your LRU cache thread-safe?" An LRU (least recently used) cache, built step by step in {{caches}}, evicts the entry that was used longest ago. It is a dictionary for fast lookup plus a linked list kept in order of use. Its invariant: the dictionary and the list always describe the same set of entries.

The answer to give first: one private lock object, and every public method takes it around its whole body.

```cs
public bool TryGet(K key, out V value) {
    lock (gate) {
        // look up, move the entry to the front
    }
}

public void Put(K key, V value) {
    lock (gate) {
        // add or update, evict if over capacity
    }
}
```

Why not a reader-writer lock (`ReaderWriterLockSlim` lets many readers in together, or one writer alone)? It pays off only when reads change nothing. In an LRU cache a read **moves the entry to the front of the list**, so every operation is a write. Two "readers" relinking the list at the same time would corrupt it.

Why not `ConcurrentDictionary`? It would make the dictionary safe, but not the list, and not the pair of them together. The invariant spans both, so both must be guarded by one lock.

If the interviewer pushes ("that single lock is a bottleneck"), offer **lock striping**: split the cache into several independent smaller caches, each with its own lock, and pick one by the key's hash code, the number a dictionary computes from a key ({{hash-tables}}). Threads working on different stripes no longer wait for each other. The cost is that "least recently used" is now tracked per stripe, not globally. Say it as a follow-up; do not start with it.

## Task, async and await
`async` solves the waiting problem, not the parallelism problem. A thread that calls a blocking network method sits idle until the reply arrives, still occupying its stack memory. A server with a thousand slow requests in flight would need a thousand idle threads. Async code lets the thread go and do other work during the wait.

A `Task` is an object that stands for an operation that will finish later. A `Task<T>` will also produce a `T`.

```cs
async Task<int> LengthAsync(string url) {
    string html = await http.GetStringAsync(url);
    return html.Length;
}
```

What `await` does: if the task is already finished, carry on. If not, the method **returns to its caller** right there, handing back a `Task` that is not finished yet, and the thread is free. When the awaited operation completes, the rest of the method runs, possibly on a different thread. `await` does not create a thread and does not block one.

```cs
async Task WorkAsync() {
    Console.Write("A");
    await Task.Delay(1000);
    Console.Write("B");
}

// inside another async method:
Task t = WorkAsync();
Console.Write("C");
await t;
Console.Write("D");
// prints ACBD
```

`WorkAsync` runs on the caller's thread up to its first `await` of an unfinished task, so A prints first. Then control returns to the caller, which prints C. The caller awaits `t`; a second later B prints, `t` completes, and D prints.

- `task.Result` and `task.Wait()` **block** the calling thread until the task is done. That wastes the thread async was meant to free. On a UI thread (the one thread a desktop or phone app uses to draw the screen and handle input) it can deadlock: the rest of the method is queued to run on the UI thread, which is stuck in `.Result`.
- To run several operations at once, start them all, then `await Task.WhenAll(...)`.
- For CPU-heavy work, `Task.Run(() => Compute())` runs it on a pool thread (one of a set of ready worker threads, described in the next section) and gives you a task to await.
- `await` is not allowed inside a `lock` block. Use `SemaphoreSlim(1, 1)` with `await WaitAsync()` and `Release()` in a `finally`.

```cs
Task<int> a = LengthAsync(url1);
Task<int> b = LengthAsync(url2);
int[] sizes = await Task.WhenAll(a, b);
```

Both downloads are in flight together, so the total time is about that of the slower one. Writing `await LengthAsync(url1)` and then `await LengthAsync(url2)` would run them one after the other.

How async differs from threads, as a spoken answer: "Threads let code run at the same instant on several cores, which helps CPU-bound work. Async is about not holding a thread while waiting on I/O, so a few threads can serve thousands of overlapping requests. Async code still needs the same care with shared data, because after an `await` the method may resume on another thread."

## Thread pool, starvation, livelock
The **thread pool** in two sentences: creating a thread is expensive, so .NET keeps a set of ready worker threads and a queue of work items for them. `Task.Run` work runs on pool threads, and so does the code that resumes after an `await` in server and console programs; you hand over work and never create or destroy the threads yourself.

The remaining vocabulary, each in plain words:

- **Starvation**: a thread never gets what it needs because others keep getting in first.
- **Thread-pool starvation**: every pool thread is blocked (often in `.Result`), so queued work cannot run.
- **Livelock**: threads are running, not blocked, but keep reacting to each other and make no progress.
- **Contention**: threads queueing for the same lock. It limits how much extra threads help.

```fig
            threads are    progress
deadlock    blocked        none, ever
livelock    running        none
starvation  mostly fine    some get none
```

A picture for livelock: two people meet in a corridor, both step to the same side, both step back, and repeat. Each is active and polite, and neither gets past. In code it shows up when two threads both detect a conflict, both back off, and both retry at the same moment.

## Answering follow-ups out loud
When an interviewer says "now make it thread-safe" or "what happens with two callers at once?", they want a structured answer before any code. Four sentences cover it:

- Shared data: which fields more than one thread can touch.
- Invariant: what must always be true about those fields.
- Lock: which single lock guards them, and that every read and write takes it.
- Blocking: what can wait while holding that lock, and whether a deadlock is possible.

For the LRU cache that sounds like: "The shared data is the dictionary and the list. The invariant is that they hold the same entries, in a valid order. I guard both with one private lock that every public method takes, including `Get`, because `Get` reorders the list. Nothing waits or calls out while holding it, and there is only one lock, so it cannot deadlock."

```fig
they ask           you reach for
safe counter       Interlocked
safe cache         one lock, all methods
producer-consumer  bounded queue: lock,
                   Wait in a while,
                   PulseAll
at most N at once  SemaphoreSlim(N)
can it deadlock?   count the locks,
                   fix their order
many I/O calls     async, Task.WhenAll
```

If you are asked to go further ("can it be faster?"), say what you would measure first, then name the next step: `Interlocked` for a lone counter, lock striping for a hot cache, a library type such as `BlockingCollection<T>` in place of hand-written waiting. Naming the simple correct version first and the optimisation second is what reads as senior.
