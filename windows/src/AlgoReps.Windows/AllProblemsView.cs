using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;

namespace AlgoReps.Windows;

/// Every problem, by topic, with search and a difficulty filter.
sealed class AllProblemsView : DockPanel, IRefreshable
{
    static AppState App => AppState.Current;
    readonly TextBox _search = new() { Width = 320, Padding = new Thickness(6, 4, 6, 4) };
    readonly ComboBox _difficulty = new() { Width = 120, Margin = new Thickness(12, 0, 0, 0) };
    readonly CheckBox _hideDone = new() { Content = "Hide completed", Margin = new Thickness(12, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center };
    readonly StackPanel _list = new() { Margin = new Thickness(24, 0, 24, 24), MaxWidth = 1000 };
    readonly DispatcherTimer _typing = new() { Interval = TimeSpan.FromMilliseconds(200) };

    public AllProblemsView()
    {
        foreach (var d in new[] { "All", "Easy", "Medium", "Hard" }) _difficulty.Items.Add(d);
        _difficulty.SelectedIndex = 0;
        var hint = Ui.Caption("Search by problem, topic or LeetCode number").Margin(12, 0, 0, 0);
        hint.VerticalAlignment = VerticalAlignment.Center;
        var bar = Ui.Line(_search, _difficulty, _hideDone, hint).Margin(24, 4, 24, 12);
        SetDock(bar, Dock.Top);
        Children.Add(bar);
        Children.Add(new ScrollViewer { Content = _list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto });

        _typing.Tick += (_, _) => { _typing.Stop(); Refresh(); };
        _search.TextChanged += (_, _) => { _typing.Stop(); _typing.Start(); };
        _difficulty.SelectionChanged += (_, _) => Refresh();
        _hideDone.Click += (_, _) => Refresh();
        Loaded += (_, _) => _search.Focus();
        Refresh();
    }

    public void Refresh()
    {
        _list.Children.Clear();
        var query = _search.Text.Trim();
        var level = _difficulty.SelectedItem as string ?? "All";
        var shown = 0;
        foreach (var topic in App.Content.TopicsWithProblems)
        {
            var topicMatches = query.Length > 0 && topic.Title.Contains(query, StringComparison.OrdinalIgnoreCase);
            var problems = topic.Problems.Where(p =>
                (level == "All" || p.Difficulty == level)
                && (_hideDone.IsChecked != true || App.Record(p.Id)?.Done != true)
                && (query.Length == 0 || topicMatches || p.Title.Contains(query, StringComparison.OrdinalIgnoreCase)
                    || (p.Source?.Contains(query, StringComparison.OrdinalIgnoreCase) ?? false))).ToList();
            if (problems.Count == 0) continue;
            _list.Children.Add(Ui.Heading($"{topic.Title} · {problems.Count}", 15).Margin(0, 12, 0, 6));
            foreach (var p in problems)
            {
                var (glyph, color) = Ui.Mark(App.Record(p.Id));
                var caption = string.Join(" · ", new[] { p.Difficulty, p.Source }.Where(x => !string.IsNullOrEmpty(x)));
                var id = p.Id;
                _list.Children.Add(Ui.Row(glyph, color, p.Title, caption, () => MainWindow.Shared.OpenProblem(id)));
                shown++;
            }
        }
        if (shown == 0) _list.Children.Add(Ui.Caption("No problems match."));
    }
}
