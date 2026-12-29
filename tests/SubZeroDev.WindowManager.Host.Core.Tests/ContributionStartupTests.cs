using System.Collections.Concurrent;
using System.Text.Json;
using System.Text.Json.Nodes;
using SubZeroDev.WindowManager.Host.Core.Diagnostics;
using SubZeroDev.WindowManager.Protocol;
using LogLevel = SubZeroDev.WindowManager.Host.Core.Diagnostics.LogLevel;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class ContributionStartupTests
{
    [Fact]
    public async Task A_create_timeout_does_not_replace_an_already_live_view_with_a_fault()
    {
        await using var world = new World();
        await world.StartAsync();
        await world.PublishAsync(world.Channel);
        world.Channel.Result.SetResult(CoreErrorCode.Timeout);
        await world.WaitForFailureAsync();
        Assert.Null(world.Host.Describe(world.Id)!.Reason);
        Assert.NotNull(world.Host.Describe(world.Id)!.View);
    }

    [Theory]
    [InlineData(CoreErrorCode.Timeout, false)]
    [InlineData(CoreErrorCode.CommandFailed, true)]
    public async Task A_create_failure_without_a_view_or_an_explicit_refusal_still_faults(CoreErrorCode error, bool publish)
    {
        await using var world = new World();
        await world.StartAsync();
        if (publish) await world.PublishAsync(world.Channel);
        world.Channel.Result.SetResult(error);
        await world.WaitForFailureAsync();
        Assert.Equal(PlaceholderReason.Faulted, world.Host.Describe(world.Id)!.Reason);
    }

    [Fact]
    public async Task A_failure_from_a_previous_worker_cannot_fault_its_replacement_view()
    {
        await using var world = new World();
        await world.StartAsync();
        var old = world.Channel;
        world.Supervisor.Change(PluginState.Stopped);
        await world.BarrierAsync();
        var replacement = new FakeChannel();
        world.Supervisor.Channel = replacement;
        world.Supervisor.Change(PluginState.Running);
        await replacement.Started.Task.WaitAsync(TimeSpan.FromSeconds(5), TestContext.Current.CancellationToken);
        await world.PublishAsync(replacement);
        old.Result.SetResult(CoreErrorCode.CommandFailed);
        await world.WaitForFailureAsync();
        Assert.Null(world.Host.Describe(world.Id)!.Reason);
        Assert.NotNull(world.Host.Describe(world.Id)!.View);
        replacement.Result.TrySetResult(null);
    }

    private sealed class World : IAsyncDisposable, IHostLog, IPluginLogs
    {
        public Guid Id { get; } = Guid.NewGuid();
        public FakeSupervisor Supervisor { get; } = new();
        public FakeChannel Channel => Supervisor.Channel;
        public ContributionHost Host { get; }
        private readonly ConcurrentQueue<string> _messages = new();

        public World() => Host = new ContributionHost(Supervisor, new FakeCatalog(), this, this);

        public async Task StartAsync()
        {
            Host.SetPlacements([new InstancePlacement(new ContributionInstance(Id, "test.startup", "button", new JsonObject(), 1),
                new SurfaceContext("monitor", 1, Orientation.Horizontal, PanelEdge.Bottom))]);
            await Channel.Started.Task.WaitAsync(TimeSpan.FromSeconds(5));
        }

        public async Task PublishAsync(FakeChannel channel)
        {
            channel.Publish(Id);
            await BarrierAsync();
            Assert.NotNull(Host.Describe(Id)!.View);
        }

        public async Task WaitForFailureAsync()
        {
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(5));
            while (!_messages.Any(message => message.Contains("instance.create", StringComparison.Ordinal)))
                await Task.Delay(5, timeout.Token);
            await BarrierAsync();
        }

        public Task<Outcome> BarrierAsync() => Host.NotifyPopupClosedAsync("test.startup", "unused", PopupCloseReason.Requested);
        public void Write(string pluginId, string level, string message) => _messages.Enqueue(message);
        public void Write(LogLevel level, string area, string message) => _messages.Enqueue(message);
        public async ValueTask DisposeAsync()
        {
            Channel.Result.TrySetResult(null);
            await Host.DisposeAsync();
        }
    }

    private sealed class FakeChannel : IWorkerChannel
    {
        public string PluginId => "test.startup";
        public int ProcessId => 1;
        public TaskCompletionSource Started { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
        public TaskCompletionSource<CoreErrorCode?> Result { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
        public event EventHandler<WorkerNotification>? NotificationReceived;

        public async Task<Outcome<TResult>> RequestAsync<TParams, TResult>(string method, TParams args, TimeSpan timeout, CancellationToken ct)
        {
            Assert.Equal(Methods.InstanceCreate, method);
            Started.SetResult();
            return await Result.Task.WaitAsync(ct) is { } error
                ? Outcome<TResult>.Fail(error, "delayed create result") : Outcome<TResult>.Success(default!);
        }

        public Outcome Notify<TParams>(string method, TParams args) => Outcome.Success;
        public void Publish(Guid id) => NotificationReceived?.Invoke(this, new WorkerNotification(Methods.ViewSet,
            JsonSerializer.SerializeToElement(new ViewSetParams(id.ToString("D"), 1,
                new ViewNode("root", ElementKind.Text, Props: new Dictionary<string, JsonNode?> { ["text"] = JsonValue.Create("Ready") })), ProtocolJson.Options)));
    }

    private sealed class FakeSupervisor : IPluginSupervisor
    {
        public FakeChannel Channel { get; set; } = new();
        private PluginState _state = PluginState.Running;
        public event EventHandler<PluginStatus>? StatusChanged;
        public void Change(PluginState state) { _state = state; StatusChanged?.Invoke(this, GetStatus("test.startup")); }
        public PluginStatus GetStatus(string pluginId) => new(pluginId, _state, 1, null, [], []);
        public IReadOnlyList<PluginStatus> All => [GetStatus("test.startup")];
        public Task<Outcome> EnsureRunningAsync(string pluginId, CancellationToken ct) => Task.FromResult(Outcome.Success);
        public Task StopAsync(string pluginId, CancellationToken ct) => Task.CompletedTask;
        public Task StopAllAsync(CancellationToken ct) => Task.CompletedTask;
        public Task<Outcome> RetryAsync(string pluginId, CancellationToken ct) => Task.FromResult(Outcome.Success);
        public IWorkerChannel? GetChannel(string pluginId) => _state == PluginState.Running ? Channel : null;
    }

    private sealed class FakeCatalog : IPackageCatalog
    {
        private readonly PluginManifest _manifest = PluginManifestReader.Parse(JsonNode.Parse("""
            {"manifestVersion":1,"id":"test.startup","version":"1.0.0","displayName":"Startup","publisher":"Test","description":"Test",
             "hostApi":"^1.0","entry":{"path":"test.exe"},"modes":["coexistence"],
             "contributions":[{"id":"button","kind":"panelItem","displayName":"Button","multiInstance":false}],"commands":[]}
            """)!.AsObject(), [])!;
#pragma warning disable CS0067
        public event EventHandler<CatalogChangedEventArgs>? Changed;
#pragma warning restore CS0067
        public IReadOnlyList<PackageRecord> All(PackageKind kind) => [];
        public PluginManifest? GetManifest(string pluginId) => _manifest;
        public Task<Outcome<PackageRecord>> InstallAsync(PackageKind kind, string zipOrFolderPath, CancellationToken ct) => throw new NotSupportedException();
        public Task<Outcome> RemoveAsync(PackageKind kind, string id, CancellationToken ct) => throw new NotSupportedException();
    }
}
