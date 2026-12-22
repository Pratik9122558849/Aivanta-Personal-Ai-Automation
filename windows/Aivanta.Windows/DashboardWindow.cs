using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace Aivanta;

/// The dashboard, same look as the Mac one (dark, orange). Preview only.
public sealed class DashboardWindow : Window
{
    private static readonly Brush Bg = new SolidColorBrush(Color.FromRgb(0x12, 0x0F, 0x0D));
    private static readonly Brush Orange = new SolidColorBrush(Color.FromRgb(0xFF, 0x62, 0x24));
    private static readonly Brush Dim = new SolidColorBrush(Color.FromRgb(0xB8, 0xAB, 0xA1));

    public DashboardWindow()
    {
        Title = "Dive";
        Width = 900; Height = 600;
        Background = Bg;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Closing += (_, e) => { e.Cancel = true; Hide(); };

        var stack = new StackPanel { VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center };
        stack.Children.Add(new TextBlock { Text = "Dive for Windows", FontSize = 34, FontWeight = FontWeights.Bold, Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center });
        stack.Children.Add(new TextBlock { Text = "Coming soon. Bas bolo, PC khud karega.", FontSize = 16, Foreground = Dim, Margin = new Thickness(0, 8, 0, 18), HorizontalAlignment = HorizontalAlignment.Center });
        stack.Children.Add(new TextBlock { Text = "Alt + Space is reserved for talking.", FontSize = 14, Foreground = Orange, HorizontalAlignment = HorizontalAlignment.Center });
        Content = stack;
    }
}
