using SubZeroDev.WindowManager.Host.Platform;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

/// <summary>Slice S31: the Alt tap the host sends to win the foreground must not look like the user releasing Alt.</summary>
public sealed class ForegroundAltTapTests
{
    [Fact]
    public void S31_every_key_of_the_foreground_alt_tap_carries_the_hook_marker()
    {
        var tap = ForegroundService.AltTap();

        Assert.Equal(4, tap.Length);
        Assert.All(tap, input => Assert.Equal(WindowsKeyHook.MaskMarker, input.ExtraInfo));
    }

    [Fact]
    public void S31_the_foreground_alt_tap_presses_alt_around_a_key_of_no_meaning()
    {
        var tap = ForegroundService.AltTap();

        Assert.Equal([(ushort)0x12, (ushort)0xE8, (ushort)0xE8, (ushort)0x12], tap.Select(input => input.VirtualKey));
        Assert.Equal([false, false, true, true], tap.Select(input => (input.Flags & 2) != 0));
    }
}
