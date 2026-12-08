# Algo Interview Workout for Windows

The Grind part of AlgoReps as a native Windows app (WPF, .NET). It reads the same problems
as the Mac app (`../Interviewer/Resources/Content`).

## Run it

**Download (nothing to install):** get `AlgoInterviewWorkout-windows-x64.zip` from the
[latest release](https://github.com/qtuner/AlgoInterviewWorkout/releases/latest), unzip it anywhere and
run `AlgoReps.exe`. Windows SmartScreen may warn because the app isn't code-signed: choose
*More info → Run anyway*.

**Or run from source** with the [.NET 11 SDK](https://dot.net):

```powershell
git clone https://github.com/qtuner/AlgoInterviewWorkout.git
cd AlgoInterviewWorkout\windows
dotnet run --project src\AlgoReps.Windows
```

**Then, in the app:**

1. **Settings** to connect your own Claude account, either way:
   - **Claude Code (your Claude plan)**: install Claude Code with the native installer
     (https://code.claude.com) and sign in once by running `claude` in a terminal. Checks
     then count against your Claude subscription's usage limits; no API key needed. The app
     looks for `claude.exe` on the PATH and in `%USERPROFILE%\.local\bin`.
   - or paste an **Anthropic API key** (pay per check; stored encrypted for your Windows
     account).
2. Optionally **Set interview date**, then **Let Claude pick the problems**: one call reads
   the whole catalogue and what you've done and lays out the days until the interview.
   Without a date you get a standard 14-day plan.
3. For the ▶ Run button (F5) and the **Scratchpad** (a second window for trying C#:
   collections, arrays, LINQ, with starter snippets), install the .NET 11 SDK; the app says so
   in Settings if it's missing. Everything else works without it.

The app follows Windows' light or dark mode; **Settings → Appearance** sets one or the other.
Your progress is saved in `%APPDATA%\AlgoReps`.

## Keys

| Key | Does |
|---|---|
| F5 | Run the editor (in a problem or the Scratchpad) |
| Ctrl+Shift+/ | Comment out notes (lines that aren't C#) |
| Alt+← | Back |
| Tab / Shift+Tab | Indent / outdent four spaces |

## Layout

- `src/AlgoReps.Core`: the plan, prompts, Claude clients (API and Claude Code), the C# runner
  and saved progress. No UI; builds and tests on any OS.
- `src/AlgoReps.Windows`: the WPF screens, written in C# (no XAML beyond `App.xaml`).
- `tests/AlgoReps.Core.Tests`: `dotnet test tests/AlgoReps.Core.Tests`.

The app compiles on macOS and Linux too (`EnableWindowsTargeting`), but only runs on Windows.
