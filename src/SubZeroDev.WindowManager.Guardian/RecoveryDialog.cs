using System.Runtime.InteropServices;

namespace SubZeroDev.WindowManager.Guardian;

/// <summary>Present the recovery acknowledgement even when Guardian was launched with a hidden startup hint.</summary>
internal static unsafe partial class RecoveryDialog
{
    [ThreadStatic] private static nuint _timer;
    [ThreadStatic] private static Action<string>? _log;
    [ThreadStatic] private static bool _tickLogged;

    internal static void Show(string text, Action<string> log)
    {
        _log = log;
        _tickLogged = false;
        // A hidden startup hint can suppress the first show, so an activation
        // hook never fires. Present the created dialog from its own modal loop.
        // The timer is scoped to this thread and removed before presentation.
        _timer = SetTimer(0, 0, 100, &Present);
        if (_timer == 0) { log($"Could not schedule recovery dialog presentation: {Marshal.GetLastPInvokeError()}."); }
        try
        {
            MessageBoxW(0, text, "SubZeroDev.WindowManager", 0x50010 /* error, foreground, topmost */);
        }
        finally
        {
            RemoveTimer();
            _log = null;
        }
    }

    [UnmanagedCallersOnly]
    private static void Present(nint window, uint message, nuint timer, uint time)
    {
        if (!_tickLogged)
        {
            _tickLogged = true;
            _log?.Invoke("Recovery dialog presentation timer dispatched.");
        }
        EnumThreadWindows(GetCurrentThreadId(), &PresentDialog, 0);
    }

    [UnmanagedCallersOnly]
    private static int PresentDialog(nint window, nint parameter)
    {
        var buffer = stackalloc char[32];
        var length = GetClassNameW(window, buffer, 32);
        if (!new ReadOnlySpan<char>(buffer, length).SequenceEqual("#32770")) { return 1; }
        RemoveTimer();
        // The first call may consume STARTUPINFO's SW_HIDE. The second uses
        // our explicit show command; it never relies on an activation event.
        ShowWindow(window, 1 /* SW_SHOWNORMAL */);
        ShowWindow(window, 1);
        var raised = SetWindowPos(window, -1 /* HWND_TOPMOST */, 0, 0, 0, 0,
            0x43 /* SWP_NOSIZE | SWP_NOMOVE | SWP_SHOWWINDOW */);
        SetForegroundWindow(window);
        var foregroundThread = GetWindowThreadProcessId(GetForegroundWindow(), out _);
        var currentThread = GetCurrentThreadId();
        // After a real sign-in Explorer can own the foreground input queue.
        // Windows may report a successful raise without making us topmost.
        // Use the same short-lived queue attachment as host activation, then
        // detach before returning to the modal loop. Never inject keyboard input.
        var attached = GetForegroundWindow() != window && foregroundThread != 0 &&
            foregroundThread != currentThread && AttachThreadInput(currentThread, foregroundThread, true);
        if (attached)
        {
            try
            {
                SetForegroundWindow(window);
                raised = SetWindowPos(window, -1, 0, 0, 0, 0, 0x43);
            }
            finally
            {
                AttachThreadInput(currentThread, foregroundThread, false);
            }
        }
        var foreground = GetForegroundWindow() == window;
        var topmost = (GetWindowLongW(window, -20 /* GWL_EXSTYLE */) & 8 /* WS_EX_TOPMOST */) != 0;
        _log?.Invoke($"Recovery dialog {window}: raised={raised}, foreground={foreground}, topmost={topmost}, inputAttached={attached}.");
        return 0;
    }

    private static void RemoveTimer()
    {
        if (_timer == 0) { return; }
        KillTimer(0, _timer);
        _timer = 0;
    }

    [LibraryImport("user32.dll", SetLastError = true)]
    private static partial nuint SetTimer(nint window, nuint id, uint milliseconds, delegate* unmanaged<nint, uint, nuint, uint, void> callback);
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool KillTimer(nint window, nuint id);
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool EnumThreadWindows(uint threadId, delegate* unmanaged<nint, nint, int> callback, nint parameter);
    [LibraryImport("user32.dll")]
    private static partial int GetClassNameW(nint window, char* name, int capacity);
    [LibraryImport("kernel32.dll")]
    private static partial uint GetCurrentThreadId();
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool ShowWindow(nint window, int command);
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool SetWindowPos(nint window, nint after, int x, int y, int width, int height, uint flags);
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool SetForegroundWindow(nint window);
    [LibraryImport("user32.dll")]
    private static partial nint GetForegroundWindow();
    [LibraryImport("user32.dll")]
    private static partial uint GetWindowThreadProcessId(nint window, out uint processId);
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool AttachThreadInput(uint attach, uint attachTo, [MarshalAs(UnmanagedType.Bool)] bool on);
    [LibraryImport("user32.dll")]
    private static partial int GetWindowLongW(nint window, int index);
    [LibraryImport("user32.dll", StringMarshalling = StringMarshalling.Utf16)]
    private static partial int MessageBoxW(nint owner, string text, string caption, uint type);
}
