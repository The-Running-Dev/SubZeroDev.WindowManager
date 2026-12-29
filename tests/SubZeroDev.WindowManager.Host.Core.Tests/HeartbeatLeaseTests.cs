namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class HeartbeatLeaseTests
{
    [Fact]
    public void An_unanswered_ping_expires_ten_seconds_after_the_last_reply()
    {
        var lease = new HeartbeatLease(0, 10000);
        for (var now = 1000; now <= 5000; now += 1000) lease.Check(now);
        lease.Sent();
        for (var now = 6000; now < 10000; now += 1000) Assert.False(lease.Check(now).Expired);
        Assert.True(lease.Check(10000).Expired);
    }

    [Fact]
    public void A_host_pause_preserves_an_outstanding_ping_and_grants_one_full_deadline()
    {
        var lease = new HeartbeatLease(0, 10000);
        lease.Sent();
        Assert.Equal(35000, lease.Check(35000).DelayedMs);
        for (var now = 36000; now < 45000; now += 1000) Assert.False(lease.Check(now).Expired);
        Assert.True(lease.Check(45000).Expired);
    }

    [Fact]
    public void A_reply_clears_the_deadline_and_failed_retries_cannot_extend_it()
    {
        var lease = new HeartbeatLease(0, 10000);
        lease.Sent();
        lease.Replied(0);
        for (var now = 1000; now <= 20000; now += 1000) Assert.False(lease.Check(now).Expired);
        lease.Replied(20000);
        lease.Sent();
        for (var now = 21000; now < 30000; now += 1000)
        {
            lease.Sent();
            Assert.False(lease.Check(now).Expired);
        }
        Assert.True(lease.Check(30000).Expired);
    }
}
