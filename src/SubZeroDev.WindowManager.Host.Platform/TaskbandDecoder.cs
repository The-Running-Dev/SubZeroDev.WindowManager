using SubZeroDev.WindowManager.Host.Core;

namespace SubZeroDev.WindowManager.Host.Platform;

/// <summary>
/// Decodes what <c>ITaskbarList3</c> sends to the window its caller finds through the <c>TaskbandHWND</c> property of
/// <c>Shell_TrayWnd</c> (read from <c>explorerframe.dll</c>, <c>TaskbarList::_HwndGetTaskbarList</c>, build 26100).
/// Every message carries the client's window handle in <c>wParam</c>:
/// <list type="bullet">
/// <item><c>0x440</c> <c>SetProgressValue</c>: <c>lParam</c> is 0 for a value of 0, else <c>value * 0xFFFC / total + 1</c>, and 0xFFFE when the value reached the total.</item>
/// <item><c>0x441</c> <c>SetProgressState</c>: <c>lParam</c> is the <c>TBPFLAG</c>.</item>
/// <item><c>0x44F</c> <c>SetOverlayIcon</c>, sent first: <c>lParam</c> is a copy of the icon, which the sender destroys when the call returns, or 0 to clear.</item>
/// <item><c>0x455</c> <c>SetOverlayIcon</c>, sent second: <c>lParam</c> is 0, or a shared-memory handle (<c>SHAllocShared</c>) holding the description as a null-terminated UTF-16 string.</item>
/// </list>
/// Progress arrives as a value and a state in separate messages, and the overlay as an icon and a description, so the
/// decoder remembers the last of each per window. Called on the tray thread only; the lock covers the tests.
/// </summary>
public sealed class TaskbandDecoder
{
    public const uint SetProgressValue = 0x440;
    public const uint SetProgressState = 0x441;
    public const uint SetOverlayIcon = 0x44F;
    public const uint SetOverlayDescription = 0x455;

    /// <summary>The progress value the client scaled: <c>value * Scale / total + 1</c>.</summary>
    internal const int Scale = 0xFFFC;

    /// <summary>What a value at or above the total is sent as.</summary>
    internal const int Complete = 0xFFFE;

    /// <summary>How many windows' state is kept before the ones that no longer exist are dropped.</summary>
    private const int MostTracked = 256;

    /// <summary>How many characters of a shared description are read: it sits in a view of at least a page.</summary>
    private const int MostDescription = 1024;

    private readonly Lock _gate = new();
    private readonly Dictionary<nint, WindowProgress> _progress = [];
    private readonly HashSet<nint> _overlays = [];
    private readonly Func<nint, nint, string?> _description;
    private readonly Func<nint, bool> _exists;

    /// <param name="description">Reads the description a <c>0x455</c> message carries: the client window and the shared handle; null reads it from shared memory.</param>
    /// <param name="exists">Whether a window still exists; null asks the system.</param>
    public TaskbandDecoder(Func<nint, nint, string?>? description = null, Func<nint, bool>? exists = null)
    {
        _description = description ?? ReadShared;
        _exists = exists ?? Native.IsWindow;
    }

    /// <summary>Whether a message number belongs to this decoder.</summary>
    public static bool Handles(uint message) =>
        message is SetProgressValue or SetProgressState or SetOverlayIcon or SetOverlayDescription;

    /// <summary>The fraction a <c>0x440</c> <c>lParam</c> stands for, within 0 to 1.</summary>
    public static double Fraction(nint lParam)
    {
        var scaled = (uint)lParam;
        if (scaled == 0)
        {
            return 0;
        }

        return scaled >= Complete ? 1 : Math.Clamp((scaled - 1d) / Scale, 0, 1);
    }

    /// <summary>The progress state a <c>TBPFLAG</c> stands for; a value it does not name reads as none.</summary>
    public static ProgressState State(nint flag) => (int)flag switch
    {
        1 => ProgressState.Indeterminate,
        2 => ProgressState.Normal,
        4 => ProgressState.Error,
        8 => ProgressState.Paused,
        _ => ProgressState.None,
    };

    /// <summary>The update a message makes, or null when it is not one of the four.</summary>
    public TaskbarUpdate? Decode(TaskbarMessage message)
    {
        var window = (nint)message.WParam;
        if (window == 0 || !Handles(message.Message))
        {
            return null;
        }

        lock (_gate)
        {
            switch (message.Message)
            {
                case SetProgressValue:
                    {
                        var current = Current(window);

                        // A value with no progress showing turns the plain bar on, as the shell does.
                        var state = current.State == ProgressState.None ? ProgressState.Normal : current.State;
                        return Remember(window, new WindowProgress(state, Fraction(message.LParam)));
                    }

                case SetProgressState:
                    {
                        var state = State(message.LParam);
                        if (state == ProgressState.None)
                        {
                            _progress.Remove(window);
                            return new TaskbarUpdate.Progress(window, WindowProgress.None);
                        }

                        double? value = state == ProgressState.Indeterminate ? null : Current(window).Value ?? 0;
                        return Remember(window, new WindowProgress(state, value));
                    }

                case SetOverlayIcon:
                    if (message.LParam == 0)
                    {
                        _overlays.Remove(window);
                        return new TaskbarUpdate.Overlay(window, null);
                    }

                    Trim(_overlays.Count, () => _overlays.RemoveWhere(handle => !_exists(handle)));
                    _overlays.Add(window);
                    return new TaskbarUpdate.Overlay(window, Badge(null));
                default:
                    {
                        // The description of an overlay that is not showing is not a badge.
                        if (!_overlays.Contains(window))
                        {
                            return new TaskbarUpdate.Overlay(window, null);
                        }

                        var text = message.LParam == 0 ? null : _description(window, message.LParam);
                        return new TaskbarUpdate.Overlay(window, Badge(string.IsNullOrEmpty(text) ? null : text));
                    }
            }
        }
    }

    // The icon's pixels are the sender's and gone when the call returns; the badge keeps the description, which is what is shown.
    private static WindowOverlay Badge(string? description) => new(new IconRef.Named("overlay"), description);

    private WindowProgress Current(nint window) => _progress.GetValueOrDefault(window) ?? WindowProgress.None;

    private TaskbarUpdate.Progress Remember(nint window, WindowProgress progress)
    {
        Trim(_progress.Count, () =>
        {
            foreach (var handle in _progress.Keys.Where(handle => !_exists(handle)).ToList())
            {
                _progress.Remove(handle);
            }
        });
        _progress[window] = progress;
        return new TaskbarUpdate.Progress(window, progress);
    }

    private static void Trim(int count, Action drop)
    {
        if (count >= MostTracked)
        {
            drop();
        }
    }

    /// <summary>
    /// The string in a <c>SHAllocShared</c> block. The sender made it for this process, and the lock names the process
    /// that made it: the client window's, with this one tried as well because the shell's own callers differ in which.
    /// </summary>
    private static unsafe string? ReadShared(nint client, nint shared)
    {
        Native.GetWindowThreadProcessId(client, out var sender);
        foreach (var source in new[] { sender, (uint)Environment.ProcessId })
        {
            if (source == 0)
            {
                continue;
            }

            var view = Native.SHLockShared(shared, source);
            if (view == 0)
            {
                continue;
            }

            try
            {
                var text = (char*)view;
                var length = 0;
                while (length < MostDescription && text[length] != '\0')
                {
                    length++;
                }

                return new string(text, 0, length);
            }
            finally
            {
                Native.SHUnlockShared(view);
            }
        }

        return null;
    }
}
