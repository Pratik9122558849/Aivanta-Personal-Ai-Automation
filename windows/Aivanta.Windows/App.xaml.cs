using System;
using System.Windows;
using System.Windows.Interop;
using Forms = System.Windows.Forms;

namespace Aivanta;

/// Tray app: Alt + Space starts talking (not wired to the voice yet).
public partial class App : Application
{
    private Forms.NotifyIcon? tray;
    private HotKey? talkKey;
    private DashboardWindow? dashboard;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        tray = new Forms.NotifyIcon
        {
            Icon = System.Drawing.SystemIcons.Application,
            Text = "Dive (Windows preview)",
            Visible = true,
            ContextMenuStrip = new Forms.ContextMenuStrip(),
        };
        tray.ContextMenuStrip.Items.Add("Open Dive", null, (_, _) => ShowDashboard());
        tray.ContextMenuStrip.Items.Add("Quit", null, (_, _) => Shutdown());
        tray.DoubleClick += (_, _) => ShowDashboard();

        ShowDashboard();
        talkKey = new HotKey(dashboard!, HotKey.Alt, 0x20 /* Space */, () =>
            tray.ShowBalloonTip(2000, "Dive", "Talking is coming soon on Windows.", Forms.ToolTipIcon.Info));
    }

    private void ShowDashboard()
    {
        dashboard ??= new DashboardWindow();
        dashboard.Show();
        dashboard.Activate();
    }

    protected override void OnExit(ExitEventArgs e)
    {
        talkKey?.Dispose();
        if (tray != null) tray.Visible = false;
        base.OnExit(e);
    }
}
