using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using AlgoReps.Core;

namespace AlgoReps.Windows;

/// Every problem worked on, with its sessions: code, verdicts, review and follow-ups.
sealed class NotebookView : Grid, IRefreshable
{
    static AppState App => AppState.Current;
    readonly StackPanel _list = new() { Margin = new Thickness(24, 0, 12, 24) };
    readonly TextBox _detail = Ui.Selectable("", mono: false);
    readonly TextBlock _status = Ui.Caption("");

    public NotebookView()
    {
        ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(380) });
        ColumnDefinitions.Add(new ColumnDefinition());
        RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        RowDefinitions.Add(new RowDefinition());

        var bar = Ui.Line(
            Ui.Button("Copy all", () =>
            {
                Clipboard.SetText(Notebook.All(App.Content, App.Store, App.Days));
                _status.Text = "Copied as Markdown.";
            }, tooltip: "The whole notebook as Markdown"));
        if (App.CliPath is not null)
            bar.Children.Add(Ui.Button("Analyze my mistakes", OpenCoach,
                tooltip: "Opens a terminal with Claude Code to find your common mistakes, save an analysis and quiz you"));
        _status.VerticalAlignment = VerticalAlignment.Center;
        bar.Children.Add(_status);
        bar.Margin = new Thickness(24, 4, 24, 12);
        SetColumnSpan(bar, 2);
        Children.Add(bar);

        var left = new ScrollViewer { Content = _list, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        SetRow(left, 1);
        Children.Add(left);
        _detail.FontFamily = Ui.Mono;
        _detail.FontSize = 13;
        var right = new ScrollViewer { Content = _detail, Margin = new Thickness(12, 0, 24, 24), VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        SetRow(right, 1);
        SetColumn(right, 1);
        Children.Add(right);
        Refresh();
    }

    public void Refresh()
    {
        _list.Children.Clear();
        var groups = Notebook.Groups(App.Content, App.Store, App.Days).ToList();
        if (groups.Count == 0)
            _list.Children.Add(Ui.Caption("Nothing here yet. Your code, Claude's feedback and your questions are saved here as you work."));
        foreach (var (title, ids) in groups)
        {
            _list.Children.Add(Ui.Heading(title, 14).Margin(0, 12, 0, 6));
            foreach (var id in ids)
            {
                var r = App.Record(id);
                var (glyph, color) = Ui.Mark(r);
                _list.Children.Add(Ui.Row(glyph, color, App.Content.Find(id)?.Problem.Title ?? id, Ui.Status(r),
                    () => _detail.Text = Notebook.Problem(App.Content, App.Store, id)));
            }
        }
    }

    /// Writes the notebook and a prompt to a folder, then opens Claude Code there in a terminal.
    void OpenCoach()
    {
        try
        {
            var folder = Path.Combine(AppState.DataFolder, "coach");
            Directory.CreateDirectory(Path.Combine(folder, "analyses"));
            File.WriteAllText(Path.Combine(folder, "notebook.md"), Notebook.All(App.Content, App.Store, App.Days));
            File.WriteAllText(Path.Combine(folder, "prompt.md"), Prompts.Coach(App.Settings.InterviewDate, AppState.Today));
            var claude = App.CliPath!.Replace("'", "''");
            var command = $"Set-Location -LiteralPath '{folder.Replace("'", "''")}'; & '{claude}' (Get-Content -Raw prompt.md)";
            var info = new ProcessStartInfo("powershell.exe") { UseShellExecute = true, WorkingDirectory = folder };
            foreach (var a in new[] { "-NoExit", "-NoProfile", "-Command", command }) info.ArgumentList.Add(a);
            Process.Start(info);
            _status.Text = "Opened Claude Code in a new window.";
        }
        catch (Exception e) { _status.Text = "Couldn't open the coach: " + e.Message; }
    }
}
