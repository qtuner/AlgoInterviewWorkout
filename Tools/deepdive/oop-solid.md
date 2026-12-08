## Classes and objects
A **class** is a blueprint. It says what data each thing of that kind holds and what it can do. An **object** (also called an **instance**) is one thing built from the blueprint with `new`. One class, many objects, each with its own copy of the data.

```cs
public class Account {
    private decimal _balance;

    public string Owner { get; }
    public decimal Balance => _balance;

    public Account(string owner) {
        Owner = owner;
    }

    public void Deposit(decimal amount) {
        if (amount <= 0) {
            throw new ArgumentException("amount");
        }
        _balance += amount;
    }
}
```

- **Field** (`_balance`): a variable that lives inside each object.
- **Property** (`Owner`, `Balance`): looks like a field to callers but runs code. `{ get; }` can be set only in the constructor. `{ get; private set; }` can also be changed by the class's own methods.
- **Method** (`Deposit`): a function that belongs to the object and can use its fields.
- **Constructor** (`Account(string owner)`): runs once, when `new` creates the object. It has the class's name and no return type. Its job is to leave the object in a valid state.

```cs
var a = new Account("Ana");
var b = new Account("Raj");
a.Deposit(50);
// a.Balance is 50, b.Balance is still 0
```

`a` and `b` are two objects of one class. Inside a method, `this` is the object the method was called on, and `_balance` is short for `this._balance`.

## Access modifiers and static
An **access modifier** says who may touch a member.

- `public`: any code anywhere.
- `private`: only code inside this class. It is the default for members when you write nothing.
- `protected`: this class and the classes that inherit from it.
- `internal`: any code in the same project. It is the default for a class itself.

Start with `private` and open up only what callers need. Everything public is a promise you have to keep.

A **static** member belongs to the class itself, not to any one object. There is exactly one copy, shared by every instance, and you reach it through the class name.

```cs
public class Ticket {
    private static int _next = 1;  // shared
    public int Id { get; }         // per object

    public Ticket() {
        Id = _next;
        _next++;
    }
}
var t1 = new Ticket();   // t1.Id is 1
var t2 = new Ticket();   // t2.Id is 2
```

A static method has no `this`, so it cannot use instance fields: `Math.Max(a, b)` works on its arguments only. Static is right for pure helper functions and constants. Static data that changes is a global variable under another name: every caller shares it, tests interfere with each other, and two threads that change it at the same moment can lose an update (a race condition, see {{concurrency}}).

## Encapsulation and abstraction
**Encapsulation** means an object guards its own data: outside code can change it only through methods that enforce the rules. A rule that must always hold, such as "the balance is never negative", is called an **invariant**.

```cs
// Wrong: anyone can break the rule
public class Account {
    public decimal Balance;
}
// somewhere far away:
acct.Balance = -500;
```

The `Account` in the first section is the right version: the field is private, `Balance` can only be read from outside, and `Deposit` rejects bad amounts. The balance changes in one place, so there is one place to check and one place to debug.

A common leak is a private list handed out through a public property:

```cs
private readonly List<string> _members = new();
public List<string> Members => _members;
// a caller can now write:
// team.Members.Clear();
```

The caller receives the real list and can add or clear behind the class's back. `readonly` does not help: it stops the field being pointed at a different list, not the list being changed. Expose `IReadOnlyList<string>` built with `_members.AsReadOnly()`, or offer methods such as `Add` and a `Count` property instead.

**Abstraction** means callers see **what** something does, not **how**. A method `Send(to, msg)` on an interface hides whether the message goes out by a mail server, a web call or a test fake (a stand-in object written only for a test).

Spoken answer: "Encapsulation hides an object's data behind methods, so its rules cannot be broken from outside. Abstraction hides how a job is done behind a small description of what is done."

## Inheritance and polymorphism
**Inheritance** lets a class (the **derived** class, or subclass) start from another class (the **base** class) and receive all its members. Write `class Manager : Employee`. It models "is a": a manager is an employee.

```cs
public class Employee {
    public string Name { get; }
    public Employee(string name) { Name = name; }
    public virtual decimal Bonus() => 100m;
    public string Badge() => "Staff " + Name;
}
public class Manager : Employee {
    public Manager(string name) : base(name) { }
    public override decimal Bonus() => 500m;
    public new string Badge() => "Boss " + Name;
}
```

`: base(name)` passes the argument up to the base constructor. `virtual` on a base method means "a subclass may replace this", and `override` in the subclass is the replacement. **Polymorphism** is the result: one call, `e.Bonus()`, runs different code depending on the real type of the object, decided while the program runs.

`new` on a method is different and is nearly always a mistake: it **hides** the base method instead of replacing it. Which version runs then depends on the type of the **variable**, not on the object.

```fig
Employee e = new Manager("Kim");
e.Bonus()   500        object decides
e.Badge()   Staff Kim  variable decides

Manager m = new Manager("Kim");
m.Bonus()   500
m.Badge()   Boss Kim
```

This is why code can treat a mixed list uniformly: `foreach (Employee e in staff) total += e.Bonus();` gives every object its own bonus without a single `if`. The same works through an interface, shown in the next section.

Construction runs base first. For `new Manager("Kim")` the order is:

```fig
1. Manager field initialisers
2. Employee field initialisers
3. Employee constructor body
4. Manager constructor body
```

A **field initialiser** is a value written on the field's own line, such as `private int _n = 5;`. The trap: if a base constructor calls a `virtual` method, the override runs during step 3, before the derived constructor body has assigned anything. Do not call virtual methods from constructors.

## Interfaces and abstract classes
An **interface** is a contract: a list of members with no code. A class that **implements** it must supply all of them. A variable of the interface type can hold any object whose class implements it, which gives polymorphism without a shared base class.

```cs
public interface IShape {
    double Area();
}
public class Circle : IShape {
    public double R { get; }
    public Circle(double r) { R = r; }
    public double Area() => 3.14 * R * R;
}
public class Box : IShape {
    public double W { get; }
    public double H { get; }
    public Box(double w, double h) {
        W = w;
        H = h;
    }
    public double Area() => W * H;
}
```

An **abstract class** is a half-finished class. It cannot be created with `new`. It can hold fields, a constructor and finished methods, plus **abstract** methods, which have no body and which every concrete (non-abstract) subclass must `override`.

```cs
public abstract class Exporter {
    public string Export(int[] data) {
        return Header() + string.Join(",", data);
    }
    protected abstract string Header();
}
public class SalesExporter : Exporter {
    protected override string Header() =>
        "sales:";
}
// new SalesExporter().Export(new[] { 1, 2 })
// returns "sales:1,2"
```

```fig
              interface  abstract class
per class     many       only one
fields, ctor  no         yes
shared code   no         yes
it says       can do     is a kind of
```

- Use an interface for a capability that unrelated classes share (`IComparable`, `IDisposable`), or wherever callers must not care which implementation they get, so that a test can pass a fake.
- Use an abstract class when the subclasses are the same kind of thing **and** share state or code you would otherwise copy. A class gets only one base class, so this choice is expensive.
- When unsure, start with an interface. An abstract base can be added under it later.

Since C# 8 an interface may carry a default method body. Treat that as a tool for evolving published interfaces, not as the normal case.

## Composition over inheritance
**Composition** means building a class out of other objects it holds in fields ("has a"), instead of inheriting from them ("is a"). The standard advice is to prefer composition, and interviewers ask why.

```cs
// Inheritance: every List method leaks out
public class IntStack : List<int> {
    public void Push(int x) { Add(x); }
    public int Pop() {
        int x = this[Count - 1];
        RemoveAt(Count - 1);
        return x;
    }
}
// stack.Insert(0, 99) compiles and
// puts a value at the bottom
```

```cs
// Composition: only what a stack should do
public class IntStack {
    private readonly List<int> _items = new();
    public int Count => _items.Count;
    public void Push(int x) { _items.Add(x); }
    public int Pop() {
        int x = _items[_items.Count - 1];
        _items.RemoveAt(_items.Count - 1);
        return x;
    }
}
```

- Inheritance publishes the whole base class. Composition exposes only the operations you choose.
- A subclass depends on how the base class works inside, so a change to the base can break it without any compile error.
- A class has one base class, fixed when you compile. A held object can be any implementation of an interface, and can be swapped while the program runs.
- Combinations multiply under inheritance (`LoggingEmailNotifier`, `RetryingEmailNotifier`, `LoggingRetryingSmsNotifier`). With composition each feature is one small class.

Inheritance is still right for a true "is a", where the subclass can stand in for the base everywhere. That test has a name, Liskov substitution, and its own section below.

## S: single responsibility
**A class should have only one reason to change.** A "reason to change" is a kind of request: the tax rules changed, the page layout changed, the storage changed. If different kinds of request land in the same class, it has more than one responsibility.

```cs
// Violates it: three reasons to change
public class Invoice {
    private readonly List<decimal> _lines = new();
    public void Add(decimal x) => _lines.Add(x);
    public decimal Total() => _lines.Sum();
    public string ToHtml() =>
        $"<b>Total: {Total()}</b>";
    public void Save(string path) =>
        File.WriteAllText(path, ToHtml());
}
```

```cs
// Fixed: one reason each
public class Invoice {
    private readonly List<decimal> _lines = new();
    public void Add(decimal x) => _lines.Add(x);
    public decimal Total() => _lines.Sum();
}
public class InvoiceHtml {
    public string Render(Invoice inv) =>
        $"<b>Total: {inv.Total()}</b>";
}
public class InvoiceFile {
    public void Save(string path, string text) =>
        File.WriteAllText(path, text);
}
```

How to recognise a violation: describe the class in one sentence. If you need "and" ("it calculates the invoice **and** renders it **and** saves it"), split it. Other signs: a class that needs a database, a mail server and a file system to be tested, or a name like `Manager`, `Helper` or `Utils`.

It does **not** mean one method per class. Five methods that all change for the same reason are one responsibility.

Spoken answer: "Single responsibility means a class has one reason to change. I keep calculating an invoice apart from rendering it and from saving it, so a change to the HTML cannot break the totals."

## O: open/closed
**You should be able to add new behaviour by adding new code, without editing code that already works.** "Open" means open for extension, "closed" means closed for modification.

```cs
// Violates it: every new shape edits Total
public class AreaCalculator {
    public double Total(List<object> shapes) {
        double sum = 0;
        foreach (object s in shapes) {
            if (s is Circle c) {
                sum += 3.14 * c.R * c.R;
            } else if (s is Box b) {
                sum += b.W * b.H;
            }
        }
        return sum;
    }
}
```

```cs
// Fixed: each shape brings its own Area
public class AreaCalculator {
    public double Total(List<IShape> shapes) {
        double sum = 0;
        foreach (IShape s in shapes) {
            sum += s.Area();
        }
        return sum;
    }
}
```

With the `IShape` interface from earlier, a triangle is one new class that implements `Area()`. `AreaCalculator` is not opened, not retested and cannot be broken by the addition.

How to recognise a violation: an `if`/`else` or `switch` chain on a type or a type code ("csv", "json", an enum), especially when the same chain appears in several methods, so one new case means edits in many places.

The honest caveat: nothing can be closed against every change. Put the interface where change really happens. One `if` with two fixed cases is fine.

Spoken answer: "Open/closed means I can add a new case by adding a class instead of editing tested code. I get there by putting the part that varies behind an interface, so a new shape is a new implementation, not another branch in a switch."

## L: Liskov substitution
**Code that works with a base type must keep working when it is handed any subtype, without knowing it.** A subclass has to honour the promises of its base class, not only match its method signatures.

```cs
public class Rect {
    public virtual double Width { get; set; }
    public virtual double Height { get; set; }
    public double Area() => Width * Height;
}
public class Square : Rect {
    public override double Width {
        get => base.Width;
        set => base.Width = base.Height = value;
    }
    public override double Height {
        get => base.Height;
        set => base.Width = base.Height = value;
    }
}
```

```cs
void Stretch(Rect r) {
    r.Width = 4;
    r.Height = 5;
    Console.WriteLine(r.Area());
}
```

```fig
Stretch(new Rect())     prints 20
Stretch(new Square())   prints 25
```

`Stretch` was written against a promise every caller of `Rect` relies on: setting the height leaves the width alone. A square cannot keep that promise, so in code a `Square` **is not a** `Rect`, whatever geometry says. Every override compiles, and the program is still wrong.

The fix is to remove the inheritance. Both classes implement `IShape`, which promises only an area:

```cs
public class Rect : IShape {
    public double Width { get; }
    public double Height { get; }
    public Rect(double w, double h) {
        Width = w;
        Height = h;
    }
    public double Area() => Width * Height;
}
public class Square : IShape {
    public double Side { get; }
    public Square(double side) { Side = side; }
    public double Area() => Side * Side;
}
```

- An override that throws `NotSupportedException`, or does nothing where the base did something.
- A subclass that demands more than the base (rejects inputs the base accepted) or delivers less (returns `null` where the base never did).
- Callers that test the real type, `if (r is Square)`, before daring to call a method.

Spoken answer: "Liskov substitution means a subclass must be usable anywhere its base class is expected without surprising the caller. The classic break is a Square that inherits from Rectangle: setting its width also changes its height, so code written for rectangles gets wrong answers. The fix is not to inherit."

## I: interface segregation
**No class should be forced to depend on methods it does not use.** Prefer several small interfaces, each describing one role, to one large interface.

```cs
// Violates it: one fat interface
public interface IMachine {
    void Print(string doc);
    void Scan(string doc);
    void Fax(string doc);
}
public class BasicPrinter : IMachine {
    public void Print(string doc) { /* prints */ }
    public void Scan(string doc) {
        throw new NotSupportedException();
    }
    public void Fax(string doc) {
        throw new NotSupportedException();
    }
}
```

```cs
// Fixed: one interface per role
public interface IPrinter {
    void Print(string doc);
}
public interface IScanner {
    void Scan(string doc);
}
public class BasicPrinter : IPrinter {
    public void Print(string doc) { /* prints */ }
}
public class OfficeMachine : IPrinter, IScanner {
    public void Print(string doc) { /* prints */ }
    public void Scan(string doc) { /* scans */ }
}
```

A class that only prints now asks for an `IPrinter` and can be given either machine. It is impossible to hand it something that cannot print, and a test fake for it needs one method, not three.

How to recognise a violation: implementations full of `throw new NotSupportedException()` or empty bodies; a test fake that must implement ten methods to exercise one; a method that takes a `List<T>` but only loops over it (ask for `IEnumerable<T>`, or `IReadOnlyList<T>` if it needs an index).

Spoken answer: "Interface segregation means callers should depend only on the methods they use. I split a fat interface into small role interfaces, so a class that only prints depends on IPrinter and no implementation is forced to throw for things it cannot do."

## D: dependency inversion
**Important code should depend on abstractions, not on concrete helper classes.** A **dependency** is any other object a class needs to do its job. The principle says the business logic (sign up a user) should not be welded to a detail (this particular mail library).

```cs
// Violates it: creates its own dependency
public class SignupService {
    private readonly SmtpMailer _mailer
        = new SmtpMailer();
    public void Register(string email) {
        _mailer.Send(email, "Welcome");
    }
}
```

```cs
// Fixed: asks for an abstraction
public interface IMailer {
    void Send(string to, string body);
}
public class SignupService {
    private readonly IMailer _mailer;
    public SignupService(IMailer mailer) {
        _mailer = mailer;
    }
    public void Register(string email) {
        _mailer.Send(email, "Welcome");
    }
}
```

```fig
before:  SignupService ---> SmtpMailer

after:   SignupService ---> IMailer
         SmtpMailer    ---> IMailer
         (SmtpMailer implements it)
```

The arrow that pointed at the detail now points at an interface, and the detail points at the interface too. That is the "inversion". A test can pass a `FakeMailer` that records calls in a list, with no mail server at all.

**Dependency injection** (DI) is the technique that makes this work: an object receives its dependencies from outside instead of creating them with `new`. Receiving them as constructor parameters is **constructor injection**. A **DI container** is a library that performs the `new` calls for you; in ASP.NET Core, Microsoft's framework for web applications, you register a pair with `services.AddScoped<IMailer, SmtpMailer>()`. The one place where real classes are chosen is called the **composition root**, usually `Main`.

How to recognise a violation: `new SomeService()` inside business logic; a constructor parameter that is a concrete class; direct calls to `DateTime.Now` or `File.ReadAllText` in logic you want to unit test.

Spoken answer: "Dependency inversion means high-level code depends on an interface rather than on a concrete class. I pass the implementation in through the constructor, so I can swap SQL for a fake in tests without touching the service."

## Coupling, cohesion and the senior answer
Two words sit underneath all five principles. **Coupling** is how much one class knows about another; you want it low, so a change in one does not ripple into the other. **Cohesion** is how closely the things inside one class belong together; you want it high. S and I raise cohesion. O, L and D lower coupling.

```fig
S  one reason to change
   smell: "and" in the class summary
O  add code, do not edit code
   smell: switch on a type code
L  subtypes keep the base's promises
   smell: override that throws
I  small role interfaces
   smell: NotSupportedException
D  depend on abstractions
   smell: new Service() inside logic
```

At senior level "explain SOLID" is not a recitation test. Reports from candidates suggest interviewers listen for a concrete example and a trade-off. A shape that works for each letter: one sentence of definition, one violation you have seen, what you changed, and what the change cost.

The cost is real, and saying so is part of a strong answer. Every interface is one more file and one more hop when reading the code. An interface with a single implementation that no test replaces is indirection with no benefit. Five tiny classes can be harder to follow than one clear 60-line class.

A sentence worth having ready: "I do not add the abstraction up front. I add it when the second implementation or the first test fake shows up, because by then I know where the change really is."
