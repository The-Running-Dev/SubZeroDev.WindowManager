using SubZeroDev.WindowManager.Recovery;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

/// <summary>Slice S4: when the guardian takes a silent host for a hung one.</summary>
public sealed class PingSilenceTests
{
    private static readonly TimeSpan Second = TimeSpan.FromSeconds(1);

    [Fact]
    public void S4_6_a_host_that_has_not_answered_yet_is_given_90_s()
    {
        var silence = new PingSilence(starting: true);

        Assert.Equal(91, SecondsUntilHung(silence));
    }

    [Fact]
    public void S4_6_a_host_that_has_answered_is_given_30_s()
    {
        var silence = new PingSilence(starting: true);
        for (var i = 0; i < 40; i++)
        {
            Assert.False(silence.IsHung(Second, answered: false));
        }

        Assert.False(silence.IsHung(Second, answered: true));

        Assert.Equal(31, SecondsUntilHung(silence));
    }

    [Fact]
    public void S4_6_an_attached_host_is_given_30_s()
    {
        Assert.Equal(31, SecondsUntilHung(new PingSilence(starting: false)));
    }

    [Fact]
    public void S4_6_a_long_gap_between_calls_counts_as_2_s()
    {
        var silence = new PingSilence(starting: false);

        Assert.False(silence.IsHung(TimeSpan.FromHours(8), answered: false));
        Assert.Equal(29, SecondsUntilHung(silence));
    }

    private static int SecondsUntilHung(PingSilence silence)
    {
        var seconds = 1;
        while (!silence.IsHung(Second, answered: false))
        {
            seconds++;
        }

        return seconds;
    }
}
