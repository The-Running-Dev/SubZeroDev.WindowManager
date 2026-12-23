using SubZeroDev.WindowManager.Plugins.Indicators;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class SettingsActivationTests
{
    [Fact]
    public async Task A_throwing_uri_activation_counts_as_refused()
    {
        var failures = new List<Exception>();
        var launched = await SettingsActivation.TryUriAsync(
            () => throw new System.Runtime.InteropServices.COMException("broker", unchecked((int)0x80040900)), failures.Add);
        Assert.False(launched);
        Assert.Single(failures);
    }
}
