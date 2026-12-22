using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;

namespace Aivanta;

/// A system-wide key (RegisterHotKey), like ⌥ Space on the Mac.
public sealed class HotKey : IDisposable
{
    public const uint Alt = 0x0001, Control = 0x0002, Shift = 0x0004;
    private const int WmHotKey = 0x0312, Id = 0x4D44;
    private readonly HwndSource source;
    private readonly Action pressed;

    [DllImport("user32.dll")] private static extern bool RegisterHotKey(IntPtr hWnd, int id, uint mods, uint vk);
    [DllImport("user32.dll")] private static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    public HotKey(Window owner, uint mods, uint vk, Action onPressed)
    {
        pressed = onPressed;
        var handle = new WindowInteropHelper(owner).EnsureHandle();
        source = HwndSource.FromHwnd(handle);
        source.AddHook(Hook);
        RegisterHotKey(handle, Id, mods, vk);
    }

    private IntPtr Hook(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == WmHotKey && wParam.ToInt32() == Id) { pressed(); handled = true; }
        return IntPtr.Zero;
    }

    public void Dispose()
    {
        UnregisterHotKey(source.Handle, Id);
        source.RemoveHook(Hook);
    }
}
