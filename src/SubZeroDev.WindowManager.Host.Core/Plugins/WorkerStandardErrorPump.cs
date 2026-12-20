using SubZeroDev.WindowManager.Host.Core.Diagnostics;

namespace SubZeroDev.WindowManager.Host.Core;

internal static class WorkerStandardErrorPump
{
    // WorkerLauncher redirects stderr through a synchronous anonymous pipe.
    // ReadLineAsync would park one pool thread per quiet worker, delaying RPC
    // and heartbeat continuations while the pool slowly adds replacements.
    // The blocking read belongs on its own thread until EOF/process cleanup.
    internal static Task Start(string pluginId, Stream stream, IPluginLogs logs) =>
        Task.Factory.StartNew(() => Drain(pluginId, stream, logs), CancellationToken.None,
            TaskCreationOptions.LongRunning, TaskScheduler.Default);

    private static void Drain(string pluginId, Stream stream, IPluginLogs logs)
    {
        try
        {
            using var reader = new StreamReader(stream);
            while (reader.ReadLine() is { } line)
                logs.Write(pluginId, "stderr", line);
        }
        catch (Exception e) when (e is IOException or ObjectDisposedException)
        {
        }
    }
}
