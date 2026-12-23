namespace SubZeroDev.WindowManager.Recovery;

/// <summary>Reads the escape key after the shell's sign-in desktop becomes interactive.</summary>
public static class ShiftEscape
{
    public static async Task<bool> ReadAsync(Func<bool> held, Func<bool> inputDesktopActive, Func<Task> poll)
    {
        if (inputDesktopActive() && held()) { return true; }

        // A shell may start on Default while Winlogon still owns input. A zero
        // key state then means unreadable, not released. Bound the transition
        // wait and allow a fresh keyboard edge after Windows resets its state,
        // including when the desktop became active before the first key read.
        for (var i = 0; i < 50 && !inputDesktopActive(); i++) { await poll(); }
        // Allow one full keyboard refresh interval plus delivery latency.
        for (var i = 0; i < 31; i++)
        {
            if (inputDesktopActive() && held()) { return true; }
            await poll();
        }
        return inputDesktopActive() && held();
    }
}
