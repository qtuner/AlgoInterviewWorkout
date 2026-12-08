using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace AlgoReps.Windows;

/// One window: a top bar with Back, and the current screen under it.
public sealed class MainWindow : Window
{
    readonly Stack<(FrameworkElement View, string Title)> _back = new();
    readonly ContentControl _content = new();
    readonly TextBlock _title = Ui.Text("", 15, FontWeights.SemiBold, wrap: false);
    readonly Button _backButton;

    public static MainWindow Shared => (MainWindow)Application.Current.MainWindow;

    public MainWindow()
    {
        Title = "Algo Interview Workout";
        Width = 1400;
        Height = 900;
        MinWidth = 900;
        MinHeight = 600;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;

        _backButton = Ui.Button("‹ Back", Back);
        _backButton.Visibility = Visibility.Collapsed;
        var settings = Ui.Button("Settings", () => new SettingsWindow { Owner = this }.ShowDialog());
        settings.Margin = new Thickness(0);
        var scratch = Ui.Button("Scratchpad", ScratchWindow.Open, tooltip: "A second window to try C# in; compiles and runs (F5)");
        var bar = new DockPanel { Margin = new Thickness(12, 8, 12, 8) };
        DockPanel.SetDock(_backButton, Dock.Left);
        DockPanel.SetDock(settings, Dock.Right);
        DockPanel.SetDock(scratch, Dock.Right);
        bar.Children.Add(_backButton);
        bar.Children.Add(settings);
        bar.Children.Add(scratch);
        _title.VerticalAlignment = VerticalAlignment.Center;
        _title.Margin = new Thickness(8, 0, 0, 0);
        bar.Children.Add(_title);

        var root = new DockPanel();
        DockPanel.SetDock(bar, Dock.Top);
        root.Children.Add(bar);
        root.Children.Add(_content);
        Content = root;

        InputBindings.Add(new KeyBinding(new RelayCommand(Back), Key.Left, ModifierKeys.Alt));
        Show(new HomeView(), "Grind", push: false);
    }

    /// Opens a screen on top of the current one.
    public void Show(FrameworkElement view, string title, bool push = true)
    {
        if (push && _content.Content is FrameworkElement current) _back.Push((current, _title.Text));
        _content.Content = view;
        _title.Text = title;
        _backButton.Visibility = _back.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    /// Replaces the current screen (used for "Next problem").
    public void Replace(FrameworkElement view, string title) => Show(view, title, push: false);

    public void Back()
    {
        if (_back.Count == 0) return;
        if (_content.Content is ProblemView problem) problem.Leave();
        var (view, title) = _back.Pop();
        Show(view, title, push: false);
        if (view is IRefreshable r) r.Refresh();
    }

    protected override void OnClosing(System.ComponentModel.CancelEventArgs e)
    {
        if (_content.Content is ProblemView problem) problem.Leave();
        base.OnClosing(e);
    }

    public void OpenProblem(string id)
    {
        if (AppState.Current.Content.Find(id) is not { } p) return;
        Show(new ProblemView(id), p.Problem.Title);
    }
}

sealed class RelayCommand(Action run) : ICommand
{
    public event EventHandler? CanExecuteChanged { add { } remove { } }
    public bool CanExecute(object? parameter) => true;
    public void Execute(object? parameter) => run();
}
