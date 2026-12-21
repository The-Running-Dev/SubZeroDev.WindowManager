using System.Diagnostics;
using SubZeroDev.WindowManager.Host.Core;
using SubZeroDev.WindowManager.Host.Platform;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class WorkerLauncherTests
{
    [Fact]
    public async Task Disposing_one_worker_kills_its_descendants_and_keeps_the_other_worker()
    {
        using var launcher = new WorkerLauncher();
        var executable = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "cmd.exe");
        var info = new WorkerStartInfo(executable,
            ["/d", "/c", "powershell.exe -NoProfile -NonInteractive -Command Start-Sleep -Seconds 120"],
            Path.GetTempPath());
        var firstResult = await launcher.StartAsync(info, TestContext.Current.CancellationToken);
        Assert.True(firstResult.Ok, firstResult.Error?.ToString());
        using var first = Assert.IsAssignableFrom<IWorkerProcess>(firstResult.Value);
        var secondResult = await launcher.StartAsync(info, TestContext.Current.CancellationToken);
        Assert.True(secondResult.Ok, secondResult.Error?.ToString());
        using var second = Assert.IsAssignableFrom<IWorkerProcess>(secondResult.Value);
        Assert.True(SpinWait.SpinUntil(() => launcher.JobProcessIds().Count >= 4, TimeSpan.FromSeconds(15)),
            "Both native workers must create their child processes inside their jobs.");
        var before = launcher.JobProcessIds();
        Assert.Contains(first.ProcessId, before);
        Assert.Contains(second.ProcessId, before);
        // Retain every process before closing its job: enumeration after removal
        // alone cannot establish that its descendants actually exited.
        var captured = before.Select(Process.GetProcessById).ToArray();
        using var firstProcess = Process.GetProcessById(first.ProcessId);
        first.Dispose();
        Assert.True(firstProcess.WaitForExit(10000));
        var remaining = launcher.JobProcessIds();
        Assert.DoesNotContain(first.ProcessId, remaining);
        Assert.Contains(second.ProcessId, remaining);
        // Windows may add a console helper to this job. Require the retained
        // worker and its child without assuming an exact OS-owned process count.
        Assert.True(remaining.Count >= 2, "The other worker and its descendants must remain alive.");
        foreach (var process in captured)
        {
            if (!remaining.Contains(process.Id)) Assert.True(process.WaitForExit(10000));
            process.Dispose();
        }
        var retained = remaining.Select(Process.GetProcessById).ToArray();
        try
        {
            launcher.Dispose();
            foreach (var process in retained)
                Assert.True(process.WaitForExit(10000), "Closing the launcher must kill workers and descendants.");
            Assert.Empty(launcher.JobProcessIds());
        }
        finally
        {
            foreach (var process in retained) process.Dispose();
        }
    }
}
