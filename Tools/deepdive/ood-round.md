## What this round is
In an object-oriented design round you are given a small real-world system in one sentence, such as "design a parking lot", and about 45 minutes. You are expected to produce a handful of classes, say what each one is responsible for, and write working C# for the main scenario. It is also called **low-level design** (LLD). Candidates report it in most senior loops, sometimes with code the interviewer runs, and usually with a follow-up question at the end.

It is easy to confuse with a **system design** round, which is a different skill. System design is about services, databases and scale, drawn as boxes, with no code. Here everything lives in the memory of one program, and a `Dictionary` stands in for the database. If you catch yourself talking about load balancers (machines that spread requests over several servers) or replication (keeping copies of the data on several machines), you have left the round.

```fig
            this round     system design
unit        class          service
storage     Dictionary     database
output      running code   diagram
judged on   the model      trade-offs
```

It is not an algorithm puzzle either. The data structures are simple: a dictionary, a queue, a list, sometimes a priority queue, which always hands back its smallest item first ({{heap}}). The difficulty is deciding what the classes are, which class owns which data, and keeping the whole thing small enough to finish.

## The method, with a clock
Use the same seven steps every time. The minute marks are a guide for a 45-minute round.

```fig
min    step
0-5    1 clarify: scope, 2-3 use cases
5-8    2 nouns become classes,
         verbs become methods
8-12   3 who owns which data,
         which data structures
12-17  4 signatures only: classes,
         interfaces, method headers
17-32  5 implement the core path
32-37  6 walk one scenario through
37-45  7 handle the follow-up
```

**1. Clarify.** A **use case** is one thing a user does with the system, start to finish. Ask questions until you can name two or three, then say what you are leaving out and get agreement: "A car enters and gets a spot; it leaves and pays by the hour. One lot, in memory, no reservations, no payment processing. Is that the right scope?"

**2. Nouns and verbs.** Say each use case as a sentence. The nouns are candidate classes and the verbs are candidate methods. Not every noun deserves a class: a noun with no behaviour of its own becomes a field or an enum.

**3. Ownership and structures.** For every piece of data, name the one class that holds it and is the only one allowed to change it. Then choose the collection by how the data is used: found by id means `Dictionary`, handled in arrival order means `Queue`, "earliest first" means `PriorityQueue`.

**4. Signatures first.** Write class names, fields and method headers before any method body. In five minutes the interviewer sees the whole design and can redirect you while it is still cheap.

**5. Core path.** Implement the main use case from start to finish. If time is short, call a helper that does not exist yet and move on.

**6. Walk a scenario.** Run one concrete example through your code by hand, as you would trace a coding problem. This catches the off-by-one errors and shows that the code works.

**7. The follow-up.** Expect one of three: a new type (another kind of vehicle), a new rule (a different fee), or two users at once (thread safety: the code must stay correct when two threads run it at the same moment, the subject of {{concurrency}}). A good design takes each of them in one place.

## From a sentence to classes
Here are steps 2 to 4 on the parking lot. The use cases as sentences: "A **vehicle** enters the **lot** and is given a free **spot** that is big enough, and a **ticket**. Later the ticket is handed back, the **fee** is worked out from the time parked, and the spot is freed."

```fig
noun     becomes    why
lot      class      owns all the spots
spot     class      knows if it is free
ticket   class      one visit: its spot
                    and its start time
vehicle  enum Size  only size matters
fee      interface  the rule will vary
gate     left out   not in the use cases
```

Ownership is decided by asking "whose fact is this?". The entry time is a fact about one visit, so it belongs to the ticket. It does not belong to the vehicle, which may visit many times, or to the spot, which hosts many vehicles. Whether a spot is free is a fact about the spot. The list of all spots belongs to the lot.

Then the signatures. The fee rule is an interface because it will vary. The lot's two public methods are listed as an interface here only to show the headers without bodies; the real `ParkingLot` is a plain class.

```cs
enum Size { Small, Medium, Large }

interface IFeePolicy {
    decimal Fee(Ticket t, DateTime now);
}

interface IParkingLot {
    Ticket Park(Size v, DateTime now);
    decimal Leave(Ticket t, DateTime now);
}
```

Notice that the current time is a **parameter**. If `Park` called `DateTime.Now` itself, a test could not say "entered at 9:00, left at 11:30" and check the fee. Anything that depends on the clock or on chance should come in from outside. This is what interviewers mean by **testability**.

## Keeping it small enough
Forty-five minutes is short. Most failed rounds run out of time, and the cause is nearly always scope.

- Aim for six classes or fewer; two or three is often enough. Ten means you are modelling things nobody asked for.
- Keep everything in memory. No database, no network, no user interface. Say so.
- Add an interface only where a rule was said to vary, or where a test needs a stand-in.
- Use an enum or a field when types differ only in data. Use subclasses when behaviour differs.
- Handle each error in one line: return null or false, or throw. Say which and why.
- Name what you skip and where it would go: "Payments would sit behind an interface here."

Public fields are acceptable in the interview to save typing. Say once: "In production these would be properties with private setters."

**Over-engineering** means building flexibility that no requirement asked for: a factory (a class whose only job is to create other objects, see {{design-patterns}}) for objects that are simple to create, an interface with a single implementation and no stated reason, an event system for one caller. It costs minutes you do not have and reads as poor judgement. When an abstraction such as an interface earns its place is discussed in {{oop-solid}}.

## Design 1: parking lot
The lesson's template is the skeleton: `Spot`, `Ticket`, and a `ParkingLot` whose `Park` scans for the first free spot that is large enough. Two additions make it complete: fees, and protection against a ticket being used twice.

Fees are a rule that will change (weekend rates, a flat rate), so they sit behind `IFeePolicy` and the lot is handed a policy when it is built. This is the Strategy pattern (one interface, one class per interchangeable rule) from {{design-patterns}}.

```cs
class HourlyFee : IFeePolicy {
    public decimal Fee(Ticket t, DateTime now) {
        TimeSpan stay = now - t.In;
        double h = Math.Ceiling(stay.TotalHours);
        return (decimal)Math.Max(h, 1) * 2m;
    }
}
```

`Math.Ceiling` rounds up, so 2.5 hours is charged as 3 started hours, and `Math.Max(h, 1)` charges at least one hour. The policy is given the ticket and the leaving time, so another rule can look at the day of the week (`t.In.DayOfWeek`) or at the spot.

The lot keeps the set of tickets that are still open. `Leave` removes the ticket from that set first, and refuses if it was not there:

```cs
public decimal Leave(Ticket t, DateTime now) {
    if (!open.Remove(t)) {
        throw new InvalidOperationException();
    }
    t.Spot.Free = true;
    return fees.Fee(t, now);
}
```

Without that check, a ticket handed in twice would free the spot twice, and the second time the spot may already hold someone else's car. A walk through with spots 1 (Small), 2 (Medium) and 3 (Large), listed in that order ("first" is the ticket from the 09:00 call; its 2.5 hours are charged as 3):

```fig
time   call          result
09:00  Park(Medium)  spot 2
09:10  Park(Small)   spot 1
09:20  Park(Small)   spot 3
09:30  Park(Large)   null: lot is full
11:30  Leave(first)  fee 6 (3 hours)
11:31  Park(Large)   null: only a Medium
                     spot is free
11:40  Leave(first)  throws: not open
```

The likely follow-ups and where each lands:

- A new vehicle type: a new `Size` value, or a `Fits(vehicle)` method on `Spot` if the rule is more than size.
- A new fee rule: a new `IFeePolicy` class. The lot does not change.
- Several levels: a `Level` field on `Spot`, or a list of levels that each hold spots.
- Faster search: a stack of free spots per size, so `Park` stops scanning.
- Two entry gates at once: one lock (it lets only one thread at a time run the code it guards, see {{concurrency}}) around the find-and-mark in `Park` and around `Leave`.

## Design 2: Snake and Ladder
Rules to confirm: squares are numbered 1 to N, players start off the board at 0 and take turns rolling one die. Landing on the foot of a ladder moves you up; landing on the head of a snake moves you down. The first player to land **exactly** on N wins, and a roll that would go past N leaves the player where they are.

Three decisions carry the design.

- A snake and a ladder are the same thing: "land on a, go to b". One `Dictionary<int, int>` called `jumps` holds both. No `Snake` class, no `Ladder` class, no `Cell` objects.
- Turn order is a `Queue` of players: take the player at the front, play, put them at the back.
- The dice is an interface, so a test can supply the rolls.

```cs
interface IDice { int Roll(); }

class RandomDice : IDice {
    private readonly Random rng = new();
    public int Roll() => rng.Next(1, 7);
}

class FixedDice : IDice {
    private readonly Queue<int> rolls;
    public FixedDice(params int[] rolls) {
        this.rolls = new Queue<int>(rolls);
    }
    public int Roll() => rolls.Dequeue();
}
```

`rng.Next(1, 7)` returns 1 to 6: the upper bound is excluded. One turn of the game:

```cs
public string PlayTurn() {
    string p = turn.Dequeue();
    int next = pos[p] + dice.Roll();
    if (next <= size) pos[p] = Land(next);
    if (pos[p] == size) return p;
    turn.Enqueue(p);
    return null;
}
```

`Land(sq)` returns `jumps[sq]` if a snake or ladder starts on `sq`, and `sq` otherwise. `PlayTurn` returns the winner's name, or null while the game goes on. Here is a game on a board of 10 with a ladder from 2 to 6 and a snake from 9 to 4, using `FixedDice(2, 5, 3, 6, 6)`:

```fig
size 10, jumps: 2->6, 9->4

turn  roll  move             Ann  Bob
Ann   2     0->2, up to 6    6    0
Bob   5     0->5             6    5
Ann   3     6->9, down to 4  4    5
Bob   6     5->11: stays     4    5
Ann   6     4->10: wins      10   5
```

The comparison `next <= size` is where the off-by-one hides. With `<` no roll could ever land on the last square, and on a board without a ladder to it the game would never end.

- Two dice: a new `IDice` that returns the sum. The game does not change.
- "A six gives another turn": a change inside `PlayTurn` only: repeat the roll and the move while the roll was a six.
- A new kind of square: `Land` grows, or becomes an interface when squares need behaviour.
- Online play, two users at once: a lock around `PlayTurn`, plus a check that the caller is the player at the front.

## Design 3: in-memory message queue
Scope to confirm: publishers send text messages to a named **topic**. Subscribers register for a topic and receive every message published to it after they subscribed, in order. A slow subscriber must not hold up the others. One process, in memory.

The key decision: every subscriber gets its own queue, its **inbox**. Publishing copies the message into the inbox of each subscriber of that topic, and each subscriber takes messages out at its own pace. The publisher never waits for anyone.

- `Subscriber` owns its inbox: `Deliver` adds to it and `TryPoll` takes the oldest message out.
- `Broker` owns the map from topic name to the list of subscribers.

```cs
public void Publish(string topic, string msg) {
    if (!topics.TryGetValue(topic,
                            out var list)) {
        return;
    }
    foreach (Subscriber s in list) {
        s.Deliver(msg);
    }
}
```

```fig
call                  a inbox    b inbox
Subscribe(orders, a)  []
Publish(orders, o1)   [o1]
Subscribe(orders, b)  [o1]       []
Publish(orders, o2)   [o1, o2]   [o2]
Publish(billing, x)   [o1, o2]   [o2]
a.TryPoll -> o1       [o2]       [o2]
b.TryPoll -> o2       [o2]       []
b.TryPoll -> false    [o2]       []
```

Subscriber b joined after o1, so it never sees it. The message to "billing" has no subscribers and is dropped, which is worth saying out loud as a decision.

- Push delivery, where each subscriber registers a callback (a method of its own for the broker to call with each message): `Publish` then calls the callbacks, and must loop over a **copy** of the list. A callback that subscribes or unsubscribes changes the list during the `foreach`, which throws `InvalidOperationException`.
- Late joiners want the history: keep one list of all messages per topic, and give each subscriber an index of its next message in place of an inbox.
- Thread safety: one lock for the broker's map and one per inbox. A subscriber that wants to wait for its next message waits as `Dequeue` does in the blocking queue that is the template of {{concurrency}}.
- Delivery guarantees: remove a message only when the subscriber confirms it.

This shape, where one side announces and the other side registers interest, is the Observer pattern in {{design-patterns}}.

## Design 4: job scheduler
Scope to confirm: a job has a type (such as "email") and a time before which it must not run. Worker threads ask the scheduler for work. A job may start at or after its time, and **at most one job of each type may be running**. One process, in memory.

Two structures do the work. A `PriorityQueue<Job, DateTime>` ordered by run time keeps the earliest job on top ({{heap}} explains priority queues). A `HashSet<string>` holds the types that are running now.

- `Schedule(job)`: add to the queue.
- `TryStart(now)`: return a job that may start now, or null.
- `Finish(job)`: the worker reports that the job is done; its type becomes free.

```cs
public Job TryStart(DateTime now) {
    var skipped = new List<Job>();
    Job pick = null;
    while (pick == null && due.Count > 0
           && due.Peek().RunAt <= now) {
        Job j = due.Dequeue();
        if (busy.Add(j.Type)) pick = j;
        else skipped.Add(j);
    }
    foreach (Job j in skipped) Schedule(j);
    return pick;
}
```

`busy.Add` returns false when the type is already in the set, so one call both tests and marks. Jobs that are due but blocked by their type are set aside and put back afterwards. With four jobs, e1 (email, 10:00), e2 (email, 10:01), r1 (report, 10:02) and e3 (email, 10:30), and every call made at 10:05:

```fig
call         returns  busy after
TryStart     e1       email
TryStart     r1       email, report
             (e2 is due; email is busy)
TryStart     null     email, report
Finish(e1)            report
TryStart     e2       report, email
TryStart     null     (e3 is not due)
```

As with the parking lot, `now` is passed in, so a test needs no real waiting. A worker's loop is: `TryStart`, run the job's work, then `Finish`.

- Repeating jobs: `Finish` schedules the job again with a later `RunAt`.
- A fixed order between jobs due at the same time: make the queue's priority a tuple `(RunAt, rank)`; the lower rank comes out first.
- Cancelling: keep a set of cancelled ids and drop a job when it comes off the queue.
- Several workers: one lock around all three methods; idle workers wait as in the worker pool, worked problem 4 of {{concurrency}}.

## Absorbing the follow-up
The last minutes of the round test whether the design bends. Almost every follow-up is one of three kinds, and each has a home:

```fig
follow-up    where it lands
new type     an enum value, or a class
             behind an interface
new rule     a new policy class;
             callers do not change
two users    one lock around the
at once      check-then-act method
```

The measure is how many places must change. If "add a weekend rate" means a new `WeekendFee` class and one line where the lot is created, the design absorbed it. If it means editing `Park`, `Leave` and `Ticket`, the fee logic was smeared across classes. That is the open-closed principle from {{oop-solid}}: new behaviour arrives as new code, not as edits to code that works.

Do not build for follow-ups you are only guessing at. When one arrives, say where it goes and make the small change then: "I would extract an interface for choosing the spot here. `Park` already asks one place for a spot, so nothing else moves."

For "two users at once", find the **check-then-act**: `Park` finds a free spot and then marks it taken, and two threads could both find the same one. Name the shared data, then put one private lock around the method. The reasoning and the tools are in {{concurrency}}.

## What is assessed, and common mistakes
What candidates report interviewers looking for:

- Clear responsibilities: you can say each class's job in one sentence.
- One owner for each piece of data.
- Extensibility without over-engineering: a seam (an interface where a new class can be plugged in) where change was announced, nothing more.
- Testability: the clock and the dice come in from outside.
- Naming: `Park`, `Leave`, `PlayTurn`, `TryStart` say what happens.
- Edge cases, named and handled: lot full, unknown ticket, overshoot, nothing due.
- Working code for the core path, and a scenario walked through it.

The mistakes that sink the round:

- Coding before scoping, then learning at minute 20 that the interviewer wanted something else.
- One giant class that parks, bills, prints and stores everything.
- Inheritance for everything: `Car`, `Truck` and `Motorcycle` subclasses that differ in one number.
- Inventing requirements: payments, reservations, user accounts nobody mentioned.
- An interface on every class and a pattern in every method.
- No walkthrough, so the off-by-one is found by the interviewer.

## What to say out loud
The round is a conversation, and these sentences carry it. They also buy thinking time.

- Scope: "Let me confirm the main use cases. I will keep everything in memory and leave out payments. Is that the scope you want?"
- Classes: "The nouns I hear are lot, spot, ticket and vehicle. Vehicle is just a size for now, so I will use an enum."
- Ownership: "The ticket owns the entry time, because it is a fact about one visit."
- Signatures: "I will write the signatures first so you can see the shape before I fill it in."
- Testability: "I am passing the time in, so a test can control it."
- Walkthrough: "Let me walk one car through: it enters at 9:00 and gets spot 2."
- Follow-up: "That change lands in one place: a new fee policy class."
- Concurrency: "The shared data is the spot list. Find and mark must be one step, so I put a lock around `Park`."

If you are stuck on what the classes should be, go back to the use-case sentence and read the nouns again. If you are running out of time, say what you would do next and where it would go. A clear plan for the unfinished part scores better than silence.
