using System.Text;
using SubZeroDev.WindowManager.Host.Core;
using SubZeroDev.WindowManager.Host.Core.Diagnostics;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class WorkerStandardErrorTests
{
    [Fact]
    public async Task Silent_worker_does_not_hold_a_thread_pool_thread_and_stderr_is_still_logged()
    {
        using var stream = new BlockingErrorStream();
        var logs = new CapturedLogs();
        var pump = WorkerStandardErrorPump.Start("quiet.worker", stream, logs);
        try
        {
            var pooled = await stream.ReadStarted.Task.WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);
            Assert.False(pooled, "A synchronous stderr pipe must not hold a pool thread needed by heartbeats and RPC.");
        }
        finally
        {
            stream.Release.Set();
            await pump.WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);
        }
        Assert.Equal([("quiet.worker", "stderr", "worker diagnostic")], logs.Lines);
        Assert.True(stream.Disposed);
    }

    private sealed class CapturedLogs : IPluginLogs
    {
        internal List<(string, string, string)> Lines { get; } = [];
        public void Write(string pluginId, string level, string message) => Lines.Add((pluginId, level, message));
    }

    // Anonymous pipes have no overlapped ReadAsync: Stream dispatches their
    // synchronous read to the pool. Reproduce that contract without native handles.
    private sealed class BlockingErrorStream : Stream
    {
        private readonly byte[] _line = Encoding.UTF8.GetBytes("worker diagnostic\n");
        private bool _read;
        internal TaskCompletionSource<bool> ReadStarted { get; } = new(TaskCreationOptions.RunContinuationsAsynchronously);
        internal ManualResetEventSlim Release { get; } = new();
        internal bool Disposed { get; private set; }
        public override int Read(byte[] buffer, int offset, int count)
        {
            ReadStarted.TrySetResult(Thread.CurrentThread.IsThreadPoolThread);
            if (!Release.Wait(TimeSpan.FromSeconds(15))) throw new IOException("Test did not release stderr.");
            if (_read) return 0;
            _read = true;
            _line.CopyTo(buffer, offset);
            return _line.Length;
        }
        protected override void Dispose(bool disposing) { Disposed = true; base.Dispose(disposing); }
        public override bool CanRead => true;
        public override bool CanSeek => false;
        public override bool CanWrite => false;
        public override long Length => throw new NotSupportedException();
        public override long Position { get => throw new NotSupportedException(); set => throw new NotSupportedException(); }
        public override void Flush() => throw new NotSupportedException();
        public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();
        public override void SetLength(long value) => throw new NotSupportedException();
        public override void Write(byte[] buffer, int offset, int count) => throw new NotSupportedException();
    }
}
