using System.Windows;
using System.Windows.Controls;
using AlgoReps.Core;

namespace AlgoReps.Windows;

/// Where Claude runs (Claude Code or an API key), the model, and tool status.
sealed class SettingsWindow : Window
{
    static AppState App => AppState.Current;
    readonly StackPanel _page = new() { Margin = new Thickness(20) };

    public SettingsWindow()
    {
        Title = "Settings";
        Width = 560;
        SizeToContent = SizeToContent.Height;
        ResizeMode = ResizeMode.NoResize;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        Content = new ScrollViewer { Content = _page, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, MaxHeight = 800 };
        Build();
    }

    void Build()
    {
        _page.Children.Clear();
        App.RefreshTools();

        _page.Children.Add(Ui.Heading("Where Claude runs"));
        var cli = new RadioButton { Content = "Claude Code (your Claude plan)", GroupName = "where", Margin = new Thickness(0, 6, 0, 0), IsEnabled = App.CliPath is not null };
        var api = new RadioButton { Content = "API key (pay per check)", GroupName = "where", Margin = new Thickness(0, 4, 0, 0) };
        cli.IsChecked = App.UsingClaudeCode;
        api.IsChecked = !App.UsingClaudeCode;
        cli.Checked += (_, _) => { App.Settings.UseClaudeCode = true; App.Store.Save(); };
        api.Checked += (_, _) => { App.Settings.UseClaudeCode = false; App.Store.Save(); };
        _page.Children.Add(cli);
        _page.Children.Add(Ui.Caption(App.CliPath is { } path
            ? $"Found at {path}. Checks count against your Claude plan's usage limits, not API credits."
            : "Claude Code isn't installed. Install it (code.claude.com) and sign in, then reopen Settings.").Margin(22, 0, 0, 0));
        _page.Children.Add(api);

        var key = new PasswordBox { Width = 360, Margin = new Thickness(22, 6, 8, 0) };
        var keyLine = Ui.Line(key, Ui.Button("Save key", () =>
        {
            App.ApiKey = key.Password;
            Build();
        }));
        _page.Children.Add(keyLine);
        if (App.ApiKey is not null)
            _page.Children.Add(Ui.Line(Ui.Text("API key saved (encrypted for your Windows account).", 12, color: Ui.Good).Margin(22, 0, 8, 0),
                                       Ui.Button("Remove key", () => { App.ApiKey = null; Build(); })));
        else
            _page.Children.Add(Ui.Caption("Get a key at console.anthropic.com.").Margin(22, 0, 0, 0));

        _page.Children.Add(Ui.Heading("Model").Margin(0, 18, 0, 4));
        var model = new ComboBox { Width = 240, HorizontalAlignment = HorizontalAlignment.Left };
        foreach (var (id, title) in ClaudeModels.All) model.Items.Add(new ComboBoxItem { Content = title, Tag = id });
        model.SelectedItem = model.Items.OfType<ComboBoxItem>().FirstOrDefault(i => (string)i.Tag == App.Settings.Model);
        model.SelectionChanged += (_, _) =>
        {
            if (model.SelectedItem is ComboBoxItem { Tag: string id }) { App.Settings.Model = id; App.Store.Save(); }
        };
        _page.Children.Add(model);
        _page.Children.Add(Ui.Caption("Haiku is cheapest and quick; switch per check from the problem screen to compare."));

        _page.Children.Add(Ui.Heading("Appearance").Margin(0, 18, 0, 4));
        var themes = Ui.Line();
        foreach (var (value, label) in new[] { ("System", "Same as Windows"), ("Light", "Light"), ("Dark", "Dark") })
        {
            var option = new RadioButton { Content = label, GroupName = "theme", Margin = new Thickness(0, 0, 18, 0), IsChecked = App.Settings.Theme == value };
            option.Checked += (_, _) => { App.Settings.Theme = value; App.Store.Save(); AlgoReps.Windows.App.ApplyTheme(value); };
            themes.Children.Add(option);
        }
        _page.Children.Add(themes);

        var sizeName = Ui.Text(Settings.TextSizeNames[App.Settings.TextSize], 13, wrap: false);
        sizeName.VerticalAlignment = VerticalAlignment.Center;
        sizeName.Margin = new Thickness(12, 0, 0, 0);
        var size = new Slider
        {
            Minimum = 0, Maximum = Settings.TextSizeNames.Length - 1, Value = App.Settings.TextSize,
            IsSnapToTickEnabled = true, TickFrequency = 1, TickPlacement = System.Windows.Controls.Primitives.TickPlacement.BottomRight,
            Width = 240, VerticalAlignment = VerticalAlignment.Center,
        };
        size.ValueChanged += (_, _) =>
        {
            App.Settings.TextSize = (int)Math.Round(size.Value);
            App.Store.Save();
            sizeName.Text = Settings.TextSizeNames[App.Settings.TextSize];
            AlgoReps.Windows.App.ApplyTextSize(App.Settings.TextSize);
        };
        _page.Children.Add(Ui.Text("Text size", 13, FontWeights.SemiBold).Margin(0, 10, 0, 2));
        _page.Children.Add(Ui.Line(size, sizeName));
        _page.Children.Add(Ui.Caption("Every word in the app, code included, grows with this."));

        _page.Children.Add(Ui.Heading("Run (F5)").Margin(0, 18, 0, 4));
        _page.Children.Add(Ui.Caption(CSharpRunner.DotnetPath() is { } dotnet
            ? $".NET SDK found at {dotnet}."
            : "The .NET SDK isn't installed, so Run is off. Install it from dot.net, then restart the app."));

        _page.Children.Add(Ui.Heading("Your data").Margin(0, 18, 0, 4));
        _page.Children.Add(Ui.Selectable(AppState.DataFolder, size: 12));
        _page.Children.Add(Ui.Line(Ui.Button("Close", Close, primary: true)).Margin(0, 18, 0, 0));
    }
}
