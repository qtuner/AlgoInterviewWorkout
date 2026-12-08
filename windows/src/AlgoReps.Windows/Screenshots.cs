using System.IO;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using AlgoReps.Core;

namespace AlgoReps.Windows;

/// `AlgoReps.exe --screenshots <folder>`: opens the main screens with demo work, saves each
/// as a PNG and quits. Used by CI (to check the app starts and draws) and for the README.
/// Set ALGOREPS_DATA to a scratch folder so it doesn't touch real progress.
static class Screenshots
{
    public static async void Take(MainWindow window, string folder)
    {
        var log = new List<string>();
        try
        {
            Directory.CreateDirectory(folder);
            var app = AppState.Current;
            window.Width = 1440;
            window.Height = 900;
            app.SetInterviewDate(AppState.Today.AddDays(10));
            // Two finished problems, so the plan shows progress.
            foreach (var id in new[] { "hash-tables-p1", "hash-tables-x04" })
            {
                var r = app.Store.Record(id);
                if (!r.Done) r.History.Add(new GrindAttempt(DateTime.Now.AddHours(-2), 20 * 60, new GrindWork { Code = "// done" }));
            }
            app.Store.Save();

            window.Show(new HomeView(), "Grind", push: false);
            await Settle();
            Save(window, Path.Combine(folder, "home.png"), log);

            window.Show(new AllProblemsView(), "All problems");
            await Settle();
            Save(window, Path.Combine(folder, "all-problems.png"), log);
            window.Back();

            var view = new ProblemView("hash-tables-p2");
            window.Show(view, "Longest consecutive run");
            view.TypeCode(DemoCode);
            await Settle();
            await view.RunCodeAsync();
            await Settle();
            Save(window, Path.Combine(folder, "problem.png"), log);

            var scratch = ScratchWindow.OpenWindow();
            await Settle();
            await scratch.RunAsync();
            await Settle();
            Save(scratch, Path.Combine(folder, "scratchpad.png"), log);
            scratch.Close();
            log.Add("ok");
        }
        catch (Exception e) { log.Add("error: " + e); }
        finally
        {
            File.WriteAllLines(Path.Combine(folder, "log.txt"), log);
            Application.Current.Shutdown();
        }
    }

    static async Task Settle()
    {
        await Task.Delay(700);
        await Application.Current.Dispatcher.InvokeAsync(() => { }, System.Windows.Threading.DispatcherPriority.ApplicationIdle);
    }

    static void Save(Window window, string path, List<string> log)
    {
        window.UpdateLayout();
        var dpi = VisualTreeHelper.GetDpi(window);
        var width = (int)(window.ActualWidth * dpi.DpiScaleX);
        var height = (int)(window.ActualHeight * dpi.DpiScaleY);
        var bitmap = new RenderTargetBitmap(width, height, dpi.PixelsPerInchX, dpi.PixelsPerInchY, PixelFormats.Pbgra32);
        var visual = new DrawingVisual();
        using (var dc = visual.RenderOpen())
        {
            // The Fluent theme draws the window backdrop outside WPF (Mica), so paint the theme's
            // own background colour; white would hide light text in dark mode.
            var background = window.TryFindResource("ApplicationBackgroundBrush") as Brush ?? window.Background ?? Brushes.White;
            dc.DrawRectangle(background, null, new Rect(0, 0, window.ActualWidth, window.ActualHeight));
            dc.DrawRectangle(new VisualBrush((Visual)window.Content), null, new Rect(0, 0, window.ActualWidth, window.ActualHeight));
        }
        bitmap.Render(visual);
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(bitmap));
        using var file = File.Create(path);
        encoder.Save(file);
        log.Add($"saved {Path.GetFileName(path)} {width}x{height}");
    }

    const string DemoCode = """
        // 1. Restate: length of the longest run x, x+1, x+2... using the array's values. Unsorted, duplicates allowed, O(n).
        // 2. Clarify: empty array returns 0? Negative numbers? Duplicates count once.
        // 3. Example: [6, 2, 100, 3, 5, 2, 4, 101] -> 2,3,4,5,6 -> 5
        // 4. Brute force: sort, then one pass counting runs. O(n log n).
        // 5. Pattern: HashSet. Only start counting at x when x - 1 is not in the set.
        // 6. Cost: O(n) time, O(n) space.

        int LongestRun(int[] nums)
        {
            var set = new HashSet<int>(nums);
            int best = 0;
            foreach (int x in set)
            {
                if (set.Contains(x - 1)) continue;
                int y = x;
                while (set.Contains(y + 1)) y++;
                best = Math.Max(best, y - x + 1);
            }
            return best;
        }

        Console.WriteLine(LongestRun(new[] { 6, 2, 100, 3, 5, 2, 4, 101 }));
        Console.WriteLine(LongestRun(new int[0]));
        """;
}
