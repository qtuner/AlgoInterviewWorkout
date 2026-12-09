using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using AlgoReps.Core;

namespace AlgoReps.Windows;

/// One problem, interview style: what to say on the left, the statement and a plain editor in
/// the middle, and the solution or the code review on the right when asked for.
sealed class ProblemView : Grid
{
    static AppState App => AppState.Current;

    readonly GrindSession _session;
    GrindWork Work => _session.Work;
    Problem P => _session.Problem;

    // Layout
    readonly StackPanel _steps = new() { Margin = new Thickness(16, 8, 12, 16) };
    readonly StackPanel _statement = new() { Margin = new Thickness(16, 8, 16, 8) };
    readonly CodeEditorBox _editor = new();
    readonly StackPanel _runPanel = new();
    readonly StackPanel _side = new() { Margin = new Thickness(12, 8, 16, 16) };
    readonly ScrollViewer _sideScroll;
    readonly DockPanel _bar = new() { Margin = new Thickness(12, 6, 12, 6) };
    readonly Border _offer = new() { Padding = new Thickness(16, 6, 16, 6) };

    // State on screen only
    bool _finished;
    bool _checkingAll;
    string? _checkAllError;
    readonly HashSet<int> _checking = [];
    readonly HashSet<int> _expanded = [];
    readonly Dictionary<int, string> _stepErrors = [];
    readonly HashSet<List<Message>> _asking = new(ReferenceEqualityComparer.Instance);
    readonly Dictionary<List<Message>, string> _askErrors = new(ReferenceEqualityComparer.Instance);
    /// Half-typed follow-up questions, kept across re-renders (opening a step rebuilds every card).
    readonly Dictionary<List<Message>, string> _askDrafts = new(ReferenceEqualityComparer.Instance);
    /// True while ShowCode puts text in the editor, so the starter isn't taken for the learner's work.
    bool _loading;
    bool _reviewing;
    string? _reviewError;
    bool _running;
    RunResult? _runResult;
    /// The hint card is on screen (a toggle; Work.Hinted only records that it was ever seen).
    bool _showHint;
    bool _rehearsing;
    string? _rehearsalError;
    readonly HashSet<int> _showing = [];
    (string Before, string After)? _notesUndo;

    // Clock
    readonly DispatcherTimer _tick = new() { Interval = TimeSpan.FromSeconds(1) };
    readonly DispatcherTimer _saveSoon = new() { Interval = TimeSpan.FromSeconds(1) };
    readonly DateTime _started = DateTime.Now;
    DateTime? _pausedAt;
    TimeSpan _pausedTotal;
    DateTime _lastToggle = DateTime.MinValue;
    readonly TextBlock _clock = Ui.Text("0:00", 14, wrap: false);
    readonly Button _pause = new() { Content = "⏸", Padding = new Thickness(8, 2, 8, 2), Margin = new Thickness(6, 0, 0, 0) };

    public ProblemView(string problemId)
    {
        var (problem, topic) = App.Content.Find(problemId)!.Value;
        _session = new GrindSession(problem, topic, App.Store, App.TopicTitle);

        RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        RowDefinitions.Add(new RowDefinition());
        RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(400) });
        ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star), MinWidth = 400 });
        ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        // Offer to continue the last session.
        SetColumnSpan(_offer, 3);
        Children.Add(_offer);

        var left = new ScrollViewer { Content = _steps, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        SetRow(left, 1);
        Children.Add(left);

        var center = new Grid();
        center.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        center.RowDefinitions.Add(new RowDefinition());
        center.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        var statement = new ScrollViewer { Content = _statement, MaxHeight = 260, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        center.Children.Add(statement);
        ShowCode();
        SetRow(_editor, 1);
        center.Children.Add(_editor);
        SetRow(_runPanel, 2);
        center.Children.Add(_runPanel);
        SetRow(center, 1);
        SetColumn(center, 1);
        Children.Add(center);

        _sideScroll = new ScrollViewer { Content = _side, Width = 460, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        SetRow(_sideScroll, 1);
        SetColumn(_sideScroll, 2);
        Children.Add(_sideScroll);

        var barBorder = new Border { Child = _bar, BorderThickness = new Thickness(0, 1, 0, 0) };
        barBorder.SetResourceReference(Border.BorderBrushProperty, "CardStrokeColorDefaultBrush");
        SetRow(barBorder, 2);
        SetColumnSpan(barBorder, 3);
        Children.Add(barBorder);

        _editor.TextChanged += (_, _) =>
        {
            if (_loading || Work.Code == _editor.Text) return;
            Work.Code = _editor.Text;
            _stepErrors.Clear();
            Resume();
            _saveSoon.Stop();
            _saveSoon.Start();
        };
        _saveSoon.Tick += (_, _) => { _saveSoon.Stop(); _session.Save(); };
        _tick.Tick += (_, _) => UpdateClock();
        _tick.Start();
        _pause.Click += (_, _) => TogglePause();
        _pause.ToolTip = "Pause the clock";
        // While paused, any click starts the clock again.
        PreviewMouseDown += (_, e) => { if (!IsInside(e.OriginalSource as DependencyObject, _pause)) Resume(); };
        PreviewKeyDown += OnKey;
        Loaded += (_, _) => _editor.Focus();

        OpenStepsToFix();
        RenderAll();
    }

    /// Puts the work's code in the editor; a new problem gets the starter comments, with the
    /// caret at the end of step 1 so the learner can type the restatement straight away.
    void ShowCode()
    {
        _loading = true;
        try
        {
            if (!GrindWork.IsBlank(Work.Code)) { _editor.Text = Work.Code; return; }
            _editor.Text = GrindWork.Starter;
            _editor.CaretIndex = GrindWork.Starter.IndexOf(Environment.NewLine, StringComparison.Ordinal);
        }
        finally { _loading = false; }
    }

    /// Screenshots: types code into the editor as if the learner had.
    internal void TypeCode(string code) => _editor.Text = code;

    /// Saves and stops the clock; called when the screen goes away.
    public void Leave()
    {
        _tick.Stop();
        _saveSoon.Stop();
        _session.Save();
    }

    void RenderAll()
    {
        RenderOffer();
        RenderSteps();
        RenderStatement();
        RenderRun();
        RenderSide();
        RenderBar();
    }

    static bool IsInside(DependencyObject? element, DependencyObject container)
    {
        for (var e = element; e is not null; e = e is Visual or System.Windows.Media.Media3D.Visual3D ? VisualTreeHelper.GetParent(e) : LogicalTreeHelper.GetParent(e))
            if (e == container) return true;
        return false;
    }

    void OnKey(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.F5) { RunCode(); e.Handled = true; }
        else if (e.Key == Key.Oem2 && Keyboard.Modifiers == (ModifierKeys.Control | ModifierKeys.Shift)) { CommentOutNotes(); e.Handled = true; }
    }

    // MARK: Claude calls

    async Task Ask(Func<IClaude, Task> call, Action<string?> setError)
    {
        if (App.Claude is not { } claude) { setError("Connect Claude in Settings first."); return; }
        setError(null);
        try { await call(claude); }
        catch (ClaudeException e) { setError(e.Message); }
        catch (Exception e) { setError(e.Message); }
    }

    async void CheckStep(int i)
    {
        if (App.Claude is null)
        {
            // Without Claude the check mark just ticks.
            var s = _session.Step(i);
            s.Ticked = !s.Ticked;
            _session.Save();
            RenderSteps();
            return;
        }
        if (GrindWork.IsBlank(Work.Code)) { _stepErrors[i] = "Write something for this step in the editor first."; RenderSteps(); return; }
        _checking.Add(i);
        RenderSteps();
        await Ask(c => _session.CheckStepAsync(c, i), e => { if (e is null) _stepErrors.Remove(i); else _stepErrors[i] = e; });
        _checking.Remove(i);
        _expanded.Add(i);
        RenderSteps();
    }

    async void CheckAll()
    {
        if (GrindWork.IsBlank(Work.Code)) { _checkAllError = "Write your notes and code in the editor first."; RenderSteps(); return; }
        _checkingAll = true;
        RenderSteps();
        await Ask(c => _session.CheckAllAsync(c), e => _checkAllError = e);
        _checkingAll = false;
        OpenStepsToFix();
        RenderSteps();
    }

    /// Rehearsal mode: Claude writes every step's script into the editor, over the reference
    /// solution. Asks first when there is work to replace.
    async void Rehearse()
    {
        if (_rehearsing || App.Claude is null) return;
        if (!GrindWork.IsBlank(Work.Code) || Work.Steps.Count > 0)
        {
            var answer = MessageBox.Show(
                "Rehearsal mode rewrites the editor and every step with Claude's model answers. Your notes and verdicts here are replaced. Earlier completed sessions are kept.",
                "Replace what's in the editor?", MessageBoxButton.YesNo, MessageBoxImage.Question);
            if (answer != MessageBoxResult.Yes) return;
        }
        _rehearsing = true;
        _rehearsalError = null;
        RenderBar();
        RenderSteps();
        await Ask(c => _session.RehearseAsync(c), e => _rehearsalError = e);
        _rehearsing = false;
        if (_rehearsalError is null)
        {
            _finished = false;
            _notesUndo = null;
            _runResult = null;
            _expanded.Clear();
            for (var i = 0; i < Steps.Talk.Count; i++) _expanded.Add(i);
            ShowCode();
        }
        RenderAll();
    }

    /// "Show me what to say": one step of the rehearsal at a time.
    async void ShowMe(int i)
    {
        if (_showing.Contains(i) || App.Claude is null) return;
        _showing.Add(i);
        RenderSteps();
        await Ask(c => _session.RehearseStepAsync(c, i), e => { if (e is null) _stepErrors.Remove(i); else _stepErrors[i] = e; });
        _showing.Remove(i);
        if (!_stepErrors.ContainsKey(i)) ShowCode();
        _expanded.Add(i);
        RenderSteps();
        RenderStatement();
    }

    async void AskFollowUp(List<Message> thread, string question, Action render)
    {
        if (question.Trim().Length == 0) return;
        _asking.Add(thread);
        render();
        await Ask(c => _session.AskAsync(c, thread, question.Trim()), e =>
        {
            if (e is null) { _askErrors.Remove(thread); _askDrafts.Remove(thread); }
            else _askErrors[thread] = e;
        });
        _asking.Remove(thread);
        render();
    }

    // MARK: Steps

    /// Opens the steps Claude said need work (Almost or Missing), so they're seen first.
    void OpenStepsToFix()
    {
        foreach (var (i, s) in Work.Steps)
            if (s.Verdict is Verdict.Almost or Verdict.Missing) _expanded.Add(i);
    }

    void RenderSteps()
    {
        _steps.Children.Clear();
        _steps.Children.Add(Ui.Heading(Work.Rehearsal ? "What to say: rehearsal" : "What to say", 17));
        _steps.Children.Add(Ui.Caption(Work.Rehearsal
            ? "Each step's script is in the editor as a numbered note. Read it out loud. Under each step is what the interviewer is listening for; ask about any detail below it."
            : App.Claude is null
            ? "Write each step in the editor as notes or comments, then tick it. Connect Claude in Settings to have each step judged like an interviewer would."
            : "Write each step in the editor, as notes or comments, then check it: Claude reads the editor and judges that step like an interviewer.").Margin(0, 2, 0, 8));
        if (_rehearsalError is { } rehearsalError) _steps.Children.Add(Ui.Text(rehearsalError, 12, color: Ui.Bad));
        if (App.Claude is not null)
        {
            var all = Ui.Button(_checkingAll ? "Checking all steps…" : "Check all steps", CheckAll, primary: true,
                                tooltip: "One call judges every step from the editor");
            all.IsEnabled = !_checkingAll;
            _steps.Children.Add(Ui.Line(all));
            if (_checkAllError is { } err) _steps.Children.Add(Ui.Text(err, 12, color: Ui.Bad));
        }
        for (var i = 0; i < Steps.Talk.Count; i++) _steps.Children.Add(StepCard(i));
    }

    /// One step as a compact row (status, title, chevron); click it to open the hint, the
    /// Check button and Claude's verdict underneath.
    UIElement StepCard(int i)
    {
        var (title, detail) = Steps.Talk[i];
        var s = Work.Steps.GetValueOrDefault(i);
        var open = _expanded.Contains(i) || _checking.Contains(i) || _stepErrors.ContainsKey(i);
        var (label, color) = Ui.VerdictLabel(s?.Verdict);
        var panel = new StackPanel { Margin = new Thickness(0, 0, 0, 2) };

        // The row: ○ until the step is ticked; then ✓ ! ✗ for Claude's verdict, or ● when ticked by hand.
        var (mark, markColor) = s is not { Ticked: true } ? ("○", Ui.Secondary) : s.Verdict switch
        {
            Verdict.Good => ("✓", Ui.Good), Verdict.Almost => ("!", Ui.Warn), Verdict.Missing => ("✗", Ui.Bad),
            _ => ("●", Ui.Good),
        };
        var glyph = Ui.Text(mark, 15, FontWeights.Bold, markColor, wrap: false);
        glyph.Width = 22;
        glyph.TextAlignment = TextAlignment.Center;
        glyph.Margin = new Thickness(0, 0, 8, 0);
        var chevron = Ui.Text(open ? "" : "", 11, color: Ui.Secondary, wrap: false);
        chevron.FontFamily = Ui.Icons;
        chevron.VerticalAlignment = VerticalAlignment.Center;
        var row = new DockPanel();
        DockPanel.SetDock(glyph, Dock.Left);
        DockPanel.SetDock(chevron, Dock.Right);
        row.Children.Add(glyph);
        row.Children.Add(chevron);
        row.Children.Add(Ui.Text($"{i + 1}. {title}", 14, FontWeights.SemiBold, wrap: false));
        var header = new Border
        {
            Child = row, Padding = new Thickness(6, 7, 8, 7), CornerRadius = new CornerRadius(6),
            Cursor = Cursors.Hand, Background = Brushes.Transparent,
            ToolTip = s?.Verdict is null ? detail : s.Feedback is { } fb ? $"{label}: {fb}" : label,
        };
        header.MouseEnter += (_, _) => header.SetResourceReference(Border.BackgroundProperty, "SubtleFillColorSecondaryBrush");
        header.MouseLeave += (_, _) => header.Background = Brushes.Transparent;
        header.MouseLeftButtonUp += (_, _) =>
        {
            // An "open" forced by an error closes on the first click instead of toggling.
            if (_stepErrors.Remove(i)) _expanded.Remove(i);
            else if (!_expanded.Remove(i)) _expanded.Add(i);
            RenderSteps();
        };
        panel.Children.Add(header);
        if (!open) return panel;

        var body = new StackPanel { Margin = new Thickness(36, 0, 4, 8) };
        body.Children.Add(Ui.Caption(detail));
        var checkLabel = App.Claude is null
            ? (s is { Ticked: true } ? "Untick" : "Tick")
            : _checking.Contains(i) ? "Checking…" : s?.Feedback is null ? "Check" : "Check again";
        var check = Ui.Button(checkLabel, () => CheckStep(i));
        check.IsEnabled = !_checking.Contains(i) && !_checkingAll && !_showing.Contains(i);
        check.Padding = new Thickness(10, 3, 10, 3);
        var actions = Ui.Line(check).Margin(0, 6, 0, 2);
        if (App.Claude is not null)
        {
            var show = Ui.Button(_showing.Contains(i) ? "Writing…" : "Show me what to say", () => ShowMe(i),
                                 tooltip: "Claude writes this one step's script into the editor, with why the interviewer wants to hear it");
            show.IsEnabled = !_showing.Contains(i) && !_checking.Contains(i) && !_rehearsing;
            show.Padding = new Thickness(10, 3, 10, 3);
            actions.Children.Add(show);
        }
        body.Children.Add(actions);

        if (s?.Feedback is not null || s?.Verdict is not null)
        {
            var box = new StackPanel();
            var verdict = Ui.Text(label, 13, FontWeights.SemiBold, color, wrap: false);
            box.Children.Add(Ui.Line(verdict, Ui.Caption("  " + ClaudeModels.Short(s!.Model))).Margin(0, 0, 0, 2));
            if (s.Feedback is { } f) box.Children.Add(Ui.Selectable(f, size: 13));
            if (s.Suggestion is { } say)
            {
                var sayBox = Ui.Stack(Ui.Text("Try saying", 12, FontWeights.SemiBold), Ui.Selectable(say, size: 13),
                    Ui.Line(Ui.Button("Put in editor", () => PutInEditor(i, say)), Ui.Button("Copy", () => Clipboard.SetText(say))));
                box.Children.Add(Ui.Card(sayBox, 4).Margin(0, 6, 0, 4));
            }
            box.Children.Add(Thread(s.Thread, 2, RenderSteps));
            var verdictCard = Ui.Card(box, 0);
            verdictCard.Padding = new Thickness(10);
            verdictCard.BorderBrush = color;
            body.Children.Add(verdictCard.Margin(0, 4, 0, 0));
        }
        if (_stepErrors.TryGetValue(i, out var error)) body.Children.Add(Ui.Text(error, 12, color: Ui.Bad).Margin(0, 4, 0, 0));
        panel.Children.Add(body);
        return panel;
    }

    /// Follow-up questions and answers under a piece of feedback, and a box to ask another.
    UIElement Thread(List<Message> thread, int shownElsewhere, Action render)
    {
        var panel = new StackPanel { Margin = new Thickness(0, 4, 0, 0) };
        if (thread.Count < 2) return panel;
        foreach (var m in thread.Skip(shownElsewhere))
        {
            if (m.Role == "user")
                panel.Children.Add(Ui.Text(m.Content.Replace(Prompts.FollowUpMarker, ""), 13, FontWeights.SemiBold).Margin(0, 6, 0, 2));
            else
                panel.Children.Add(Ui.Selectable(m.Content, size: 13).Margin(12, 0, 0, 0));
        }
        if (App.Claude is null) return panel;
        var input = new TextBox { MinWidth = 200, Padding = new Thickness(6, 3, 6, 3), Margin = new Thickness(0, 6, 8, 0) };
        input.Text = _askDrafts.GetValueOrDefault(thread, "");
        input.TextChanged += (_, _) => { if (input.Text.Length == 0) _askDrafts.Remove(thread); else _askDrafts[thread] = input.Text; };
        var busy = _asking.Contains(thread);
        input.IsEnabled = !busy;
        var send = Ui.Button(busy ? "Asking…" : "Ask", () => AskFollowUp(thread, input.Text, render));
        send.IsEnabled = !busy;
        send.Margin = new Thickness(0, 6, 0, 0);
        input.KeyDown += (_, e) => { if (e.Key == Key.Return) AskFollowUp(thread, input.Text, render); };
        var line = new DockPanel();
        DockPanel.SetDock(send, Dock.Right);
        line.Children.Add(send);
        line.Children.Add(input);
        panel.Children.Add(Ui.Caption("Ask about this:").Margin(0, 6, 0, 0));
        panel.Children.Add(line);
        if (_askErrors.TryGetValue(thread, out var err)) panel.Children.Add(Ui.Text(err, 12, color: Ui.Bad));
        return panel;
    }

    /// Writes a suggestion into the editor as that step's `// n.` line, replacing the old one.
    void PutInEditor(int i, string text)
    {
        var n = i + 1;
        var line = $"// {n}. {text}";
        var newline = _editor.Text.Contains("\r\n") ? "\r\n" : "\n";
        var lines = _editor.Text.Length == 0 ? new List<string>() : _editor.Text.Replace("\r\n", "\n").Split('\n').ToList();
        static int? StepNumber(string l)
        {
            var t = l.Trim();
            if (!t.StartsWith("//")) return null;
            var digits = new string(t[2..].TrimStart().TakeWhile(char.IsDigit).ToArray());
            return int.TryParse(digits, out var v) ? v : null;
        }
        var at = lines.FindIndex(l => StepNumber(l) == n);
        if (at >= 0) lines[at] = line;
        else
        {
            var before = lines.FindLastIndex(l => (StepNumber(l) ?? int.MaxValue) < n);
            lines.Insert(before + 1, line);
        }
        _editor.Text = string.Join(newline, lines);
    }

    // MARK: Statement

    void RenderStatement()
    {
        _statement.Children.Clear();
        _statement.Children.Add(Ui.Caption(P.Difficulty + (P.Source is { } src ? " · " + src : "")));
        _statement.Children.Add(Ui.Selectable(Prose.Display(P.Prompt, App.TopicTitle), size: 15).Margin(0, 4, 0, 0));
        if (_showHint)
        {
            var hint = Ui.Stack(Ui.Text("Hint", 13, FontWeights.SemiBold, Ui.Warn), Ui.Selectable(Prose.Display(P.Insight, App.TopicTitle), size: 14));
            _statement.Children.Add(Ui.Card(hint, 0).Margin(0, 10, 0, 0));
        }
    }

    // MARK: Run

    void RenderRun()
    {
        _runPanel.Children.Clear();
        if (CSharpRunner.DotnetPath() is null)
        {
            _runPanel.Children.Add(Ui.Caption("Install the .NET SDK (dot.net) to run your code here.").Margin(12, 6, 12, 6));
            return;
        }
        var run = Ui.Button(_running ? "Running…" : "▶ Run", RunCode, tooltip: "Compile and run the editor (F5). Trace it by hand first.");
        run.IsEnabled = !_running;
        var notes = Ui.Button("Comment out notes", CommentOutNotes, tooltip: "Put // before every line that isn't C#, so the editor compiles (Ctrl+Shift+/)");
        var line = Ui.Line(run, notes).Margin(12, 6, 12, 6);
        if (_notesUndo is { } u && u.After == _editor.Text)
            line.Children.Add(Ui.Button("Undo", () => { _editor.Text = u.Before; _notesUndo = null; RenderRun(); }));
        if (_runResult is { } r && !_running)
        {
            var (text, color) = r.Kind switch
            {
                RunKind.Ran => ($"✓ Ran in {r.Seconds:0.0} s", Ui.Good),
                RunKind.CompileError => ("✗ Doesn't compile", Ui.Bad),
                RunKind.Crashed => ($"✗ Crashed (exit {r.ExitCode})", Ui.Bad),
                RunKind.TimedOut => ("■ Stopped", Ui.Warn),
                _ => ("Couldn't run", Ui.Bad),
            };
            var status = Ui.Text(text, 13, color: color, wrap: false);
            status.VerticalAlignment = VerticalAlignment.Center;
            line.Children.Add(status);
            line.Children.Add(Ui.Button("✕", () => { _runResult = null; RenderRun(); }, tooltip: "Hide the output").Margin(12, 0, 0, 0));
        }
        _runPanel.Children.Add(line);
        if (_runResult is { } result && !_running)
        {
            var output = Ui.Selectable(result.Output.Length == 0 ? "(nothing printed: add a Console.WriteLine that calls your method)" : result.Output, mono: true, size: 13);
            output.TextWrapping = TextWrapping.NoWrap;
            if (result.Output.Length == 0) output.Foreground = Ui.Secondary;
            else if (result.Kind != RunKind.Ran) output.Foreground = Ui.Bad;
            _runPanel.Children.Add(new ScrollViewer { Content = output, MaxHeight = 180, Margin = new Thickness(12, 0, 12, 8), HorizontalScrollBarVisibility = ScrollBarVisibility.Auto });
        }
    }

    void RunCode() => _ = RunCodeAsync();

    internal async Task RunCodeAsync()
    {
        if (_running || GrindWork.IsBlank(_editor.Text) || CSharpRunner.DotnetPath() is null) return;
        _running = true;
        RenderRun();
        _runResult = await CSharpRunner.RunAsync(_editor.Text);
        _running = false;
        RenderRun();
    }

    void CommentOutNotes()
    {
        var before = _editor.Text;
        var after = CSharpRunner.CommentOutNotes(before);
        if (after == before) return;
        _editor.Text = after;
        _notesUndo = (before, after);
        RenderRun();
    }

    // MARK: Solution and review

    void RenderSide()
    {
        _side.Children.Clear();
        if (_finished)
        {
            var review = new StackPanel();
            review.Children.Add(Ui.Heading("Code review", 17));
            if (App.Claude is null)
                review.Children.Add(Ui.Caption("Connect Claude in Settings to get an interviewer's review of your code."));
            else if (_reviewing)
                review.Children.Add(Ui.Caption("Asking Claude…"));
            else if (Work.Review is { } text)
            {
                review.Children.Add(Ui.Caption(ClaudeModels.Short(Work.ReviewModel)));
                review.Children.Add(Ui.Selectable(text, size: 14).Margin(0, 4, 0, 0));
                review.Children.Add(Thread(Work.ReviewThread, 2, RenderSide));
                review.Children.Add(Ui.Line(Ui.Button("Review again", RequestReview)));
            }
            if (_reviewError is { } err) review.Children.Add(Ui.Text(err, 12, color: Ui.Bad));
            review.Children.Add(Ui.Line(
                Ui.Button("Keep writing", KeepWriting, tooltip: "Back to the editor; finishing again updates this session"),
                Ui.Button("Next problem", NextProblem, primary: true)).Margin(0, 10, 0, 0));
            _side.Children.Add(Ui.Card(review));
        }
        if (Work.SawSolution)
        {
            var sol = new StackPanel();
            sol.Children.Add(Ui.Heading("Solution", 17));
            sol.Children.Add(Ui.Selectable(Prose.Display(P.Insight, App.TopicTitle), size: 14).Margin(0, 4, 0, 8));
            var code = Ui.Selectable(P.Code, mono: true, size: 13);
            code.TextWrapping = TextWrapping.NoWrap;
            sol.Children.Add(new ScrollViewer { Content = code, HorizontalScrollBarVisibility = ScrollBarVisibility.Auto, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled });
            if (P.Trace is { } trace)
            {
                var t = Ui.Selectable(trace, mono: true, size: 12);
                t.TextWrapping = TextWrapping.NoWrap;
                sol.Children.Add(Ui.Text("Trace", 13, FontWeights.SemiBold).Margin(0, 10, 0, 2));
                sol.Children.Add(new ScrollViewer { Content = t, HorizontalScrollBarVisibility = ScrollBarVisibility.Auto, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled });
            }
            sol.Children.Add(Ui.Text($"Time {P.Time} · space {P.Space}", 13, FontWeights.SemiBold).Margin(0, 10, 0, 2));
            sol.Children.Add(Ui.Selectable(Prose.Display(P.ComplexityWhy, App.TopicTitle), size: 13));
            _side.Children.Add(Ui.Card(sol));
        }
        _sideScroll.Visibility = _side.Children.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    void Finish()
    {
        _session.Finish(ElapsedSeconds());
        _finished = true;
        Pause(true);
        RenderAll();
        if (App.Claude is not null) RequestReview();
    }

    async void RequestReview()
    {
        _reviewing = true;
        RenderSide();
        await Ask(c => _session.ReviewAsync(c), e => _reviewError = e);
        _reviewing = false;
        RenderSide();
    }

    void KeepWriting()
    {
        _finished = false;
        Pause(false);
        RenderAll();
        _editor.Focus();
    }

    void NextProblem()
    {
        Leave();
        if (App.NextProblem() is { } next && next != P.Id && App.Content.Find(next) is { } p)
            MainWindow.Shared.Replace(new ProblemView(next), p.Problem.Title);
        else
            MainWindow.Shared.Back();
    }

    // MARK: Offer to continue

    void RenderOffer()
    {
        if (_session.LastAttempt is { } last && Work.IsEmpty && !_finished)
        {
            var text = Ui.Text($"Last time: completed {last.Date:d MMM} in {Math.Max(1, last.Seconds / 60)} min. Continue it, or start fresh?", 13);
            text.VerticalAlignment = VerticalAlignment.Center;
            text.Margin = new Thickness(0, 0, 12, 0);
            _offer.Child = Ui.Line(text,
                Ui.Button("Continue it", () => { _session.ContinueFrom(last); ShowCode(); _expanded.Clear(); OpenStepsToFix(); _offer.Visibility = Visibility.Collapsed; RenderAll(); }, primary: true),
                Ui.Button("Start fresh", () => _offer.Visibility = Visibility.Collapsed));
            _offer.Visibility = Visibility.Visible;
        }
        else _offer.Visibility = Visibility.Collapsed;
    }

    // MARK: Bottom bar

    void RenderBar()
    {
        _bar.Children.Clear();
        var right = Ui.Line();
        if (App.Claude is not null && !_finished)
        {
            var rehearse = Ui.Button(_rehearsing ? "Writing the rehearsal…" : "Rehearsal mode", Rehearse,
                tooltip: "Claude fills every step with what to say out loud and puts the reference solution in the editor. Read it aloud, then ask about any step.");
            rehearse.IsEnabled = !_rehearsing;
            right.Children.Add(rehearse);
        }
        right.Children.Add(Ui.Button(_showHint ? "Hide the hint" : "Hint", () =>
        {
            _showHint = !_showHint;
            if (_showHint && !Work.Hinted) { Work.Hinted = true; _session.Save(); }
            RenderStatement();
            RenderBar();
        }, tooltip: _showHint ? "Hide the key idea again" : "The key idea, without code"));
        right.Children.Add(Ui.Button(Work.SawSolution ? "Hide the solution" : "Show the solution", () =>
        {
            Work.SawSolution = !Work.SawSolution;
            _session.Save();
            RenderSide();
            RenderBar();
        }));
        if (!_finished) right.Children.Add(Ui.Button("I'm done", Finish, primary: true, tooltip: "Save this session and get a code review"));
        DockPanel.SetDock(right, Dock.Right);
        _bar.Children.Add(right);

        var left = Ui.Line();
        _clock.FontFamily = Ui.Mono;
        _clock.VerticalAlignment = VerticalAlignment.Center;
        left.Children.Add(Ui.Text("⏱ ", 14, wrap: false));
        left.Children.Add(_clock);
        left.Children.Add(_pause);
        var session = Ui.Caption($"Session {_session.SessionNumber}");
        session.VerticalAlignment = VerticalAlignment.Center;
        session.Margin = new Thickness(16, 0, 16, 0);
        left.Children.Add(session);
        if (App.Claude is not null)
        {
            var model = new ComboBox { Width = 150, Margin = new Thickness(0, 0, 6, 0), ToolTip = "Model for the next check. Each feedback shows which model wrote it." };
            foreach (var (id, _) in ClaudeModels.All) model.Items.Add(new ComboBoxItem { Content = ClaudeModels.Short(id), Tag = id });
            model.SelectedItem = model.Items.OfType<ComboBoxItem>().FirstOrDefault(i => (string)i.Tag == App.Settings.Model);
            model.SelectionChanged += (_, _) => { if (model.SelectedItem is ComboBoxItem { Tag: string id }) { App.Settings.Model = id; App.Store.Save(); } };
            left.Children.Add(model);
            var via = Ui.Caption(App.UsingClaudeCode ? "via Claude Code" : "via API key");
            via.VerticalAlignment = VerticalAlignment.Center;
            via.Margin = new Thickness(0, 0, 16, 0);
            left.Children.Add(via);
        }
        Button? copy = null;
        copy = Ui.Button("Copy for chatbot", () =>
        {
            Clipboard.SetText(Prompts.Chatbot(P, GrindWork.WithoutStarter(_editor.Text), Work.Hinted || Work.SawSolution, App.TopicTitle));
            copy!.Content = "Copied: paste it into any chatbot";
        }, tooltip: "The problem, the steps and your editor, ready for ChatGPT, Claude or Gemini");
        left.Children.Add(copy);
        _bar.Children.Add(left);
        UpdateClock();
    }

    // MARK: Clock

    int ElapsedSeconds() => Math.Max(0, (int)((_pausedAt ?? DateTime.Now) - _started - _pausedTotal).TotalSeconds);

    void UpdateClock()
    {
        var s = ElapsedSeconds();
        _clock.Text = $"{s / 60}:{s % 60:00}" + (_pausedAt is not null ? "  Paused" : "");
        _clock.Foreground = _pausedAt is not null ? Ui.Warn : s >= 35 * 60 ? Ui.Bad : s >= 20 * 60 ? Ui.Warn : Ui.Secondary;
        _pause.Content = _pausedAt is null ? "⏸" : "▶";
        _pause.ToolTip = _pausedAt is null ? "Pause the clock" : "Resume the clock";
    }

    void TogglePause()
    {
        if ((DateTime.Now - _lastToggle).TotalSeconds < 0.4) return;
        Pause(_pausedAt is null);
    }

    void Pause(bool pause)
    {
        _lastToggle = DateTime.Now;
        if (pause && _pausedAt is null) _pausedAt = DateTime.Now;
        else if (!pause && _pausedAt is { } at)
        {
            _pausedTotal += DateTime.Now - at;
            _pausedAt = null;
        }
        UpdateClock();
    }

    /// While paused, any click or typing starts the clock again (not after "I'm done").
    void Resume()
    {
        if (_pausedAt is null || _finished || (DateTime.Now - _lastToggle).TotalSeconds < 0.4) return;
        Pause(false);
    }
}
