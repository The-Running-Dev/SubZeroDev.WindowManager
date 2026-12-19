using System.Security.Cryptography;
using System.Runtime.InteropServices;
using System.Text.Json.Nodes;

namespace SubZeroDev.WindowManager.EndToEnd.Tests;

/// <summary>Slice S14: the two shipped sample looks load in the real host and switch without touching the plugins.</summary>
public sealed partial class SampleLookTests
{
    private const string Glass = "subzerodev.sample-glass";
    private const string Retro = "subzerodev.sample-retro";
    private static readonly string[] Plugins = ["subzerodev.launcher", "subzerodev.running-windows", "subzerodev.clock"];
    private static readonly TimeSpan Startup = TimeSpan.FromSeconds(20);
    private static readonly TimeSpan Settle = TimeSpan.FromSeconds(5);

    [Theory]
    [InlineData(Glass, "Acrylic")]
    [InlineData(Retro, "None")]
    public async Task S14_1_each_sample_preset_loads_in_the_host_with_no_theme_errors(string preset, string backdrop)
    {
        HostRun.RequireDesktop();
        using var run = HostRun.Create();
        WriteSettings(run, preset);
        run.Start(HostRun.HostExe);

        var status = await run.WaitForAsync(s => (string?)s["theme"]!["id"] == preset && Live(s), Startup);

        var theme = status["theme"]!;
        Assert.Equal("BuiltIn", (string?)theme["source"]);
        Assert.Equal(backdrop, (string?)theme["backdrop"]);
        Assert.Equal(preset, (string?)theme["palette"]);
        Assert.True((bool)theme["lastApply"]!["applied"]!);
        Assert.Empty(theme["lastApply"]!["errors"]!.AsArray());
        Assert.Empty(theme["errors"]!.AsArray());
        Assert.Contains(theme["assetPacks"]!.AsArray(), pack => (string?)pack!["label"] == "pack:" + preset && (string?)pack["health"] == "Valid");
        Assert.Equal(0, await run.StopAsync());
    }

    [Fact]
    public async Task S14_3_switching_between_the_samples_restarts_no_worker_and_changes_no_plugin_settings()
    {
        HostRun.RequireDesktop();
        using var run = HostRun.Create();
        WriteSettings(run, Glass);
        run.Start(HostRun.HostExe);
        var before = await run.WaitForAsync(s => (string?)s["theme"]!["id"] == Glass && Live(s), Startup);
        var pids = Pids(before);
        var files = PluginSettings(run);

        WriteSettings(run, Retro);
        var retro = await run.WaitForAsync(s => (string?)s["theme"]!["id"] == Retro, Settle);
        Assert.Equal("None", (string?)retro["theme"]!["backdrop"]);
        Assert.Equal(pids, Pids(retro));

        WriteSettings(run, Glass);
        var glass = await run.WaitForAsync(s => (string?)s["theme"]!["id"] == Glass, Settle);
        Assert.Equal("Acrylic", (string?)glass["theme"]!["backdrop"]);
        Assert.Equal(pids, Pids(glass));
        Assert.True(Live(glass));

        Assert.Equal(files, PluginSettings(run));
        Assert.Equal(0, await run.StopAsync());
    }

    [Fact]
    public async Task Sample_surface_has_no_native_frame_and_glass_shape_is_cleared_on_retro_reload()
    {
        HostRun.RequireDesktop();
        using var run = HostRun.Create();
        WriteSettings(run, Glass);
        var layout = JsonNode.Parse(File.ReadAllText(Path.Combine(HostRun.ContentDirectory, "layouts", "subzerodev.sample.json")))!;
        layout["panels"]![0]!["behaviour"] = "overlay";
        run.WriteDataFile(Path.Combine("layouts", "subzerodev.sample.json"), layout.ToJsonString());
        run.Start(HostRun.HostExe);
        var status = await run.WaitForAsync(s => (string?)s["theme"]!["id"] == Glass && Live(s), Startup);
        var handle = (nint)(long)status["panels"]![0]!["handle"]!;
        var region = CreateRectRgn(0, 0, 0, 0);
        Assert.NotEqual(0, region);
        try
        {
            await AssertShapeAsync(handle, region, rounded: true);
            Assert.Equal(0, GetWindowLongPtrW(handle, -16) & 0x00C40000);
            var frame = ReadShape(handle, region);
            Assert.Equal(frame.Window.Right - frame.Window.Left, frame.Client.Right);
            Assert.Equal(frame.Window.Bottom - frame.Window.Top, frame.Client.Bottom);

            // Exercise the same zero-content layout as an auto-hide strip without
            // moving the real cursor. An overlay avoids shell app-bar reflow.
            Resize(handle, frame.Client.Right, 2);
            await AssertShapeAsync(handle, region, rounded: false);
            Resize(handle, frame.Client.Right, frame.Client.Bottom);
            await AssertShapeAsync(handle, region, rounded: true);

            WriteSettings(run, Retro);
            await run.WaitForAsync(s => (string?)s["theme"]!["id"] == Retro, Settle);
            await AssertShapeAsync(handle, region, rounded: false);

            WriteSettings(run, Glass);
            await run.WaitForAsync(s => (string?)s["theme"]!["id"] == Glass, Settle);
            await AssertShapeAsync(handle, region, rounded: true);
        }
        finally
        {
            DeleteObject(region);
        }

        Assert.Equal(0, await run.StopAsync());
    }

    private static async Task AssertShapeAsync(nint handle, nint region, bool rounded)
    {
        var deadline = DateTime.UtcNow + Settle;
        do
        {
            var native = ReadShape(handle, region);
            var kind = native.Kind;
            if (!rounded && kind == 0)
            {
                return; // A null window region restores the complete rectangular HWND.
            }

            if (rounded && kind == 3)
            {
                var (box, window, scale) = (native.Box, native.Window, native.Scale);
                if (Math.Abs(box.Left - Math.Round(8 * scale)) > 1 || Math.Abs(box.Top - Math.Round(4 * scale)) > 1)
                {
                    await Task.Delay(50, TestContext.Current.CancellationToken);
                    continue; // WinUI can publish the first layout before adopting the monitor's DPI.
                }
                Assert.InRange(box.Left, (int)Math.Round(8 * scale) - 1, (int)Math.Round(8 * scale) + 1);
                Assert.InRange(box.Top, (int)Math.Round(4 * scale) - 1, (int)Math.Round(4 * scale) + 1);
                Assert.True(box.Right < window.Right - window.Left);
                Assert.True(box.Bottom < window.Bottom - window.Top);
                Assert.False(PtInRegion(region, box.Left, box.Top));
                Assert.True(PtInRegion(region, (box.Left + box.Right) / 2, (box.Top + box.Bottom) / 2));
                return;
            }

            await Task.Delay(50, TestContext.Current.CancellationToken);
        }
        while (DateTime.UtcNow < deadline);
        var last = ReadShape(handle, region);
        Assert.Fail($"The native window region did not become {(rounded ? "a rounded inset" : "rectangular")}: kind={last.Kind}, height={last.Client.Bottom}, region=[{last.Box.Left},{last.Box.Top},{last.Box.Right},{last.Box.Bottom}].");
    }

    private static (int Kind, Rect Box, Rect Window, Rect Client, double Scale) ReadShape(nint handle, nint region)
    {
        // GetWindowRgn/GetWindowRect are virtualized to the calling thread's DPI.
        // Keep this synchronous so the awareness context never spans an await.
        var previous = SetThreadDpiAwarenessContext(-4);
        try
        {
            var kind = GetWindowRgn(handle, region);
            GetRgnBox(region, out var box);
            Assert.True(GetWindowRect(handle, out var window));
            Assert.True(GetClientRect(handle, out var client));
            return (kind, box, window, client, GetDpiForWindow(handle) / 96d);
        }
        finally
        {
            SetThreadDpiAwarenessContext(previous);
        }
    }

    private static void Resize(nint handle, int width, int height)
    {
        var previous = SetThreadDpiAwarenessContext(-4);
        try
        {
            Assert.True(SetWindowPos(handle, 0, 0, 0, width, height, 0x16));
        }
        finally
        {
            SetThreadDpiAwarenessContext(previous);
        }
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int Left, Top, Right, Bottom; }
    [LibraryImport("gdi32.dll")] private static partial nint CreateRectRgn(int left, int top, int right, int bottom);
    [LibraryImport("gdi32.dll")] private static partial int GetRgnBox(nint region, out Rect rect);
    [LibraryImport("gdi32.dll")][return: MarshalAs(UnmanagedType.Bool)] private static partial bool PtInRegion(nint region, int x, int y);
    [LibraryImport("gdi32.dll")][return: MarshalAs(UnmanagedType.Bool)] private static partial bool DeleteObject(nint handle);
    [LibraryImport("user32.dll")] private static partial int GetWindowRgn(nint handle, nint region);
    [LibraryImport("user32.dll")] private static partial nint GetWindowLongPtrW(nint handle, int index);
    [LibraryImport("user32.dll")] private static partial uint GetDpiForWindow(nint handle);
    [LibraryImport("user32.dll")] private static partial nint SetThreadDpiAwarenessContext(nint context);
    [LibraryImport("user32.dll")][return: MarshalAs(UnmanagedType.Bool)] private static partial bool GetWindowRect(nint handle, out Rect rect);
    [LibraryImport("user32.dll")][return: MarshalAs(UnmanagedType.Bool)] private static partial bool GetClientRect(nint handle, out Rect rect);
    [LibraryImport("user32.dll")][return: MarshalAs(UnmanagedType.Bool)] private static partial bool SetWindowPos(nint handle, nint after, int x, int y, int width, int height, uint flags);

    private static bool Live(JsonObject status) =>
        Plugins.All(id => status["contributions"]!.AsArray().Any(c => (string?)c!["plugin"] == id && c["reason"] is null))
        && Plugins.All(id => status["plugins"]!.AsArray().Any(p => (string?)p!["id"] == id && p["pid"] is not null));

    private static string Pids(JsonObject status) =>
        string.Join(",", Plugins.Select(id => (int?)status["plugins"]!.AsArray().First(p => (string?)p!["id"] == id)!["pid"]));

    private static string PluginSettings(HostRun run)
    {
        var folder = Path.Combine(run.DataRoot, "plugin-settings");
        if (!Directory.Exists(folder))
        {
            return "";
        }

        return string.Join("\n", Directory.EnumerateFiles(folder, "*", SearchOption.AllDirectories)
            .Order(StringComparer.Ordinal)
            .Select(file => $"{Path.GetRelativePath(folder, file)}={Convert.ToHexString(SHA256.HashData(File.ReadAllBytes(file)))}"));
    }

    private static void WriteSettings(HostRun run, string preset) =>
        run.WriteDataFile("settings.json", new JsonObject { ["schemaVersion"] = 1, ["activePreset"] = preset }.ToJsonString());
}
