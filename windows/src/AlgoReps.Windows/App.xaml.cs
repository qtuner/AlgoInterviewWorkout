using System.Windows;
using System.Windows.Media;
using System.Windows.Threading;
using AlgoReps.Core;

namespace AlgoReps.Windows;

public partial class App : Application
{
    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        DispatcherUnhandledException += OnError;
        ApplyTheme(AppState.Current.Settings.Theme);
        var window = new MainWindow();
        MainWindow = window;
        ApplyTextSize(AppState.Current.Settings.TextSize);
        window.Show();
        if (e.Args is ["--screenshots", var folder]) Screenshots.Take(window, folder);
    }

    /// Light, dark or following Windows: WPF's Fluent theme restyles every open window.
    public static void ApplyTheme(string theme) =>
        Current.ThemeMode = theme switch { "Light" => ThemeMode.Light, "Dark" => ThemeMode.Dark, _ => ThemeMode.System };

    /// The text-size setting: every open window's content is scaled, fonts and all. A window
    /// opened later picks it up through `Scale`.
    public static void ApplyTextSize(int index)
    {
        // Not the Settings window itself: the slider would move under the mouse.
        foreach (Window w in Current.Windows) if (w is not SettingsWindow) Scale(w);
    }

    /// Applies the current text size to a window's content.
    public static void Scale(Window w)
    {
        if (w.Content is not FrameworkElement root) return;
        var s = Settings.TextScale(AppState.Current.Settings.TextSize);
        root.LayoutTransform = s == 1.0 ? null : new ScaleTransform(s, s);
    }

    static void OnError(object sender, DispatcherUnhandledExceptionEventArgs e)
    {
        MessageBox.Show(e.Exception.Message, "Algo Interview Workout", MessageBoxButton.OK, MessageBoxImage.Warning);
        e.Handled = true;
    }
}
