using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using AlgoReps.Core;

namespace AlgoReps.Windows;

/// Small builders so screens can be written in plain C#.
static class Ui
{
    public static readonly FontFamily Mono = new("Cascadia Mono, Consolas, Courier New");
    /// Windows' icon font (Windows 11, with the Windows 10 one as fallback; same code points).
    public static readonly FontFamily Icons = new("Segoe Fluent Icons, Segoe MDL2 Assets");
    public static readonly Brush Good = new SolidColorBrush(Color.FromRgb(0x2E, 0xA0, 0x43));
    public static readonly Brush Warn = new SolidColorBrush(Color.FromRgb(0xE0, 0x8A, 0x00));
    public static readonly Brush Bad = new SolidColorBrush(Color.FromRgb(0xD6, 0x3B, 0x3B));
    public static readonly Brush Accent = new SolidColorBrush(Color.FromRgb(0x5B, 0x6C, 0xF0));
    public static Brush Secondary => SystemColors.GrayTextBrush;

    public static TextBlock Text(string text, double size = 14, FontWeight? weight = null, Brush? color = null, bool wrap = true)
    {
        var t = new TextBlock { Text = text, FontSize = size, FontWeight = weight ?? FontWeights.Normal, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap };
        if (color is not null) t.Foreground = color;
        return t;
    }

    public static TextBlock Caption(string text) => Text(text, 12, color: Secondary);
    public static TextBlock Heading(string text, double size = 16) => Text(text, size, FontWeights.SemiBold);

    /// Read-only text the user can select and copy.
    public static TextBox Selectable(string text, bool mono = false, double size = 14)
    {
        var box = new TextBox
        {
            Text = text, IsReadOnly = true, TextWrapping = TextWrapping.Wrap, BorderThickness = new Thickness(0),
            Background = Brushes.Transparent, FontSize = size, Padding = new Thickness(0),
            VerticalScrollBarVisibility = ScrollBarVisibility.Disabled,
        };
        if (mono) box.FontFamily = Mono;
        return box;
    }

    public static Button Button(string label, Action onClick, bool primary = false, string? tooltip = null)
    {
        var b = new Button { Content = label, Padding = new Thickness(12, 5, 12, 5), Margin = new Thickness(0, 0, 8, 0) };
        if (primary) b.SetResourceReference(FrameworkElement.StyleProperty, "AccentButtonStyle");
        if (tooltip is not null) b.ToolTip = tooltip;
        b.Click += (_, _) => onClick();
        return b;
    }

    /// A full-width row that opens something: a title and a caption under it.
    public static Button Row(string glyph, Brush glyphColor, string title, string caption, Action onClick)
    {
        var panel = new DockPanel();
        var g = Text(glyph, 16, color: glyphColor, wrap: false);
        g.Width = 28;
        g.VerticalAlignment = VerticalAlignment.Center;
        DockPanel.SetDock(g, Dock.Left);
        panel.Children.Add(g);
        var stack = new StackPanel();
        stack.Children.Add(Text(title, 14));
        if (caption.Length > 0) stack.Children.Add(Caption(caption));
        panel.Children.Add(stack);
        var b = new Button
        {
            Content = panel, HorizontalContentAlignment = HorizontalAlignment.Stretch, HorizontalAlignment = HorizontalAlignment.Stretch,
            Padding = new Thickness(10, 6, 10, 6), Margin = new Thickness(0, 0, 0, 4), Cursor = Cursors.Hand,
        };
        b.Click += (_, _) => onClick();
        return b;
    }

    public static Border Card(UIElement child, double bottom = 12)
    {
        var card = new Border
        {
            Child = child, Padding = new Thickness(14), Margin = new Thickness(0, 0, 0, bottom),
            CornerRadius = new CornerRadius(8), BorderThickness = new Thickness(1),
        };
        card.SetResourceReference(Border.BackgroundProperty, "CardBackgroundFillColorDefaultBrush");
        card.SetResourceReference(Border.BorderBrushProperty, "CardStrokeColorDefaultBrush");
        return card;
    }

    public static StackPanel Stack(params UIElement[] children)
    {
        var s = new StackPanel();
        foreach (var c in children) s.Children.Add(c);
        return s;
    }

    public static StackPanel Line(params UIElement[] children)
    {
        var s = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 4, 0, 4) };
        foreach (var c in children) s.Children.Add(c);
        return s;
    }

    public static T Margin<T>(this T e, double left, double top, double right, double bottom) where T : FrameworkElement
    {
        e.Margin = new Thickness(left, top, right, bottom);
        return e;
    }

    /// The status mark for a problem: in progress, done or not started.
    public static (string Glyph, Brush Color) Mark(GrindRecord? r) =>
        r?.InProgress == true ? ("✎", Accent) : r?.Done == true ? ("✓", Good) : ("○", Secondary);

    public static string Status(GrindRecord? r)
    {
        if (r is null) return "";
        var parts = new List<string>();
        if (r.Done) parts.Add($"Completed in {Math.Max(1, r.History[^1].Seconds / 60)} min");
        if (r.InProgress) parts.Add("in progress");
        if (r.History.Count > 1) parts.Add($"{r.History.Count} sessions");
        return string.Join(" · ", parts);
    }

    public static (string Text, Brush Color) VerdictLabel(Verdict? v) => v switch
    {
        Verdict.Good => ("Good", Good), Verdict.Almost => ("Almost", Warn), Verdict.Missing => ("Missing", Bad), _ => ("Ticked", Secondary),
    };
}

/// A screen that redraws itself when shown again (after Back).
interface IRefreshable { void Refresh(); }
