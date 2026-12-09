# Algo Interview Workout

**Practise coding interviews the way they actually run, with Claude as your interviewer.**

Algo Interview Workout is a desktop app for **Windows** and **Mac** for preparing for the
coding rounds of a software engineering interview in C#. Its core is **Grind**: pick a
problem, talk it through step by step in a plain editor, write the code, and get an
interviewer's verdict on every step from Claude. Give it your interview date and Claude
picks the problems for each day you have left.

**It runs on your own Claude account:** sign in with your Claude subscription through
Claude Code, or paste an Anthropic API key. See [Connect Claude](#connect-claude).

![A Grind problem on the Mac in Rehearsal mode: every step's script in the editor as a numbered note, and under each step what the interviewer is listening for](docs/screenshots/grind-problem.png)

## Try it on Windows in two minutes

1. Download `AlgoInterviewWorkout-windows-x64.zip` from the
   [latest release](https://github.com/qtuner/AlgoInterviewWorkout/releases/latest), unzip it anywhere
   and run `AlgoReps.exe`. Nothing else to install. (SmartScreen may warn because the app
   isn't code-signed: *More info → Run anyway*.)
2. Click **Settings** and connect Claude with your subscription or an API key (see
   [Connect Claude](#connect-claude) below).
3. Optionally **Set interview date** and **Let Claude pick the problems**. Open the next
   problem and start writing.

The ▶ Run button (F5) compiles your editor with the [.NET 11 SDK](https://dot.net) when it
is installed; everything else works without it. Details and keyboard shortcuts:
[`windows/README.md`](windows/README.md). To build from source instead:

```powershell
git clone https://github.com/qtuner/AlgoInterviewWorkout.git
cd AlgoInterviewWorkout\windows
dotnet run --project src\AlgoReps.Windows
```

## Connect Claude

Claude is the interviewer, so the app needs your Claude account. It has none of its own and
nothing is billed through it. Pick one in **Settings → Where Claude runs**:

| | **Claude Code (your Claude plan)** | **API key (pay per check)** |
|---|---|---|
| You need | A Claude subscription that includes Claude Code (Pro or Max, for example) and [Claude Code](https://code.claude.com) installed. Run `claude` once in a terminal to sign in. | An Anthropic API key from [console.anthropic.com](https://console.anthropic.com) |
| What it costs | Nothing extra: checks count against your plan's usage limits | API credits on your Anthropic account. Haiku, the default model, costs a fraction of a cent per check. |
| How it connects | The app runs the `claude` program on your computer, signed in as you | The app calls the Anthropic API with your key, stored encrypted for your Windows account (Keychain on the Mac) |

Without either, the plan, the editor, ▶ Run, hints and solutions still work, and **Copy for
chatbot** puts the problem, the steps and your editor on the clipboard to paste into any
chatbot. Claude's verdicts, code reviews and problem picks need one of the two.

## Grind: the main feature

Interviewers grade more than the final code. They listen for whether you restated the
problem, asked the right questions, worked an example, gave the brute force and its cost,
named the pattern, traced your code and checked edge cases. Grind practises all of that.

**How a problem works**

1. **Write what you'd say.** The left panel lists the steps of a good coding round
   (restate, clarify, work the example, brute force, pattern, cost, code, trace, edge
   cases, wrap up). Write a short note for each step in the editor, then your C# solution.
2. **Claude judges each step** like an interviewer listening to you: **Good**, **Almost**
   or **Missing**, with one thing to fix and a sentence you could have said instead. Check
   one step or all of them at once, and ask follow-up questions under any verdict.
3. **Run your code.** ▶ Run compiles and runs the editor with the .NET SDK and shows the
   output, the compiler errors or the exception with its line. **Comment out notes** turns
   your step notes into `//` comments so the whole editor compiles.
4. **Finish with a code review.** "I'm done" asks Claude to review the code as an
   interviewer would: does it compile, is it correct, what does it cost, which edge cases
   does it miss.

**Scratchpad** opens a second window with a loose editor that compiles and runs: try a
`Dictionary`, a `HashSet`, `Array.Sort` or a LINQ query beside the problem, starting from one
of the built-in snippets for arrays, lists, dictionaries, sets, stacks and queues, strings,
LINQ and recursion. What you type there is kept.

**Rehearsal mode**, for a problem you've never seen: one button has Claude write what to say
out loud for all 10 steps into the editor as numbered notes, with the reference solution under
step 7, and under each step a line on what the interviewer is listening for. Read it aloud,
then ask about any detail. **Show me what to say** on a single step does the same one step at
a time, so you can think first and get spoon-fed only where you're stuck. Rehearsals are
marked as such in the notebook, so they're never graded as your own work.

Hints and full solutions (with a trace and the complexity reasoning) are one click away, but
only when you ask for them, and the hint toggles off again. Claude is told not to give away
the pattern until you have seen the hint. A timer (with pause) keeps you honest. A **Text
size** slider in Settings makes every word in the app bigger, code included.

**A plan for the days you have**

![The Grind list on the Mac: the optional interview date, the next problem, and today's problems](docs/screenshots/grind-plan.png)

The interview date is optional. Without one, Grind gives you a 14-day plan, about six
problems a day, taken from every topic in turn so it still covers hash maps, sliding
windows, trees, graphs, backtracking and dynamic programming. Set a date and the problems
are spread over the days until then.

With a date set, **Let Claude pick the problems** makes one Claude call with the whole
catalogue, the app's hand-picked classics and your record so far (what you've completed,
how long it took, what's half done). Claude lays out each day: classics first, every
pattern group covered, related patterns on adjacent days, a lighter last day for review,
and a repeat of anything that took you several sessions. The plan is checked before it is
used (only real problem ids, each once) and you can go back to the standard plan or ask
again at any time. Change the date and it re-plans from today; your work on each problem
is kept.

**Every problem, any time**

![All problems, searchable, by topic](docs/screenshots/all-problems.png)

All 442 problems across 37 topics are under **All problems**, searchable by title, topic or
LeetCode number and filterable by difficulty.

**Everything is kept for review.** The **Notebook** saves every session: your code,
Claude's verdict on each step, the code review, and your follow-up questions with their
answers. Copy it all as Markdown, or click **Analyze my mistakes**, which opens a Claude Code
session that reads your whole notebook, names your most common mistakes and quizzes you on
them.

## Mac

The Mac app is the original (SwiftUI, Mac Catalyst).

### Requirements

- macOS with **Xcode 26** or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- For Claude's feedback: **Claude Code** on the Mac ([install](https://code.claude.com)), or
  an **Anthropic API key** entered in Settings. See [Connect Claude](#connect-claude).
- For ▶ Run on the Mac: the **.NET SDK** (`brew install dotnet`). Optional.

### Build

```sh
git clone https://github.com/qtuner/AlgoInterviewWorkout.git
cd AlgoInterviewWorkout
xcodegen generate          # creates AlgoReps.xcodeproj from project.yml
```

**Mac, no Apple account needed:**

```sh
xcodebuild -project AlgoReps.xcodeproj -scheme AlgoReps \
  -destination 'platform=macOS,variant=Mac Catalyst' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
open build/Build/Products/Debug-maccatalyst/AlgoReps.app
```

**Building from Xcode:** copy `Config/Local.example.xcconfig` to
`Config/Local.xcconfig` and set your team id and a bundle id of your own (a free Apple
account works). Then run `xcodegen generate` again, open `AlgoReps.xcodeproj` and run the
**AlgoReps** scheme. `Local.xcconfig` is git-ignored.

### First run

1. Connect Claude: **⋯ → Settings**, then either choose **Claude Code (your Claude plan)**
   under *Where Claude runs* (Mac, when Claude Code is installed) or paste an API key.
2. Open **Grind**. Optionally tap **Set interview date**, then **Let Claude pick the problems**.
3. Open the next problem and start writing.

## Your data

Everything stays on your computer. On Windows, progress is a JSON file in `%APPDATA%\AlgoReps`
and the API key is encrypted for your Windows account. On the Mac, progress is in the app's
Application Support folder (`~/Library/Application Support/<bundle id>/`) and the key is in
the Keychain (or a file only your user can read in that same folder). The app talks only to
the Anthropic API, or runs the `claude` and `dotnet` programs on your computer.

## Content

The problems are JSON in `Interviewer/Resources/Content/`, written for C#, and shared by the
Windows and Mac apps. `Tools/CONTENT_GUIDE.md` explains the format and the rules, and
`python3 Tools/validate_content.py` checks every file. The content was written while
preparing for a senior engineer loop at a large tech company.

Problems are described in original words. Where a problem is a well-known classic, its
LeetCode number is given so you can also submit it there.

## Development

The bundle id, assemblies and data folders still carry the project's earlier
name, **AlgoReps**; the product is Algo Interview Workout.

**Windows** (`windows/`): `src/AlgoReps.Core` is the plan, the prompts, the Claude clients
(API and Claude Code), the C# runner and saved progress, with no UI, so it builds and tests
on any OS; `src/AlgoReps.Windows` is the WPF app. `dotnet test windows/tests/AlgoReps.Core.Tests`
runs the tests. Every push that touches the Windows app builds it and takes screenshots on
GitHub Actions; pushing a `v*` tag publishes a release with the zip.

**Apple** (`Interviewer/`, the project's original folder name): `Features/Grind/` holds the
Grind screens, `Services/Tutor.swift` and `Services/GrindPicker.swift` the prompts sent to
Claude, `Services/ClaudeClient.swift` and `Services/ClaudeCLI.swift` the API and Claude Code
clients, `Services/CSharpRunner.swift` the Run button, and `Models/Grind.swift` the plan.

```sh
xcodebuild -project AlgoReps.xcodeproj -scheme AlgoReps \
  -destination 'platform=macOS,variant=Mac Catalyst' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO test -only-testing:AlgoRepsTests
```

The prompts and the plan rules are kept word for word the same in both apps
(`Prompts.cs` ↔ `Tutor.swift`, `GrindPicker.cs` ↔ `GrindPicker.swift`).

## License

MIT. See [LICENSE](LICENSE).
