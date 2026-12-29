using SubZeroDev.WindowManager.Recovery;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class ShiftEscapeTests
{
    [Fact]
    public async Task A_held_key_on_an_interactive_desktop_bypasses_without_a_delay()
    {
        Assert.True(await ShiftEscape.ReadAsync(() => true, () => true,
            () => throw new InvalidOperationException("An already held key must not wait.")));
    }

    [Fact]
    public async Task An_already_active_sign_in_desktop_waits_for_the_first_fresh_key_edge()
    {
        var ticks = 0;
        Assert.True(await ShiftEscape.ReadAsync(() => ticks >= 15, () => true,
            () => { ticks++; return Task.CompletedTask; }));
        Assert.Equal(15, ticks);
    }

    [Fact]
    public async Task A_fresh_key_edge_survives_a_full_refresh_interval_and_delivery_latency()
    {
        var ticks = 0;
        Assert.True(await ShiftEscape.ReadAsync(() => ticks >= 28, () => true,
            () => { ticks++; return Task.CompletedTask; }));
        Assert.Equal(28, ticks);
    }

    [Fact]
    public async Task An_active_desktop_without_shift_has_a_bounded_key_window()
    {
        var ticks = 0;
        Assert.False(await ShiftEscape.ReadAsync(() => false, () => true,
            () => { ticks++; return Task.CompletedTask; }));
        Assert.Equal(31, ticks);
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
        Assert.Equal(81, ticks);
    }

    [Fact]
    public async Task Sign_in_without_shift_eventually_starts_the_shell()
    {
        var ticks = 0;
        Assert.False(await ShiftEscape.ReadAsync(() => false, () => ticks >= 10,
            () => { ticks++; return Task.CompletedTask; }));
        Assert.Equal(41, ticks);
    }
}
