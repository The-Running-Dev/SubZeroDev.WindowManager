using SubZeroDev.WindowManager.Host.Platform;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class WindowAppIdCacheTests
{
    [Fact]
    public void Show_during_identity_read_does_not_publish_a_hidden_window_miss()
    {
        var cache = new WindowAppIdCache();
        var print = new WindowFingerprint(1, 2, 3, "fixture");
        var visible = false;
        string? identity = null;
        Assert.Null(cache.Read(42, print, _ => visible, _ =>
        {
            // Creation read returns no ID while the application concurrently
            // assigns its property and shows the window before cache publication.
            var beforeShow = identity;
            identity = "fixture.application";
            visible = true;
            return beforeShow;
        }));
        Assert.Equal("fixture.application", cache.Read(42, print, _ => visible, _ => identity));
    }

    [Fact]
    public void Visible_negative_reads_are_throttled_and_reused_handles_are_invalidated()
    {
        var cache = new WindowAppIdCache();
        var print = new WindowFingerprint(1, 2, 3, "fixture");
        var reads = 0;
        string? Read(nint _) { reads++; return null; }
        Assert.Null(cache.Read(42, print, _ => true, Read));
        Assert.Null(cache.Read(42, print, _ => true, Read));
        Assert.Equal(1, reads);
        Assert.Equal("new.application", cache.Read(42, new WindowFingerprint(4, 5, 6, "fixture"), _ => true, _ => "new.application"));
    }
}
