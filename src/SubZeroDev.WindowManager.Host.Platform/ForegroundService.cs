using SubZeroDev.WindowManager.Host.Core;

namespace SubZeroDev.WindowManager.Host.Platform;

/// <summary>Grants foreground rights to workers and activates or minimises top-level windows.</summary>
public sealed class ForegroundService : IForegroundService
{
    private const int ConfirmMilliseconds = 250;
    private const int ConfirmPollMilliseconds = 25;

    public void AllowForeground(int processId) => Native.AllowSetForegroundWindow(processId);

    public Task<Outcome> ActivateWindowAsync(nint hwnd, CancellationToken ct) => Task.Run(() => Activate(hwnd), ct);

    /// <summary>
    /// Activates and reports what is known: <see cref="ActivationResult.Foreground"/> only when the window holds the foreground
    /// within about 250 ms, <see cref="ActivationResult.Requested"/> when Windows accepted the request but has not confirmed it.
    /// </summary>
    public Task<Outcome<ActivationResult>> ActivateConfirmedAsync(nint hwnd, CancellationToken ct) => Task.Run(async () =>
    {
        var outcome = Activate(hwnd);
        if (outcome.Ok)
        {
            return Outcome<ActivationResult>.Success(ActivationResult.Foreground);
        }

        if (outcome.Error!.Code != CoreErrorCode.ForegroundDenied)
        {
            return Outcome<ActivationResult>.Fail(outcome.Error);
        }

        // The request was refused or is still in flight: give it a short window to land before settling for "requested".
        for (var waited = 0; waited < ConfirmMilliseconds; waited += ConfirmPollMilliseconds)
        {
            if (!Native.IsWindow(hwnd))
            {
                return Outcome<ActivationResult>.Fail(CoreErrorCode.WindowGone, $"Window 0x{hwnd:X} no longer exists.");
            }

            if (Native.GetForegroundWindow() == hwnd)
            {
                return Outcome<ActivationResult>.Success(ActivationResult.Foreground);
            }

            await Task.Delay(ConfirmPollMilliseconds, ct).ConfigureAwait(false);
        }

        return Native.IsWindow(hwnd)
            ? Outcome<ActivationResult>.Success(Native.GetForegroundWindow() == hwnd ? ActivationResult.Foreground : ActivationResult.Requested)
            : Outcome<ActivationResult>.Fail(CoreErrorCode.WindowGone, $"Window 0x{hwnd:X} no longer exists.");
    }, ct);

    public Task<Outcome> MinimizeWindowAsync(nint hwnd, CancellationToken ct) => Task.Run(() =>
    {
        if (!Native.IsWindow(hwnd))
        {
            return Gone(hwnd);
        }

        Native.ShowWindow(hwnd, Native.SwMinimize);
        return Outcome.Success;
    }, ct);

    /// <summary>
    /// The Alt tap that unlocks the foreground. Every key carries the hook's own marker, so the key hook lets it through
    /// unseen: unmarked, the Alt release would end a physical Alt+Tab sequence early and commit it before the switcher opened (S31).
    /// </summary>
    internal static KeyboardInput[] AltTap() =>
    [
        new KeyboardInput { Type = Native.InputKeyboard, VirtualKey = Native.VkMenu, ExtraInfo = WindowsKeyHook.MaskMarker },
        new KeyboardInput { Type = Native.InputKeyboard, VirtualKey = 0xE8, ExtraInfo = WindowsKeyHook.MaskMarker },
        new KeyboardInput { Type = Native.InputKeyboard, VirtualKey = 0xE8, Flags = Native.KeyEventFKeyUp, ExtraInfo = WindowsKeyHook.MaskMarker },
        new KeyboardInput { Type = Native.InputKeyboard, VirtualKey = Native.VkMenu, Flags = Native.KeyEventFKeyUp, ExtraInfo = WindowsKeyHook.MaskMarker },
    ];

    private static Outcome Gone(nint hwnd) => Outcome.Fail(CoreErrorCode.WindowGone, $"Window 0x{hwnd:X} no longer exists.");

    private static unsafe Outcome Activate(nint hwnd)
    {
        if (!Native.IsWindow(hwnd))
        {
            return Gone(hwnd);
        }

        if (Native.IsIconic(hwnd))
        {
            Native.ShowWindow(hwnd, Native.SwRestore);
        }

        if (Native.SetForegroundWindow(hwnd) && Native.GetForegroundWindow() == hwnd)
        {
            return Outcome.Success;
        }

        // An Alt press makes this process the last one to receive input, which the foreground lock accepts. A key of no
        // meaning (0xE8, unassigned) goes in between, so Windows sees Alt used in a chord and opens no menu bar in the
        // window that is about to take the foreground (S31).
        var tap = AltTap();
        var inputs = stackalloc KeyboardInput[4];
        for (var i = 0; i < 4; i++)
        {
            inputs[i] = tap[i];
        }

        Native.SendInput(4, inputs, sizeof(KeyboardInput));
        if (Native.SetForegroundWindow(hwnd) && Native.GetForegroundWindow() == hwnd)
        {
            return Outcome.Success;
        }

        var current = Native.GetWindowThreadProcessId(Native.GetForegroundWindow(), out _);
        var self = Native.GetCurrentThreadId();
        if (current != 0 && current != self && Native.AttachThreadInput(self, current, true))
        {
            try
            {
                Native.BringWindowToTop(hwnd);
                Native.SetForegroundWindow(hwnd);
            }
            finally
            {
                Native.AttachThreadInput(self, current, false);
            }
        }

        if (Native.GetForegroundWindow() == hwnd)
        {
            return Outcome.Success;
        }

        var flash = new FlashWInfo
        {
            Size = (uint)sizeof(FlashWInfo),
            Window = hwnd,
            Flags = Native.FlashwAll | Native.FlashwTimerNoFg,
        };
        Native.FlashWindowEx(ref flash);
        return Outcome.Fail(CoreErrorCode.ForegroundDenied, $"Windows refused to activate 0x{hwnd:X}; its taskbar button flashes instead.");
    }
}
