using System.Diagnostics;
using System.Runtime.InteropServices;

namespace SubZeroDev.WindowManager.Recovery;

/// <summary>
/// Newer Windows builds supply the shell application broker separately from Explorer. Its Progman
/// window must remain the shell window for packaged applications (including Settings) to activate.
/// The taskbar, desktop surfaces, work area and shell hooks remain the replacement shell's.
/// </summary>
public static partial class SystemShellRuntime
{
    private static readonly TimeSpan Wait = TimeSpan.FromSeconds(10);
    private static string WindowsDirectory => Environment.GetFolderPath(Environment.SpecialFolder.Windows);
    private static string RuntimePath => Path.Combine(WindowsDirectory, "System32", "ShellAppRuntime.exe");

    internal static bool IsRuntimeImage(string image, int session, int currentSession, string windowsDirectory) =>
        session == currentSession && string.Equals(image, Path.Combine(windowsDirectory, "System32", "ShellAppRuntime.exe"), StringComparison.OrdinalIgnoreCase);

    public static bool IsShellOwner() => RuntimeOwner() is not null;

    /// <summary>Starts only the Windows-owned broker, and only on a desktop without another shell.</summary>
    public static async Task EnsureStartedAsync(Action<string> log)
    {
        if (IsShellOwner() || !File.Exists(RuntimePath) || GetShellWindow() != 0)
        {
            return;
        }

        try
        {
            using var started = Process.Start(new ProcessStartInfo(RuntimePath) { UseShellExecute = false });
            var clock = Stopwatch.StartNew();
            while (!IsShellOwner() && GetShellWindow() == 0 && clock.Elapsed < Wait && started is { HasExited: false })
            {
                await Task.Delay(50);
            }

            log(IsShellOwner() ? "Windows ShellAppRuntime holds the shell window; retaining it for packaged application activation."
                : "Windows ShellAppRuntime did not acquire the shell window; continuing with the legacy shell roles.");
        }
        catch (Exception e) when (e is System.ComponentModel.Win32Exception or InvalidOperationException)
        {
            log($"Could not start Windows ShellAppRuntime: {e.Message}");
        }
    }

    /// <summary>Releases only this session's trusted broker so Explorer can acquire the shell window again.</summary>
    public static async Task ReleaseForExplorerAsync(Action<string> log)
    {
        if (RuntimeOwner() is not { } owner)
        {
            return;
        }

        try
        {
            using var runtime = Process.GetProcessById(owner);
            if (!IsRuntime(runtime))
            {
                return;
            }

            runtime.Kill();
            using var timeout = new CancellationTokenSource(Wait);
            await runtime.WaitForExitAsync(timeout.Token);
            log("Released Windows ShellAppRuntime before restoring Explorer.");
        }
        catch (Exception e) when (e is ArgumentException or InvalidOperationException or System.ComponentModel.Win32Exception or OperationCanceledException)
        {
            log($"Could not release Windows ShellAppRuntime: {e.Message}");
        }
    }

    private static int? RuntimeOwner()
    {
        var window = GetShellWindow();
        if (window == 0)
        {
            return null;
        }

        GetWindowThreadProcessId(window, out var owner);
        try
        {
            using var process = Process.GetProcessById((int)owner);
            return IsRuntime(process) ? (int)owner : null;
        }
        catch (Exception e) when (e is ArgumentException or InvalidOperationException or System.ComponentModel.Win32Exception)
        {
            return null;
        }
    }

    private static bool IsRuntime(Process process)
    {
        using var current = Process.GetCurrentProcess();
        return process.MainModule?.FileName is { } image && IsRuntimeImage(image, process.SessionId, current.SessionId, WindowsDirectory);
    }

    [LibraryImport("user32.dll")]
    private static partial nint GetShellWindow();

    [LibraryImport("user32.dll")]
    private static partial uint GetWindowThreadProcessId(nint window, out uint processId);
}
