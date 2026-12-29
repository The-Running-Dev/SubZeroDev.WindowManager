using System.Text.Json;
using SubZeroDev.WindowManager.Sdk;

namespace Acceptance.WindowLifetimes;

public static class Program
{
    public static Task<int> Main(string[] args) => args is ["--windows", var state, var control]
        ? Task.FromResult(NativeWindows.Run(state, control))
        : PluginRuntime.RunAsync<Observer>(args);
}

public sealed class Observer : Plugin
{
    private readonly Lock _gate = new();
    private ShellViewSource? _source;
    private string _path = string.Empty;

    protected override Task OnStartAsync(CancellationToken ct)
    {
        Directory.CreateDirectory(Context.DataDirectory);
        _path = Path.Combine(Context.DataDirectory, "windows.jsonl");
        _source = new ShellViewSource(Context.Feeds);
        _source.Changed += Record;
        if (_source.Current is { } current) Record(current);
        return Task.CompletedTask;
    }

    private void Record(ShellView view)
    {
        // Never export unrelated application titles, paths or notifications.
        var windows = view.Windows.Windows.Where(w => w.Title.StartsWith("WM-ACC-LIFETIME", StringComparison.Ordinal))
            .Select(w => new { w.WindowKey, w.Hwnd, w.ProcessId, w.Title, w.DesktopId, w.OwnerKey }).ToArray();
        var line = JsonSerializer.Serialize(new { ObserverPid = Environment.ProcessId, view.Revision, view.Stale, Windows = windows });
        lock (_gate) File.AppendAllText(_path, line + "\n");
    }

    protected override Task OnStopAsync(CancellationToken ct)
    {
        _source?.Dispose();
        return Task.CompletedTask;
    }

    protected override ContributionInstance CreateInstance(InstanceRequest request) => new Status(request);

    private sealed class Status(InstanceRequest request) : ContributionInstance(request)
    {
        protected override Task OnCreatedAsync(CancellationToken ct)
        {
            Surface.SetView(View.Text("observer", "VM observer"));
            return Task.CompletedTask;
        }
    }
}
