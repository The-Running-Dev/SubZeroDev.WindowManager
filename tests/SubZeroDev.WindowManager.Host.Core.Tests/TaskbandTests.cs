using System.Collections.Concurrent;
using System.Runtime.InteropServices;
using SubZeroDev.WindowManager.Host.Platform;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

/// <summary>S29.3: the taskband window that <c>ITaskbarList3</c> clients find, and what its four messages decode to.</summary>
public sealed class TaskbandTests
{
    private const nint Client = 42;

    [Theory]
    [InlineData(0, 0.0)]
    [InlineData(1, 0.0)]
    [InlineData(0xFFFD, 1.0)]
    [InlineData(0xFFFE, 1.0)]
    [InlineData(0x7FFF, 0.5)]
    public void S29_3_the_progress_value_is_scaled_back_to_a_fraction(int lParam, double expected) =>
        Assert.Equal(expected, TaskbandDecoder.Fraction(lParam), 4);

    [Fact]
    public void S29_3_a_client_value_survives_the_scaling_it_was_sent_with()
    {
        // ITaskbarList3::SetProgressValue sends value * 0xFFFC / total + 1 (explorerframe.dll, build 26100).
        var sent = (nint)(25UL * 0xFFFC / 100 + 1);

        Assert.Equal(0.25, TaskbandDecoder.Fraction(sent), 3);
    }

    [Theory]
    [InlineData(0, ProgressState.None)]
    [InlineData(1, ProgressState.Indeterminate)]
    [InlineData(2, ProgressState.Normal)]
    [InlineData(4, ProgressState.Error)]
    [InlineData(8, ProgressState.Paused)]
    [InlineData(16, ProgressState.None)]
    public void S29_3_a_progress_flag_maps_to_its_state(int flag, ProgressState expected) =>
        Assert.Equal(expected, TaskbandDecoder.State(flag));

    [Fact]
    public void S29_3_progress_state_and_value_arrive_separately_and_combine()
    {
        var decoder = new TaskbandDecoder(exists: _ => true);

        var normal = Progress(decoder.Decode(Message(0x441, 2)));
        Assert.Equal(new WindowProgress(ProgressState.Normal, 0), normal);

        var half = Progress(decoder.Decode(Message(0x440, 0x7FFF)));
        Assert.Equal(ProgressState.Normal, half.State);
        Assert.Equal(0.5, half.Value!.Value, 3);

        var error = Progress(decoder.Decode(Message(0x441, 4)));
        Assert.Equal(ProgressState.Error, error.State);
        Assert.Equal(0.5, error.Value!.Value, 3);

        var indeterminate = Progress(decoder.Decode(Message(0x441, 1)));
        Assert.Equal(new WindowProgress(ProgressState.Indeterminate, null), indeterminate);

        Assert.Equal(WindowProgress.None, Progress(decoder.Decode(Message(0x441, 0))));
    }

    [Fact]
    public void S29_3_a_value_with_no_progress_showing_turns_the_plain_bar_on()
    {
        var decoder = new TaskbandDecoder(exists: _ => true);

        var progress = Progress(decoder.Decode(Message(0x440, 0xFFFE)));

        Assert.Equal(new WindowProgress(ProgressState.Normal, 1), progress);
    }

    [Fact]
    public void S29_3_progress_is_kept_per_client_window()
    {
        var decoder = new TaskbandDecoder(exists: _ => true);

        decoder.Decode(Message(0x441, 4));
        var other = Assert.IsType<TaskbarUpdate.Progress>(decoder.Decode(new TaskbarMessage(0x440, 7, 0x7FFF)));

        Assert.Equal((nint)7, other.Window);
        Assert.Equal(ProgressState.Normal, other.Value.State);
    }

    [Fact]
    public void S29_3_an_overlay_is_an_icon_then_its_description_and_clears_with_a_null_icon()
    {
        var decoder = new TaskbandDecoder((window, shared) => window == Client && shared == 0x1234 ? "Muted" : null, _ => true);

        var icon = Assert.IsType<TaskbarUpdate.Overlay>(decoder.Decode(Message(0x44F, 0xABC)));
        Assert.NotNull(icon.Value);
        Assert.Null(icon.Value.Description);

        var described = Assert.IsType<TaskbarUpdate.Overlay>(decoder.Decode(Message(0x455, 0x1234)));
        Assert.Equal("Muted", described.Value?.Description);

        var plain = Assert.IsType<TaskbarUpdate.Overlay>(decoder.Decode(Message(0x455, 0)));
        Assert.NotNull(plain.Value);
        Assert.Null(plain.Value.Description);

        var cleared = Assert.IsType<TaskbarUpdate.Overlay>(decoder.Decode(Message(0x44F, 0)));
        Assert.Null(cleared.Value);

        // A description for an overlay that is no longer showing is not a badge.
        var stray = Assert.IsType<TaskbarUpdate.Overlay>(decoder.Decode(Message(0x455, 0x1234)));
        Assert.Null(stray.Value);
    }

    [Fact]
    public void S29_3_other_messages_and_a_message_without_a_window_decode_to_nothing()
    {
        var decoder = new TaskbandDecoder(exists: _ => true);

        Assert.Null(decoder.Decode(Message(0x442, 1)));
        Assert.Null(decoder.Decode(new TaskbarMessage(0x441, 0, 2)));
        Assert.False(TaskbandDecoder.Handles(0x442));
        Assert.True(TaskbandDecoder.Handles(0x455));
    }

    [Fact]
    public void S29_3_the_tray_window_names_a_taskband_window_that_decodes_what_clients_send()
    {
        var hook = Path.Combine(Path.GetTempPath(), "SubZeroDev.WindowManager.Tests", Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(hook);
        var log = new ConcurrentQueue<string>();
        var progress = new List<(WindowKey Key, WindowProgress Progress)>();
        var overlays = new List<(WindowKey Key, WindowOverlay? Overlay)>();
        using var tray = TrayHost.Start(hook, _ => { }, null);
        using var channel = new TaskbarBackchannel(tray, handle => handle == Client ? new WindowKey(42, 1) : null, log.Enqueue);
        channel.Start((key, value) => progress.Add((key, value)), (key, value) => overlays.Add((key, value)));
        try
        {
            // What explorerframe's TaskbarList::_HwndGetTaskbarList reads from Shell_TrayWnd.
            var taskband = TaskbandUser32.GetProp(tray.Window, "TaskbandHWND");
            Assert.NotEqual(0, taskband);
            Assert.Equal(tray.TaskbandWindow, taskband);
            Assert.True(Native.IsWindow(taskband));

            TaskbandUser32.Send(taskband, 0x441, Client, 2);
            TaskbandUser32.Send(taskband, 0x440, Client, 0xFFFE);

            var shared = TaskbandUser32.AllocShared("Unread: 3", (uint)Environment.ProcessId);
            Assert.NotEqual(0, shared);
            try
            {
                Assert.NotEqual(0, TaskbandUser32.Send(taskband, 0x44F, Client, 0xABC));
                Assert.NotEqual(0, TaskbandUser32.Send(taskband, 0x455, Client, shared));
            }
            finally
            {
                TaskbandUser32.FreeShared(shared, (uint)Environment.ProcessId);
            }

            // A client that is not a tracked window changes nothing.
            TaskbandUser32.Send(taskband, 0x441, 99, 2);

            Assert.Equal(2, progress.Count);
            Assert.Equal(new WindowKey(42, 1), progress[1].Key);
            Assert.Equal(new WindowProgress(ProgressState.Normal, 1), progress[1].Progress);
            Assert.Equal("Unread: 3", overlays[^1].Overlay?.Description);
            Assert.DoesNotContain(log, line => line.Contains("TaskbarMessageUndecoded", StringComparison.Ordinal)
                && line.Contains("0x44", StringComparison.Ordinal));
        }
        finally
        {
            channel.Stop();
        }

        var window = tray.Window;
        var band = tray.TaskbandWindow;
        tray.Dispose();
        Assert.False(Native.IsWindow(band));
        Assert.Equal(0, TaskbandUser32.GetProp(window, "TaskbandHWND"));
        try
        {
            Directory.Delete(hook, recursive: true);
        }
        catch (IOException)
        {
        }
    }

    private static TaskbarMessage Message(uint message, nint lParam) => new(message, (nuint)Client, lParam);

    private static WindowProgress Progress(TaskbarUpdate? update)
    {
        var progress = Assert.IsType<TaskbarUpdate.Progress>(update);
        Assert.Equal(Client, progress.Window);
        return progress.Value;
    }
}

internal static class TaskbandUser32
{
    public static nint Send(nint window, uint message, nint wParam, nint lParam) =>
        SendMessageTimeout(window, message, (nuint)wParam, lParam, 2, 3000, out var result) == 0 ? 0 : Math.Max(1, result);

    public static nint AllocShared(string text, uint processId)
    {
        var bytes = (text.Length + 1) * 2;
        var memory = Marshal.StringToHGlobalUni(text);
        try
        {
            return SHAllocShared(memory, (uint)bytes, processId);
        }
        finally
        {
            Marshal.FreeHGlobal(memory);
        }
    }

    public static void FreeShared(nint shared, uint processId) => SHFreeShared(shared, processId);

    [DllImport("user32.dll", EntryPoint = "GetPropW", CharSet = CharSet.Unicode)]
    public static extern nint GetProp(nint window, string name);

    [DllImport("user32.dll", EntryPoint = "SendMessageTimeoutW")]
    private static extern nint SendMessageTimeout(nint window, uint message, nuint wParam, nint lParam, uint flags, uint timeoutMs, out nint result);

    [DllImport("shlwapi.dll", EntryPoint = "#7")]
    private static extern nint SHAllocShared(nint data, uint size, uint processId);

    [DllImport("shlwapi.dll", EntryPoint = "#10")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SHFreeShared(nint shared, uint processId);
}
