namespace SubZeroDev.WindowManager.Recovery;

/// <summary>
/// How long a watched host has gone without answering a ping. A host that has not answered yet may still be
/// starting, and the first start after an install can take more than 30 s, so it is given longer than one that
/// has already answered. Silence is counted at most 2 s at a time, so a machine waking from sleep does not count
/// the sleep as a hang.
/// </summary>
/// <param name="starting">True for a host just started; false for a running one the guardian attached to.</param>
public sealed class PingSilence(bool starting)
{
    public static readonly TimeSpan StartLimit = TimeSpan.FromSeconds(90);
    public static readonly TimeSpan AnswerLimit = TimeSpan.FromSeconds(30);
    private static readonly TimeSpan MaxStep = TimeSpan.FromSeconds(2);

    private TimeSpan _silent;
    private bool _starting = starting;

    public TimeSpan Limit => _starting ? StartLimit : AnswerLimit;

    /// <summary>Counts the time since the last call; true when the host has been silent for longer than <see cref="Limit"/>.</summary>
    public bool IsHung(TimeSpan elapsed, bool answered)
    {
        if (answered)
        {
            _silent = TimeSpan.Zero;
            _starting = false;
            return false;
        }

        _silent += elapsed < MaxStep ? elapsed : MaxStep;
        return _silent > Limit;
    }
}
