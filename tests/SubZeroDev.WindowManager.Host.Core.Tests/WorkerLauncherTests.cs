using System.Diagnostics;
using SubZeroDev.WindowManager.Host.Core;
using SubZeroDev.WindowManager.Host.Platform;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class WorkerLauncherTests
{
    [Fact]
    public async Task Disposing_a_worker_keeps_what_it_started_until_the_launcher_closes()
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
        Assert.True(SpinWait.SpinUntil(() => launcher.JobProcessIds().Count(IsPowerShell) == 2, TimeSpan.FromSeconds(15)),
            "Both native workers must create their child processes inside their jobs.");
        var before = launcher.JobProcessIds();
        Assert.Contains(first.ProcessId, before);
        Assert.Contains(second.ProcessId, before);
        // Retain every process before closing its job: enumeration after removal
        // alone cannot establish that its descendants actually exited.
        var captured = before.Select(Process.GetProcessById).ToArray();
        using var firstProcess = Process.GetProcessById(first.ProcessId);
        // Console helpers end with their console; the programs the workers started are what must survive.
        var children = before.Where(IsPowerShell).ToArray();
        first.Kill();
        Assert.True(firstProcess.WaitForExit(10000));
        first.Dispose();
        // A later start prunes empty jobs; the dead worker's job still holds its child.
        var thirdResult = await launcher.StartAsync(info, TestContext.Current.CancellationToken);
        Assert.True(thirdResult.Ok, thirdResult.Error?.ToString());
        using var third = Assert.IsAssignableFrom<IWorkerProcess>(thirdResult.Value);
        var remaining = launcher.JobProcessIds();
        Assert.DoesNotContain(first.ProcessId, remaining);
        Assert.Contains(second.ProcessId, remaining);
        Assert.All(children, id => Assert.Contains(id, remaining));
        foreach (var process in captured) process.Dispose();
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

    private static bool IsPowerShell(int id)
    {
        try
        {
            using var process = Process.GetProcessById(id);
            return process.ProcessName.Equals("powershell", StringComparison.OrdinalIgnoreCase);
        }
        catch (Exception e) when (e is ArgumentException or InvalidOperationException)
        {
            return false;
        }
    }
}
