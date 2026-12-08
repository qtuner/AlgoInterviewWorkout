using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace AlgoReps.Windows;

/// A plain code editor, like the interview's: monospaced, no autocomplete. Tab inserts four
/// spaces (Shift+Tab removes them), Return keeps the indent (one level deeper after `{`), and
/// `}` typed on an empty line steps back one level.
sealed class CodeEditorBox : TextBox
{
    const string Indent = "    ";

    public CodeEditorBox()
    {
        FontFamily = Ui.Mono;
        FontSize = 15;
        AcceptsReturn = true;
        AcceptsTab = false;
        TextWrapping = TextWrapping.NoWrap;
        HorizontalScrollBarVisibility = ScrollBarVisibility.Auto;
        VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
        Padding = new Thickness(10);
        SpellCheck.SetIsEnabled(this, false);
        // The Fluent theme turns a focused text box white even in dark mode, and the editor
        // always has focus; keep it on the theme's own colours instead.
        SetResourceReference(BackgroundProperty, "SolidBackgroundFillColorBaseBrush");
        SetResourceReference(ForegroundProperty, "TextFillColorPrimaryBrush");
        SetResourceReference(CaretBrushProperty, "TextFillColorPrimaryBrush");
    }

    // The theme's focus style sets the background inside its template; put ours back on top.
    protected override void OnGotKeyboardFocus(KeyboardFocusChangedEventArgs e)
    {
        base.OnGotKeyboardFocus(e);
        if (Template?.FindName("ContentBorder", this) is System.Windows.Controls.Border b)
            b.SetResourceReference(System.Windows.Controls.Border.BackgroundProperty, "SolidBackgroundFillColorBaseBrush");
    }

    string LineBeforeCaret()
    {
        var start = Text.LastIndexOf('\n', Math.Max(0, CaretIndex - 1)) + 1;
        if (CaretIndex == 0) start = 0;
        return Text[start..CaretIndex];
    }

    void Type(string text)
    {
        SelectedText = text;
        CaretIndex = SelectionStart + text.Length;
        SelectionLength = 0;
    }

    protected override void OnPreviewKeyDown(KeyEventArgs e)
    {
        if (e.Key == Key.Tab && Keyboard.Modifiers == ModifierKeys.None)
        {
            Type(Indent);
            e.Handled = true;
        }
        else if (e.Key == Key.Tab && Keyboard.Modifiers == ModifierKeys.Shift)
        {
            var before = LineBeforeCaret();
            var spaces = before.Length - before.TrimStart(' ').Length;
            var remove = Math.Min(spaces, Indent.Length);
            if (remove > 0 && before.Trim().Length == 0)
            {
                Select(CaretIndex - remove, remove);
                Type("");
            }
            e.Handled = true;
        }
        else if (e.Key == Key.Return && Keyboard.Modifiers == ModifierKeys.None)
        {
            var before = LineBeforeCaret();
            var indent = new string(' ', before.Length - before.TrimStart(' ').Length);
            if (before.TrimEnd().EndsWith('{')) indent += Indent;
            Type(Environment.NewLine + indent);
            e.Handled = true;
        }
        base.OnPreviewKeyDown(e);
    }

    protected override void OnPreviewTextInput(TextCompositionEventArgs e)
    {
        if (e.Text == "}")
        {
            var before = LineBeforeCaret();
            if (before.Length >= Indent.Length && before.Trim().Length == 0)
            {
                Select(CaretIndex - Indent.Length, Indent.Length);
                Type("}");
                e.Handled = true;
                return;
            }
        }
        base.OnPreviewTextInput(e);
    }
}
