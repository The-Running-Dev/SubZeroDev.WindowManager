using System.Text.Json.Nodes;

namespace SubZeroDev.WindowManager.EndToEnd.Tests;

/// <summary>
/// Slice S25.6 with packaged binaries: the two host API version pairs, each against a real earlier release. They run
/// where <c>release.yml</c> has built a host API 1.0 release (the commit before S24 raised the host API to 1.1) and set
/// <c>SUBZERODEV_WM_HOST10_RELEASE_DIR</c> beside <c>SUBZERODEV_WM_RELEASE_DIR</c>. Elsewhere they are skipped.
/// </summary>
public sealed class VersionPairTests
{
    private const string ReleaseVariable = "SUBZERODEV_WM_RELEASE_DIR";
    private const string Host10Variable = "SUBZERODEV_WM_HOST10_RELEASE_DIR";
    private const string Clock = "subzerodev.clock";
    private const string RunningWindows = "subzerodev.running-windows";
    private static readonly TimeSpan Startup = TimeSpan.FromSeconds(30);

    [Fact]
    public async Task S25_6_a_1_1_plugin_on_a_1_0_host_is_refused_and_the_host_keeps_running()
    {
        var (current, host10) = Releases();
        HostRun.RequireDesktop();
        var scratch = NewScratch();
        try
        {
            Copy(host10, scratch);
            var plugin = Path.Combine("host", "content", "plugins", RunningWindows);
            Assert.Equal("^1.0", HostApiOf(Path.Combine(scratch, plugin)));

            // The current release's plugin, as shipped, replaces the 1.0 one inside the 1.0 host.
            ReplaceDirectory(Path.Combine(current, plugin), Path.Combine(scratch, plugin));
            Assert.Equal("^1.1", HostApiOf(Path.Combine(scratch, plugin)));

            using var run = HostRun.Create();
            run.WriteDefaultLayout((Guid.NewGuid(), Clock, "clock"), (Guid.NewGuid(), RunningWindows, "windows"));
            run.Start(Path.Combine(scratch, "host", "SubZeroDev.WindowManager.Host.exe"));
            var status = await run.WaitForAsync(s => HostRun.Texts(s, Clock).Count == 1 && Refused(s), Startup);

            // The 1.0 host refuses the 1.1 plugin and carries on: the clock beside it runs, the refused plugin never does,
            // and the host has no window model. The 1.0 catalog already rejects the newer manifest (health Invalid);
            // a host that accepted the manifest would mark the plugin Incompatible on its host API range instead.
            Assert.Null(status["windowModel"]);
            Assert.NotEqual("Running", PluginOf(status, RunningWindows)?["state"]?.GetValue<string>());
            Assert.Equal("Running", PluginOf(status, Clock)!["state"]!.GetValue<string>());
            Assert.Equal(0, await run.StopAsync());
        }
        finally
        {
            Directory.Delete(scratch, recursive: true);
        }
    }

    [Fact]
    public async Task S25_6_a_1_0_plugin_on_a_1_1_host_runs_unchanged()
    {
        var (current, host10) = Releases();
        HostRun.RequireDesktop();
        var scratch = NewScratch();
        try
        {
            Copy(current, scratch);
            var plugin = Path.Combine("host", "content", "plugins", Clock);
            Assert.Equal("^1.0", HostApiOf(Path.Combine(host10, plugin)));

            // The 1.0 release's clock, built against the 1.0 SDK and protocol, replaces the current one inside the 1.1 host.
            ReplaceDirectory(Path.Combine(host10, plugin), Path.Combine(scratch, plugin));
            Assert.Equal(
                File.ReadAllBytes(Path.Combine(host10, plugin, "SubZeroDev.WindowManager.Plugins.Clock.dll")),
                File.ReadAllBytes(Path.Combine(scratch, plugin, "SubZeroDev.WindowManager.Plugins.Clock.dll")));

            using var run = HostRun.Create();
            run.WriteDefaultLayout((Guid.NewGuid(), Clock, "clock"));
            run.Start(Path.Combine(scratch, "host", "SubZeroDev.WindowManager.Host.exe"));
            var status = await run.WaitForAsync(s => HostRun.Texts(s, Clock).Count == 1
                && PluginOf(s, Clock)?["state"]?.GetValue<string>() == "Running", Startup);

            Assert.Equal(0, (int)PluginOf(status, Clock)!["recentFaults"]!);
            Assert.NotNull(status["windowModel"]);
            Assert.Equal(0, await run.StopAsync());
        }
        finally
        {
            Directory.Delete(scratch, recursive: true);
        }
    }

    private static (string Current, string Host10) Releases()
    {
        var current = Environment.GetEnvironmentVariable(ReleaseVariable);
        var host10 = Environment.GetEnvironmentVariable(Host10Variable);
        if (string.IsNullOrEmpty(current) || string.IsNullOrEmpty(host10))
        {
            Assert.Skip($"Set {ReleaseVariable} and {Host10Variable} (an unpacked host API 1.0 release) to run this.");
        }

        return (current, host10);
    }

    private static string NewScratch() => Path.Combine(Path.GetTempPath(), "szd-pair-" + Guid.NewGuid().ToString("N")[..8]);

    private static string? HostApiOf(string pluginDirectory) =>
        (string?)JsonNode.Parse(File.ReadAllText(Path.Combine(pluginDirectory, "plugin.json")))!["hostApi"];

    private static bool Refused(JsonObject status)
    {
        var state = PluginOf(status, RunningWindows)?["state"]?.GetValue<string>();
        var health = status["catalog"]?.AsArray().FirstOrDefault(c => (string?)c!["id"] == RunningWindows)?["health"]?.GetValue<string>();
        return state == "Incompatible" || (state is null && health == "Invalid");
    }

    private static JsonObject? PluginOf(JsonObject status, string id) =>
        status["plugins"]!.AsArray().FirstOrDefault(p => (string?)p!["id"] == id)?.AsObject();

    private static void ReplaceDirectory(string source, string target)
    {
        Directory.Delete(target, recursive: true);
        Copy(source, target);
    }

    private static void Copy(string source, string target)
    {
        Directory.CreateDirectory(target);
        foreach (var directory in Directory.EnumerateDirectories(source, "*", SearchOption.AllDirectories))
        {
            Directory.CreateDirectory(Path.Combine(target, Path.GetRelativePath(source, directory)));
        }

        foreach (var file in Directory.EnumerateFiles(source, "*", SearchOption.AllDirectories))
        {
            File.Copy(file, Path.Combine(target, Path.GetRelativePath(source, file)), overwrite: true);
        }
    }
}
