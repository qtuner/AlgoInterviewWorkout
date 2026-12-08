using System.Windows;
using System.Windows.Controls;

namespace AlgoReps.Windows;

/// The C# cheat sheet: arrays and collections, with code.
sealed class CheatSheetView : ScrollViewer
{
    public CheatSheetView()
    {
        VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
        var page = new StackPanel { Margin = new Thickness(24, 4, 24, 24), MaxWidth = 1000 };
        foreach (var e in AppState.Current.Content.CheatSheet)
        {
            var code = Ui.Selectable(e.Code, mono: true, size: 13);
            code.TextWrapping = TextWrapping.NoWrap;
            code.Margin = new Thickness(0, 8, 0, 0);
            page.Children.Add(Ui.Card(Ui.Stack(Ui.Heading(e.Title), Ui.Caption(e.When), code)));
        }
        Content = page;
    }
}
