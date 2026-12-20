using System.Runtime.InteropServices;

namespace SubZeroDev.WindowManager.Guardian;

/// <summary>Present the recovery acknowledgement even when Guardian was launched with a hidden startup hint.</summary>
internal static unsafe partial class RecoveryDialog
{
    [ThreadStatic] private static nint _hook;

    internal static void Show(string text, Action<string> log)
    {
        // Scope the hook to this thread and this one modal dialog. MessageBox's
        // foreground/topmost flags alone left it covered by restored Explorer.
        _hook = SetWindowsHookExW(5 /* WH_CBT */, &Activate, 0, GetCurrentThreadId());
        if (_hook == 0) { log($"Could not install recovery dialog presentation hook: {Marshal.GetLastPInvokeError()}."); }
        try
        {
            MessageBoxW(0, text, "SubZeroDev.WindowManager", 0x50010 /* error, foreground, topmost */);
        }
        finally
        {
            RemoveHook();
        }
    }

    [UnmanagedCallersOnly]
    private static nint Activate(int code, nuint window, nint detail)
    {
        if (code == 5 /* HCBT_ACTIVATE */)
        {
            RemoveHook();
            // Explicit visibility avoids STARTUPINFO's first-show override.
            // Removing the hook first also prevents re-entry during activation.
            SetWindowPos((nint)window, -1 /* HWND_TOPMOST */, 0, 0, 0, 0,
                0x43 /* SWP_NOSIZE | SWP_NOMOVE | SWP_SHOWWINDOW */);
            SetForegroundWindow((nint)window);
        }

        return CallNextHookEx(0, code, window, detail);
    }

    private static void RemoveHook()
    {
        if (_hook == 0) { return; }
        UnhookWindowsHookEx(_hook);
        _hook = 0;
    }

    [LibraryImport("user32.dll", SetLastError = true)]
    private static partial nint SetWindowsHookExW(int kind, delegate* unmanaged<int, nuint, nint, nint> callback, nint module, uint threadId);
    [LibraryImport("kernel32.dll")]
    private static partial uint GetCurrentThreadId();
    [LibraryImport("user32.dll")]
    private static partial nint CallNextHookEx(nint hook, int code, nuint window, nint detail);
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool UnhookWindowsHookEx(nint hook);
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool SetWindowPos(nint window, nint after, int x, int y, int width, int height, uint flags);
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool SetForegroundWindow(nint window);
    [LibraryImport("user32.dll", StringMarshalling = StringMarshalling.Utf16)]
    private static partial int MessageBoxW(nint owner, string text, string caption, uint type);
}
