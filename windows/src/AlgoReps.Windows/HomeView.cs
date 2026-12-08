using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using AlgoReps.Core;

namespace AlgoReps.Windows;

/// Grind home: the interview date, the next problem, and the plan's days.
sealed class HomeView : ScrollViewer, IRefreshable
{
    static AppState App => AppState.Current;

    public HomeView()
    {
        VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
        Refresh();
    }

    public void Refresh()
    {
        var page = new StackPanel { Margin = new Thickness(24, 8, 24, 24), MaxWidth = 1000 };
        var days = App.Days;

        var top = new StackPanel();
        top.Children.Add(InterviewRow(days));
        top.Children.Add(NextCard());
        top.Children.Add(Ui.Line(
            Ui.Button($"All problems ({App.Content.ProblemCount})", () => MainWindow.Shared.Show(new AllProblemsView(), "All problems")),
            Ui.Button("Notebook", () => MainWindow.Shared.Show(new NotebookView(), "Notebook"),
                      tooltip: "Your code and Claude's feedback, for review"),
            Ui.Button("C# cheat sheet", () => MainWindow.Shared.Show(new CheatSheetView(), "C# cheat sheet"),
                      tooltip: "Arrays and collections: read before you start"),
            Ui.Button("Scratchpad", ScratchWindow.Open,
                      tooltip: "A second window to try C# in: collections, arrays, LINQ. Compiles and runs (F5)")).Margin(0, 10, 0, 0));
        if (App.Claude is null)
            top.Children.Add(Ui.Caption("Claude isn't connected yet: open Settings to use Claude Code or an API key.").Margin(0, 6, 0, 0));
        page.Children.Add(Ui.Card(top, 20));

        var today = GrindDay.Today(days, AppState.Today);
        foreach (var day in days)
        {
            var header = Ui.Heading($"{day.Label} · {day.Title}", 15).Margin(0, 12, 0, 6);
            if (day == today) header.Inlines.Add(new System.Windows.Documents.Run("   Today") { Foreground = Ui.Accent });
            page.Children.Add(header);
            foreach (var id in day.Problems) page.Children.Add(ProblemRow(id));
        }
        Content = page;
    }

    UIElement InterviewRow(IReadOnlyList<GrindDay> days)
    {
        var s = new StackPanel { Margin = new Thickness(0, 0, 0, 12) };
        if (App.Settings.InterviewDate is { } date)
        {
            var picker = new DatePicker { SelectedDate = date.ToDateTime(TimeOnly.MinValue), Width = 160, Margin = new Thickness(12, 0, 0, 0) };
            picker.SelectedDateChanged += (_, _) =>
            {
                if (picker.SelectedDate is { } d && DateOnly.FromDateTime(d) != App.Settings.InterviewDate)
                {
                    App.SetInterviewDate(DateOnly.FromDateTime(d));
                    Dispatcher.BeginInvoke(Refresh);
                }
            };
            var clear = Ui.Button("Clear", () => { App.SetInterviewDate(null); Refresh(); }, tooltip: "Back to the plan without a date");
            clear.Margin = new Thickness(8, 0, 0, 0);
            s.Children.Add(Ui.Line(Ui.Heading("Interview"), picker, clear));
            var left = date.DayNumber - AppState.Today.DayNumber;
            var when = left > 1 ? $"In {left} days" : left == 1 ? "Tomorrow" : left == 0 ? "Today" : "Passed";
            s.Children.Add(Ui.Caption($"{when} · {days.Sum(d => d.Problems.Count)} problems over {days.Count} days. Changing the date re-plans from today; your work is kept."));
            s.Children.Add(ClaudePlanRow());
        }
        else
        {
            s.Children.Add(Ui.Heading("Interview date (optional)"));
            s.Children.Add(Ui.Caption($"Without a date this is a {App.Content.Blocks?.DaysWithoutDate ?? 14}-day plan, about {App.Content.Blocks?.PerDay ?? 6} problems a day, covering every topic. With a date, the problems are spread over the days until then, and Claude can pick the best ones for the time you have.").Margin(0, 2, 0, 6));
            s.Children.Add(Ui.Line(Ui.Button("Set interview date", () =>
            {
                App.SetInterviewDate(AppState.Today.AddDays(14));
                Refresh();
            }, primary: true)));
        }
        return s;
    }

    /// Under the date: Claude's plan, the button to ask for one, or why it can't be asked.
    UIElement ClaudePlanRow()
    {
        var s = new StackPanel { Margin = new Thickness(0, 8, 0, 0) };
        if (App.Planning)
        {
            s.Children.Add(Ui.Caption("Claude is picking the problems for your days…"));
            return s;
        }
        if (App.AiPlanInUse is { } ai)
        {
            var made = ai.Made.ToString("d MMM", CultureInfo.CurrentCulture);
            s.Children.Add(Ui.Text($"Picked by Claude ({ClaudeModels.Short(ai.Model)}, {made})", 12, FontWeights.SemiBold, Ui.Accent));
            if (ai.Why.Length > 0) s.Children.Add(Ui.Caption(ai.Why));
            s.Children.Add(Ui.Line(
                Ui.Button("Pick again", PlanWithClaude, tooltip: "Ask Claude for a fresh plan, counting what you've done since"),
                Ui.Button("Standard plan", () => { App.ClearAiPlan(); Refresh(); }, tooltip: "Back to the app's own order")).Margin(0, 6, 0, 0));
        }
        else if (App.Claude is null)
        {
            s.Children.Add(Ui.Caption("Connect Claude in Settings and it can pick the best problems for the days you have."));
        }
        else
        {
            s.Children.Add(Ui.Line(Ui.Button("Let Claude pick the problems", PlanWithClaude, primary: true,
                tooltip: "One Claude call: it reads the whole catalogue and what you've done, and chooses the problems for each day")));
        }
        if (App.PlanningError is { } error) s.Children.Add(Ui.Text(error, 12, color: Ui.Bad).Margin(0, 4, 0, 0));
        return s;
    }

    async void PlanWithClaude()
    {
        var call = App.PlanWithClaudeAsync();   // sets Planning before its first await
        Refresh();                              // so this shows the busy line
        await call;
        Refresh();
    }

    static UIElement NextCard()
    {
        if (App.NextProblem() is not { } id || App.Content.Find(id) is not { } p)
            return Ui.Caption("Every problem on the list is done. Redo any that needed help, or pick one from All problems.");
        var stack = new StackPanel();
        stack.Children.Add(Ui.Text(App.Record(id)?.InProgress == true ? "Next: carry on where you left off" : "Next problem", 12, FontWeights.SemiBold, Ui.Accent));
        stack.Children.Add(Ui.Text(p.Problem.Title, 20, FontWeights.SemiBold));
        stack.Children.Add(Ui.Caption($"{p.Problem.Difficulty} · {p.Topic.Title}"));
        stack.Children.Add(Ui.Caption("Write it in the editor like the interview: no autocomplete. Try 20 minutes before the hint."));
        var b = new Button { Content = stack, HorizontalContentAlignment = HorizontalAlignment.Left, Padding = new Thickness(14, 10, 14, 10) };
        b.Click += (_, _) => MainWindow.Shared.OpenProblem(id);
        return b;
    }

    static UIElement ProblemRow(string id)
    {
        var p = App.Content.Find(id);
        var r = App.Record(id);
        var (glyph, color) = Ui.Mark(r);
        var caption = string.Join(" · ", new[] { p?.Problem.Difficulty, p?.Topic.Title, Ui.Status(r) }.Where(x => !string.IsNullOrEmpty(x)));
        return Ui.Row(glyph, color, p?.Problem.Title ?? id, caption, () => MainWindow.Shared.OpenProblem(id));
    }
}
