using System.Windows;
using System.Windows.Threading;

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
        window.Show();
        if (e.Args is ["--screenshots", var folder]) Screenshots.Take(window, folder);
    }

    /// Light, dark or following Windows: WPF's Fluent theme restyles every open window.
    public static void ApplyTheme(string theme) =>
        Current.ThemeMode = theme switch { "Light" => ThemeMode.Light, "Dark" => ThemeMode.Dark, _ => ThemeMode.System };

    static void OnError(object sender, DispatcherUnhandledExceptionEventArgs e)
    {
        MessageBox.Show(e.Exception.Message, "Algo Interview Workout", MessageBoxButton.OK, MessageBoxImage.Warning);
        e.Handled = true;
    }
}
