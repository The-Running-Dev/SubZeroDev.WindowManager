using SubZeroDev.WindowManager.Host.Core;

namespace SubZeroDev.WindowManager.Host.Platform;

internal sealed class WindowAppIdCache
{
    private readonly Lock _gate = new();
    private readonly Dictionary<nint, (WindowFingerprint Print, string? Aumid, long Stamp)> _entries = [];

    internal string? Read(nint window, WindowFingerprint print, Func<nint, bool> visible, Func<nint, string?> read)
    {
        var now = Environment.TickCount64;
        lock (_gate)
        {
            if (_entries.TryGetValue(window, out var cached) && cached.Print == print
                && (cached.Aumid is not null || now - cached.Stamp < 1000))
            {
                return cached.Aumid;
            }
        }

        var wasVisible = visible(window);
        // A creation read may overlap property assignment and ShowWindow.
        // Visibility measured afterwards could retain a pre-Show missing ID.
        var aumid = read(window);
        lock (_gate)
        {
            if (_entries.Count > 2048) { _entries.Clear(); }
            if (aumid is not null || wasVisible) { _entries[window] = (print, aumid, now); }
        }
        return aumid;
    }
}
