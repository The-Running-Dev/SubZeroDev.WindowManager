namespace SubZeroDev.WindowManager.Host.Core;

/// <summary>Monotonic reply deadline; only time in which the host could check counts against a worker.</summary>
internal sealed class HeartbeatLease(long started, long timeoutMs)
{
    private readonly Lock _gate = new();
    private long _lastCheck = started;
    private long _lastReply = started;
    private bool _unanswered;

    public void Sent()
    {
        lock (_gate)
        {
            _unanswered = true;
        }
    }

    public void Replied(long now)
    {
        lock (_gate)
        {
            _lastReply = now;
            _unanswered = false;
        }
    }

    public (long DelayedMs, long SilentMs, bool Expired) Check(long now)
    {
        lock (_gate)
        {
            var elapsed = now - _lastCheck;
            _lastCheck = now;
            var delayed = elapsed > timeoutMs / 2 ? elapsed : 0;
            if (delayed > 0)
            {
                // Keep the outstanding lease: resetting it to 'no request' lost timeout
                // protection while a request was still in flight after a scheduler pause.
                _lastReply = now;
            }

            var silent = now - _lastReply;
            return (delayed, silent, _unanswered && silent >= timeoutMs);
        }
    }
}
