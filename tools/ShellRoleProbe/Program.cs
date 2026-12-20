using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using SubZeroDev.WindowManager.Host.Platform;
using SubZeroDev.WindowManager.Recovery;

namespace ShellRoleProbe;

internal static partial class Program
{
    private const uint Cloak = 13;
    private const uint Cloaked = 14;

    private static int Main(string[] args)
    {
        // This fixture takes the real production shell role, without a test hook.
        // Its caller must first stop WindowManager in the disposable replacement VM.
        if (args.Length != 3 || !long.TryParse(args[0], out var raw) || !uint.TryParse(args[1], out var expectedPid)) return 2;
        var target = (nint)raw;
        var log = new List<string>();
        using var role = ShellRoleService.Start(null, log.Add);
        GetWindowThreadProcessId(GetShellWindow(), out var shellPid);
        GetWindowThreadProcessId(role.HookWindow, out var hookPid);
        var probePid = Environment.ProcessId;
        var shellRuntime = SystemShellRuntime.IsShellOwner();
        GetWindowThreadProcessId(target, out var targetPid);
        var title = new StringBuilder(128);
        GetWindowText(target, title, title.Capacity);
        var valid = role.State.ToString() == "Held" && hookPid == probePid &&
            (shellPid == probePid || shellRuntime) &&
            targetPid == expectedPid && targetPid != Environment.ProcessId && title.ToString() == "WM-ACC-CLOAK";
        int? setResult = null, restoreResult = null;
        int before = -1, during = -1, after = -1;
        var observed = false;
        var restored = false;
        if (valid && DwmGetWindowAttribute(target, Cloaked, out before, sizeof(int)) == 0 && before == 0)
        {
            var on = 1;
            try
            {
                setResult = DwmSetWindowAttribute(target, Cloak, in on, sizeof(int));
                if (setResult == 0)
                {
                    observed = SpinWait.SpinUntil(() => DwmGetWindowAttribute(target, Cloaked, out during, sizeof(int)) == 0 && during != 0, TimeSpan.FromSeconds(2));
                }
            }
            finally
            {
                var off = 0;
                restoreResult = DwmSetWindowAttribute(target, Cloak, in off, sizeof(int));
                restored = SpinWait.SpinUntil(() => DwmGetWindowAttribute(target, Cloaked, out after, sizeof(int)) == 0 && after == 0, TimeSpan.FromSeconds(2));
            }
        }
        var unsupported = setResult == unchecked((int)0x80070005);
        var passed = valid && before == 0 && restored && ((setResult == 0 && observed && restoreResult == 0) || unsupported);
        var result = new { passed, restored, supported = setResult == 0 && observed, probePid, hookPid, shellPid, shellRuntime, targetPid, expectedPid, before, during, after, setResult, restoreResult, log };
        File.WriteAllText(args[2], JsonSerializer.Serialize(result), new UTF8Encoding(false));
        return passed ? 0 : 1;
    }

    [LibraryImport("user32.dll")] private static partial nint GetShellWindow();
    [LibraryImport("user32.dll")] private static partial uint GetWindowThreadProcessId(nint window, out uint pid);
    [DllImport("user32.dll", EntryPoint = "GetWindowTextW", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(nint window, StringBuilder text, int length);
    [LibraryImport("dwmapi.dll")] private static partial int DwmSetWindowAttribute(nint window, uint attribute, in int value, int size);
    [LibraryImport("dwmapi.dll")] private static partial int DwmGetWindowAttribute(nint window, uint attribute, out int value, int size);
}
