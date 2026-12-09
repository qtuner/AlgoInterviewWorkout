using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Threading;
using AlgoReps.Core;

namespace AlgoReps.Windows;

/// The scratchpad: a second window with a plain editor that compiles and runs, for trying C#
/// (collections, arrays, LINQ) beside a problem. What's in it is kept between runs of the app.
sealed class ScratchWindow : Window
{
    static AppState App => AppState.Current;
    static ScratchWindow? _open;

    readonly CodeEditorBox _editor = new();
    readonly StackPanel _output = new();
    readonly ComboBox _snippets = new() { Width = 200, Margin = new Thickness(0, 0, 8, 0), ToolTip = "A complete example to start from" };
    readonly Button _run;
    readonly TextBlock _status = Ui.Text("", 13, wrap: false);
    readonly DispatcherTimer _saveSoon = new() { Interval = TimeSpan.FromSeconds(1) };
    bool _running;

    /// Opens the scratchpad, or brings the open one to the front.
    public static void Open() => OpenWindow();

    internal static ScratchWindow OpenWindow()
    {
        if (_open is { } w) { w.Activate(); return w; }
        _open = new ScratchWindow();
        _open.Show();
        return _open;
    }

    ScratchWindow()
    {
        Title = "Scratchpad";
        Width = 960;
        Height = 720;
        MinWidth = 600;
        MinHeight = 400;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;

        _snippets.Items.Add(new ComboBoxItem { Content = "Start from…", IsEnabled = false });
        foreach (var (title, _) in Scratch.Snippets) _snippets.Items.Add(new ComboBoxItem { Content = title });
        _snippets.SelectedIndex = 0;
        _snippets.SelectionChanged += (_, _) =>
        {
            if (_snippets.SelectedIndex < 1) return;
            _editor.Text = Scratch.Snippets[_snippets.SelectedIndex - 1].Code;
            _snippets.SelectedIndex = 0;
            _editor.Focus();
        };

        _run = Ui.Button("▶ Run", Run, primary: true, tooltip: "Compile and run the editor (F5)");
        var clear = Ui.Button("Clear", () => { _editor.Text = ""; _editor.Focus(); });
        _status.VerticalAlignment = VerticalAlignment.Center;
        var bar = Ui.Line(_snippets, _run, clear, _status).Margin(12, 8, 12, 8);
        var hint = Ui.Caption("Top-level statements run as written. System, System.Linq, System.Text and System.Collections.Generic are imported.").Margin(12, 0, 12, 6);

        _editor.Text = App.Settings.ScratchCode ?? Scratch.Starter;
        _editor.TextChanged += (_, _) => { _saveSoon.Stop(); _saveSoon.Start(); };
        _saveSoon.Tick += (_, _) => { _saveSoon.Stop(); Save(); };

        var outputScroll = new ScrollViewer { Content = _output, MaxHeight = 240, Margin = new Thickness(12, 0, 12, 12), HorizontalScrollBarVisibility = ScrollBarVisibility.Auto, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };

        var root = new DockPanel();
        DockPanel.SetDock(bar, Dock.Top);
        DockPanel.SetDock(hint, Dock.Top);
        DockPanel.SetDock(outputScroll, Dock.Bottom);
        root.Children.Add(bar);
        root.Children.Add(hint);
        root.Children.Add(outputScroll);
        _editor.Margin = new Thickness(12, 0, 12, 8);
        root.Children.Add(_editor);
        Content = root;
        AlgoReps.Windows.App.Scale(this);

        PreviewKeyDown += (_, e) => { if (e.Key == Key.F5) { Run(); e.Handled = true; } };
        Loaded += (_, _) => _editor.Focus();
        Closed += (_, _) => { _saveSoon.Stop(); Save(); _open = null; };
        RenderStatus(null);
    }

    void Save()
    {
        var text = _editor.Text;
        App.Settings.ScratchCode = text.Trim().Length == 0 || text == Scratch.Starter ? null : text;
        App.Store.Save();
    }

    void Run() => _ = RunAsync();

    internal async Task RunAsync()
    {
        if (_running || _editor.Text.Trim().Length == 0) return;
        if (CSharpRunner.DotnetPath() is null)
        {
            RenderStatus(new RunResult(RunKind.Failed, "Install the .NET SDK (dot.net) and restart the app to run code here."));
            return;
        }
        _running = true;
        _run.IsEnabled = false;
        _status.Text = "Compiling…";
        _status.Foreground = Ui.Secondary;
        _output.Children.Clear();
        // Its own folder, so a run here never collides with the problem editor's.
        var result = await CSharpRunner.RunAsync(_editor.Text, CSharpRunner.ScratchFolder);
        _running = false;
        _run.IsEnabled = true;
        RenderStatus(result);
    }

    void RenderStatus(RunResult? r)
    {
        _output.Children.Clear();
        if (r is null) { _status.Text = ""; return; }
        var (text, color) = r.Kind switch
        {
            RunKind.Ran => ($"✓ Ran in {r.Seconds:0.0} s", Ui.Good),
            RunKind.CompileError => ("✗ Doesn't compile", Ui.Bad),
            RunKind.Crashed => ($"✗ Crashed (exit {r.ExitCode})", Ui.Bad),
            RunKind.TimedOut => ("■ Stopped", Ui.Warn),
            _ => ("Couldn't run", Ui.Bad),
        };
        _status.Text = text;
        _status.Foreground = color;
        var output = Ui.Selectable(r.Output.Length == 0 ? "(nothing printed: add a Console.WriteLine)" : r.Output, mono: true, size: 13);
        output.TextWrapping = TextWrapping.NoWrap;
        if (r.Output.Length == 0) output.Foreground = Ui.Secondary;
        else if (r.Kind != RunKind.Ran) output.Foreground = Ui.Bad;
        _output.Children.Add(output);
    }
}
