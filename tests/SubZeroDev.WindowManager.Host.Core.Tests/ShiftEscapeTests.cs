using SubZeroDev.WindowManager.Recovery;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class ShiftEscapeTests
{
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task An_interactive_desktop_reads_the_real_key_without_a_startup_delay(bool held)
    {
        Assert.Equal(held, await ShiftEscape.ReadAsync(() => held, () => true,
            () => throw new InvalidOperationException("An established desktop must not wait.")));
    }

    [Fact]
    public async Task Sign_in_waits_for_the_input_desktop_and_the_first_fresh_key_edge()
    {
        var ticks = 0;
        Assert.True(await ShiftEscape.ReadAsync(() => ticks >= 15, () => ticks >= 10,
            () => { ticks++; return Task.CompletedTask; }));
        Assert.Equal(15, ticks);
    }

    [Fact]
    public async Task An_unavailable_desktop_cannot_supply_a_stale_held_key_or_wait_forever()
    {
        var ticks = 0;
        Assert.False(await ShiftEscape.ReadAsync(() => true, () => false,
            () => { ticks++; return Task.CompletedTask; }));
        Assert.Equal(71, ticks);
    }

    [Fact]
    public async Task Sign_in_without_shift_eventually_starts_the_shell()
    {
        var ticks = 0;
        Assert.False(await ShiftEscape.ReadAsync(() => false, () => ticks >= 10,
            () => { ticks++; return Task.CompletedTask; }));
        Assert.Equal(31, ticks);
    }
}
