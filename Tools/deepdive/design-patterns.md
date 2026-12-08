## What a pattern is, and is not
A **design pattern** is a named arrangement of a few classes that solves a design problem which keeps coming back. The name is the useful part: "put a decorator around it" tells a colleague in five words what would take a paragraph to describe.

A pattern is not a library you install, not an algorithm, and not a goal. Code is not better for containing more of them. Each one adds types and indirection (one more jump from a call to the code that actually runs), and earns that cost only when the problem it solves is really present.

```fig
Strategy   swap one rule for another
Factory    hide which class gets created
Singleton  exactly one shared instance
Observer   tell everyone who subscribed
Decorator  add behaviour by wrapping
Adapter    make a foreign class fit
Builder    assemble an object in steps
Iterator   walk items one at a time
State      behaviour follows the stage
Command    an action stored as an object
```

For each pattern below ask the same three questions: what **varies**, who **decides**, and what **stays untouched** when a new case arrives. Nearly all of them work by putting the part that varies behind an interface, a list of methods that any class can promise to supply ({{oop-solid}} teaches interfaces, inheritance and abstract classes, which this lesson uses throughout).

## Strategy: swap the algorithm
The need: one job can be done by several interchangeable rules, the rule is picked while the program runs, and more rules are coming. Without the pattern you get an `if`/`else` chain that grows forever. With it, each rule is a class behind one interface, and the code that uses the rule (the **context**) holds whichever one it was given.

```cs
public interface IFeePolicy {
    int Fee(int minutes);
}
public class HourlyFee : IFeePolicy {
    public int Fee(int minutes) =>
        3 * ((minutes + 59) / 60);
}
public class FlatFee : IFeePolicy {
    public int Fee(int minutes) => 10;
}
public class Gate {
    private IFeePolicy _policy;
    public Gate(IFeePolicy policy) {
        _policy = policy;
    }
    public void Use(IFeePolicy policy) {
        _policy = policy;
    }
    public int Charge(int minutes) =>
        _policy.Fee(minutes);
}
```

```fig
var gate = new Gate(new HourlyFee());
gate.Charge(60)   3   one started hour
gate.Charge(61)   6   two started hours
gate.Use(new FlatFee());
gate.Charge(61)   10
```

`Gate` never asks which policy it holds. A weekend rate is one new class; `Gate` and the existing policies are not edited.

When a strategy is a single method, C# lets a **delegate** (a variable that holds a method) do the job without an interface: `Func<int, int> fee = m => 10;`. .NET uses Strategy this way all the time: the comparison passed to `list.Sort(...)`, an `IComparer<T>`, the `IEqualityComparer<T>` given to a `Dictionary`.

When not to use it: one rule, or two fixed rules that will never grow. An `if` is clearer.

## Factory: hide which class is created
The need: callers want "the right object for this input" without naming concrete classes, so that `new HourlyFee()` is not scattered through the code base. A **simple factory** is one method that owns that decision:

```cs
public static class FeePolicies {
    public static IFeePolicy Create(string kind) {
        switch (kind) {
            case "hourly": return new HourlyFee();
            case "flat": return new FlatFee();
            default:
                throw new ArgumentException(kind);
        }
    }
}
```

The `switch` still exists, but in exactly one place, and callers depend only on `IFeePolicy`.

The **factory method** pattern is the inheritance version: a base class does the work and calls an abstract method to obtain the object it needs, and each subclass decides which class that is.

```cs
public abstract class Garage {
    protected abstract IFeePolicy MakePolicy();
    public int Bill(int minutes) {
        IFeePolicy p = MakePolicy();
        return p.Fee(minutes);
    }
}
public class AirportGarage : Garage {
    protected override IFeePolicy MakePolicy() =>
        new FlatFee();
}
// new AirportGarage().Bill(61) returns 10
```

In .NET: `ILoggerFactory.CreateLogger(...)` and `IHttpClientFactory.CreateClient()` are factories, and `GetEnumerator()` is a factory method, since every collection creates its own kind of cursor.

When not to use it: there is one concrete class and nothing to hide. Plain `new` is fine.

## Singleton: exactly one instance
The need: one shared object for the whole program (settings, a cache, a pool of open database connections that are reused), created once. The class hides its constructor and hands out the single instance through a static property. The version most people write first is broken when two threads, two paths of execution running at the same time (see {{concurrency}}), ask for the instance together:

```cs
public sealed class Settings {
    private static Settings _inst;
    private Settings() { }
    public static Settings Instance {
        get {
            if (_inst == null) {
                _inst = new Settings();
            }
            return _inst;
        }
    }
}
```

```fig
thread A: _inst == null?  yes
thread B: _inst == null?  yes
thread A: _inst = new Settings()   (1st)
thread B: _inst = new Settings()   (2nd)
two objects exist; A may hold the 1st
```

The check and the assignment are two steps, and another thread can run between them. The standard C# answer is `Lazy<T>`, a wrapper that runs a creation function the first time `.Value` is read and returns the same object ever after. By default it is thread-safe: one thread creates, the others wait.

```cs
public sealed class Settings {
    private static readonly Lazy<Settings> _inst =
        new Lazy<Settings>(() => new Settings());

    public static Settings Instance =>
        _inst.Value;

    private Settings() { }
}
```

The `private` constructor stops anyone else writing `new Settings()`. `sealed` stops a subclass from getting round that.

- It is a global variable: any class can reach it, and nothing in that class's constructor shows the dependency.
- A unit test cannot replace it with a fake (a stand-in object written for the test), and state left in it leaks from one test to the next.
- Its mutable state is shared by every thread and needs its own locking.

The usual senior answer: "If I need one instance, I create one at startup and pass it in through constructors, or register it with the dependency injection container as a singleton, so the container hands everyone the same instance. I get the single instance without the hidden global." A dependency injection container is a library that creates objects and passes them into constructors; {{oop-solid}} explains it. In .NET: `Comparer<T>.Default` and `ArrayPool<T>.Shared` are singletons.

## Observer: tell everyone who subscribed
The need: when something happens in one object (the **publisher**), any number of others (the **subscribers**) must react, and the publisher must not know who they are. C# has this built in.

A **delegate** type describes a method shape: `Action<string>` is "a method that takes a string and returns nothing". A delegate variable can hold several methods at once and calls them in the order they were added. An **event** is a delegate field that outside code can only add to (`+=`) or remove from (`-=`); only the owning class can raise it.

```cs
public class Doorbell {
    public event Action<string> Rang;
    public void Press(string who) {
        Rang?.Invoke(who);
    }
}
```

```cs
var bell = new Doorbell();
Action<string> light =
    w => Console.Write("L:" + w + " ");
Action<string> chime =
    w => Console.Write("C:" + w + " ");
bell.Rang += light;
bell.Rang += chime;
bell.Press("ana");    // L:ana C:ana
bell.Rang -= light;
bell.Press("raj");    // C:raj
```

An event with no subscribers is `null`, so raising it as `Rang(who)` would throw. `Rang?.Invoke(who)` does nothing when it is null. Subscribing the same handler twice means it is called twice, and one `-=` then removes one of the two: the one added last, so the handlers that remain keep their order.

Two traps. `-=` must be given the same handler that `+=` was given: a lambda (an inline method such as `w => Console.Write(w)`) written again is a different object, so nothing is removed. And the publisher holds a reference to every subscriber, so a long-lived publisher keeps short-lived subscribers alive until they unsubscribe. That is a memory leak: the garbage collector, described in {{memory-model}}, cannot free an object that something still references.

.NET's standard event shape is `event EventHandler<TArgs>` with handlers of the form `(object sender, TArgs e)`; the lesson's template uses it. Button clicks and `INotifyPropertyChanged` are observers. When not to use it: one known listener. Call it directly; a chain of events is hard to follow in a debugger.

## Decorator: add behaviour by wrapping
The need: add logging, caching, retry or compression to an object without editing its class, and without a subclass for every combination. A **decorator** implements the same interface as the object it wraps, keeps that object in a field, and forwards each call to it, doing something extra before or after.

```cs
public interface IPrices {
    int Get(string item);
}
public class DbPrices : IPrices {
    public int Get(string item) {
        Console.Write("D ");
        return item.Length * 10;
    }
}
public class LogPrices : IPrices {
    private readonly IPrices _inner;
    public LogPrices(IPrices inner) {
        _inner = inner;
    }
    public int Get(string item) {
        Console.Write("L ");
        return _inner.Get(item);
    }
}
```

```cs
public class CachePrices : IPrices {
    private readonly IPrices _inner;
    private readonly Dictionary<string, int> _seen
        = new();
    public CachePrices(IPrices inner) {
        _inner = inner;
    }
    public int Get(string item) {
        if (!_seen.TryGetValue(item, out int p)) {
            p = _inner.Get(item);
            _seen[item] = p;
        }
        return p;
    }
}
```

Because a decorator **is** an `IPrices`, decorators stack, and the order of wrapping changes the behaviour. Calls travel from the outermost wrapper inwards.

```fig
db = new DbPrices()
calls: Get("tea") Get("tea") Get("milk")

new LogPrices(new CachePrices(db))
prints: L D L L D
every call is logged; 2nd tea is cached

new CachePrices(new LogPrices(db))
prints: L D L D
cache answers 2nd tea; log never sees it
```

In .NET: streams. `new GZipStream(new FileStream(...), ...)` adds compression to any `Stream`, and `BufferedStream` adds buffering the same way.

When not to use it: the behaviour belongs in the class itself, or there is only one combination. A decorator that forgets to forward the call silently switches the real work off.

## Adapter: make a foreign class fit
The need: your code expects one interface, and a class you cannot change (a vendor SDK, legacy code) offers something else. An **adapter** implements **your** interface, holds **their** object, and translates each call.

```cs
// Theirs: cannot be edited
public class WeatherSdk {
    public double TempF(string zip) => 68.0;
}
// Ours
public interface IWeather {
    double Celsius(string zip);
}
public class WeatherAdapter : IWeather {
    private readonly WeatherSdk _sdk;
    public WeatherAdapter(WeatherSdk sdk) {
        _sdk = sdk;
    }
    public double Celsius(string zip) =>
        (_sdk.TempF(zip) - 32) * 5 / 9;
}
// new WeatherAdapter(new WeatherSdk())
//     .Celsius("98052") returns 20
```

The rest of the program sees only `IWeather`. If the vendor changes, one adapter class changes.

Three patterns wrap an object and forward calls. What separates them is the interface they show and why they exist. A **proxy** is a stand-in with the same interface that controls access to the real object: it may create it late, check permissions, or pass the call over a network.

```fig
           interface    purpose
Adapter    different    make it fit
Decorator  the same     add behaviour
Proxy      the same     control access
```

In .NET: `StreamReader` adapts a `Stream` of bytes to a reader of text. When not to use it: you own both sides. Change one of them instead of adding a translation layer.

## Builder: assemble in steps
The need: an object with many optional parts. A constructor with eight parameters is unreadable at the call site, and you want the finished object checked once and then unchangeable. A **builder** collects the settings through small chained calls and produces the object in `Build()`.

```cs
public class Email {
    public string To { get; }
    public string Subject { get; }
    public Email(string to, string subject) {
        To = to;
        Subject = subject;
    }
}
public class EmailBuilder {
    private string _to;
    private string _subject = "(none)";
    public EmailBuilder To(string v) {
        _to = v;
        return this;
    }
    public EmailBuilder Subject(string v) {
        _subject = v;
        return this;
    }
    public Email Build() {
        if (_to == null) {
            throw new InvalidOperationException();
        }
        return new Email(_to, _subject);
    }
}
```

```cs
Email mail = new EmailBuilder()
    .To("ana@example.com")
    .Subject("Hello")
    .Build();
```

`return this` is what makes the calls chain: each method hands back the same builder. `Build()` is the one place where the whole set of choices is validated.

In .NET: `StringBuilder` (`Append` returns the builder, `ToString` produces the result) and `WebApplication.CreateBuilder(args)` followed by `builder.Build()`.

When not to use it: two or three required values. Use a constructor, or C# named arguments (`new Email(to: "a", subject: "b")`) and object initialisers (`new Options { Size = 3 }`). Factory versus builder: a factory decides **which class** to create, in one call. A builder assembles **one complicated object** over several calls.

## Iterator: one item at a time
The need: let callers loop over a collection, or a sequence that is computed on the fly, without knowing how it is stored and without building all of it first. In .NET this is `IEnumerable<T>` (something `foreach` can walk) and `IEnumerator<T>` (the cursor: `MoveNext()` advances, `Current` is the item).

You rarely write the cursor by hand. A method that contains `yield return` is turned into one by the compiler:

```cs
static IEnumerable<int> Countdown(int from) {
    Console.Write("start ");
    for (int i = from; i >= 1; i--) {
        yield return i;
        Console.Write("back ");
    }
}
```

```cs
var seq = Countdown(2);
Console.Write("made ");
foreach (int x in seq) {
    Console.Write(x + " ");
}
// prints: made start 2 back 1 back
```

Calling `Countdown(2)` runs **none** of its body. It only creates the cursor. The body runs when `foreach` asks for the next item, pauses at each `yield return`, and continues from there on the next request. This is called **deferred execution**.

- Looping over `seq` a second time runs the body again from the top.
- If the loop stops early with `break`, the rest of the body never runs.
- `yield break;` ends the sequence from inside the method.
- To run it once and keep the results, call `.ToList()`.

In .NET: every collection, and all of LINQ, the library of query methods that work on any sequence (`Where` and `Select` are iterators, which is why a query does nothing until you loop over it). When not to use it: the caller needs a count, an index, or several passes. Return a `List<T>`.

## State: behaviour depends on the stage
The need: an object behaves differently depending on the stage it is in, and its methods have filled up with `switch (stage)`. In the **State** pattern each stage is a class that knows what every action does in that stage and which stage comes next. The main object (the **context**) keeps the current state object and forwards to it.

```cs
public interface IDocState {
    IDocState Approve();
    IDocState Reject();
}
public class Draft : IDocState {
    public IDocState Approve() => new InReview();
    public IDocState Reject() => this;
}
public class InReview : IDocState {
    public IDocState Approve() => new Published();
    public IDocState Reject() => new Draft();
}
public class Published : IDocState {
    public IDocState Approve() => this;
    public IDocState Reject() => this;
}
```

```cs
public class Document {
    private IDocState _s = new Draft();
    public void Approve() => _s = _s.Approve();
    public void Reject() => _s = _s.Reject();
    public string Stage => _s.GetType().Name;
}
```

```fig
action    Stage afterwards
(new)     Draft
Approve   InReview
Reject    Draft
Approve   InReview
Approve   Published
Reject    Published
```

It has the same shape as Strategy: an interface field that calls are forwarded to. The difference is who changes the field. A strategy is chosen from outside and usually stays. States replace **each other** as things happen, and each one knows its successors.

When not to use it: two or three stages with a couple of transitions. An `enum` and one `switch` is easier to read. The pattern pays off when the same `switch` has spread across many methods.

## Command: an action as an object
The need: treat "do this" as a thing you can store, queue, log, retry or undo. A **command** object wraps one action together with whatever it needs to reverse itself.

```cs
public interface ICommand {
    void Execute();
    void Undo();
}
public class Thermostat {
    public int Temp = 20;
}
public class SetTemp : ICommand {
    private readonly Thermostat _t;
    private readonly int _target;
    private int _before;
    public SetTemp(Thermostat t, int target) {
        _t = t;
        _target = target;
    }
    public void Execute() {
        _before = _t.Temp;
        _t.Temp = _target;
    }
    public void Undo() { _t.Temp = _before; }
}
```

```cs
var t = new Thermostat();
var done = new Stack<ICommand>();
void Run(ICommand c) {
    c.Execute();
    done.Push(c);
}
Run(new SetTemp(t, 22));   // Temp 22
Run(new SetTemp(t, 25));   // Temp 25
done.Pop().Undo();         // Temp 22
done.Pop().Undo();         // Temp 20
```

Each command remembers the value it replaced, and the stack hands the commands back newest first, which is exactly the order in which they must be undone.

When there is nothing to undo, a C# delegate is already a command: a `Queue<Action>` is a job queue. In .NET: the `ICommand` interface that buttons bind to in WPF and MAUI, Microsoft's frameworks for desktop and mobile user interfaces. When not to use it: you only need to call a method now. Call it.

## Confusions, SOLID and the interview
- **Strategy or State?** Same shape. Strategy: the caller picks one rule. State: the object moves itself from stage to stage.
- **Decorator, Adapter or Proxy?** All wrap. Adapter changes the interface. Decorator keeps it and adds behaviour. Proxy keeps it and controls access.
- **Factory or Builder?** Factory picks which class, in one call. Builder assembles one complex object, in many calls.
- **Observer or Command?** Observer announces that something **happened** to whoever listens. Command asks for something **to be done**, and can be stored or undone.

Patterns are mostly SOLID, the five class-design principles taught in {{oop-solid}}, applied to a recurring situation. The letters below are those principles:

```fig
Strategy   O, D  new rule = new class
Factory    S, D  creation in one place
Observer   O     new listener, no edits
Decorator  O, S  add without editing
Adapter    D     code to your interface
State      O, S  one class per stage
Command    S     one action, one class
Singleton  fights D: a hidden global
```

In an interview, state the need first and the pattern second: "The fee rule differs by vehicle type and more types are coming, so I will put the rule behind an interface. That is the Strategy pattern." The need earns the pattern. A list of pattern names up front sounds memorised, and you will be asked to justify each one.

Then say what it costs and when you would not bother: "With only two fixed rules I would keep an `if`." If you are asked which patterns you have used, pick one real case and explain what problem it removed.
