using System.Diagnostics;
using Microsoft.Windows.AppNotifications;
using Microsoft.Windows.AppNotifications.Builder;
using Windows.UI.Notifications;
using Windows.UI.Notifications.Management;

// Answers: can an unpackaged process read other applications' notifications, and does one it raises reach them?
// Prints counts only, never the content of the user's notifications.
// Also kept next to the exe, for a run activated through the package, whose console closes when it ends.
var log = Path.Combine(AppContext.BaseDirectory, "probe-output.txt");
var acceptance = args.Contains("--acceptance-hold");
var accessOnly = args.Contains("--access-only");
var producerOnly = args.Contains("--producer-only");
var running = Path.Combine(AppContext.BaseDirectory, "acceptance-running.txt");
if (args.Contains("--acceptance-cleanup"))
{
    // Killing the held producer for the activation check skips its finally.
    // Remove only this fixture's tagged notification, including its OS banner.
    var appId = Windows.ApplicationModel.Package.Current.Id.FamilyName + "!Probe";
    ToastNotificationManager.History.Remove("probe", appId);
    File.Delete(running);
    File.WriteAllText(Path.Combine(AppContext.BaseDirectory, "acceptance-cleanup.txt"), $"{DateTime.UtcNow:o} removed own probe tag\n");
    return;
}
if (!acceptance && !accessOnly && !producerOnly && File.Exists(running))
{
    File.AppendAllText(Path.Combine(AppContext.BaseDirectory, "acceptance-activation.txt"), $"{DateTime.UtcNow:o}\n");
    return;
}
File.WriteAllText(log, "");
void Report(string key, object? value)
{
    Console.WriteLine($"{key}: {value}");
    File.AppendAllText(log, $"{key}: {value}\n");
}

Report("explorerRunning", Process.GetProcessesByName("explorer").Length > 0);
try
{
    Report("packageIdentity", Windows.ApplicationModel.Package.Current.Id.FamilyName);
}
catch (InvalidOperationException)
{
    Report("packageIdentity", "none");
}

string SendNativeToast(string marker)
{
    var appId = Windows.ApplicationModel.Package.Current.Id.FamilyName + "!Probe";
    var xml = new Windows.Data.Xml.Dom.XmlDocument();
    xml.LoadXml($"<toast><visual><binding template=\"ToastGeneric\"><text>SubZeroDev probe</text><text>{marker}</text></binding></visual></toast>");
    var toast = new ToastNotification(xml) { Tag = "probe", SuppressPopup = !args.Contains("--visible") };
    Report("producerAppId", appId);
    ToastNotificationManager.CreateToastNotifier(appId).Show(toast);
    Report("ownShown", true);
    return appId;
}

// Isolate Windows' producer from listener activation, permission queries,
// event subscriptions and history reads when diagnosing a broker failure.
if (producerOnly)
{
    Report("mode", "producer-only");
    try
    {
        var marker = Guid.NewGuid().ToString("N");
        var appId = SendNativeToast(marker);
        Report("acceptanceMarker", marker);
        await Task.Delay(TimeSpan.FromSeconds(30));
        ToastNotificationManager.History.Remove("probe", appId);
    }
    catch (Exception e) { Report("ownError", e.ToString()); }
    return;
}

var listener = UserNotificationListener.Current;
var access = listener.GetAccessStatus();
Report("accessBefore", access);
if (access != UserNotificationListenerAccessStatus.Allowed)
{
    try
    {
        // Windows shows the consent prompt only for a request made from a visible window's thread, with a message loop.
        var ui = Windows.System.DispatcherQueueController.CreateOnDedicatedThread();
        var requested = new TaskCompletionSource<UserNotificationListenerAccessStatus>();
        ui.DispatcherQueue.TryEnqueue(async () =>
        {
            var window = Native.CreateWindowEx(0, "STATIC", "SubZeroDev notification probe",
                Native.WsOverlappedWindow | Native.WsVisible, 200, 200, 480, 160, 0, 0, 0, 0);
            Native.SetForegroundWindow(window);
            try { requested.SetResult(await listener.RequestAccessAsync()); }
            catch (Exception e) { requested.SetException(e); }
            finally { Native.DestroyWindow(window); }
        });
        access = await requested.Task.WaitAsync(TimeSpan.FromMinutes(2));
        Report("accessRequested", access);
        await ui.ShutdownQueueAsync();
    }
    catch (Exception e)
    {
        Report("requestAccessError", $"{e.GetType().Name} 0x{e.HResult:X8} {e.Message.Trim()}");
    }
}

if (accessOnly)
{
    Report("accessAfter", listener.GetAccessStatus());
    Environment.ExitCode = listener.GetAccessStatus() == UserNotificationListenerAccessStatus.Allowed ? 0 : 1;
    return;
}

if (!acceptance) try
{
    listener.NotificationChanged += (_, _) => { };
    Report("notificationChangedEvent", "subscribed");
}
catch (Exception e)
{
    Report("notificationChangedEvent", $"{e.GetType().Name} 0x{e.HResult:X8} {e.Message.Trim()}");
}

var readFailed = false;
async Task<IReadOnlyList<UserNotification>> Read()
{
    try
    {
        return await listener.GetNotificationsAsync(NotificationKinds.Toast);
    }
    catch (Exception e)
    {
        if (!readFailed) Report("readError", $"{e.GetType().Name} 0x{e.HResult:X8} {e.Message.Trim()}");
        readFailed = true;
        return [];
    }
}

// The acceptance producer is independent of the listener under test. In
// particular, a slow or unavailable history broker must not prevent it sending.
if (!acceptance)
{
    var before = await Read();
    Report("existingToasts", before.Count);
    Report("existingApps", before.Select(n => n.AppInfo?.AppUserModelId).Distinct().Count());
}

AppNotificationManager? manager = null;
var producerAppId = "";
try
{
    var marker = Guid.NewGuid().ToString("N");
    if (acceptance)
    {
        // The gate tests Windows history and AUMID launch, not WindowsAppSDK's
        // separate COM callback registration. Send through the OS toast API using
        // the fixture's real package AUMID; the production listener must read it.
        producerAppId = SendNativeToast(marker);
    }
    else
    {
        manager = AppNotificationManager.Default;
        Report("notificationSupported", AppNotificationManager.IsSupported());
        Report("registering", true);
        manager.Register();
        Report("registered", true);
        var toast = new AppNotificationBuilder().AddText("SubZeroDev probe").AddText(marker).BuildNotification();
        toast.SuppressDisplay = !args.Contains("--visible");
        toast.Tag = "probe";
        manager.Show(toast);
        Report("ownShown", toast.Id != 0);
    }
    if (acceptance)
    {
        // A real producer remains alive while the shell reads and activates its notification.
        File.WriteAllText(running, marker);
        Report("acceptanceMarker", marker);
        try { await Task.Delay(TimeSpan.FromMinutes(4)); }
        finally { File.Delete(running); }
    }

    UserNotification? seen = null;
    var clock = Stopwatch.StartNew();
    while (seen is null && clock.Elapsed < TimeSpan.FromSeconds(5))
    {
        await Task.Delay(200);
        seen = (await Read()).FirstOrDefault(n =>
            n.Notification.Visual.GetBinding(KnownNotificationBindings.ToastGeneric)?.GetTextElements().Any(t => t.Text == marker) == true);
    }

    Report("ownSeenByListener", seen is not null ? $"after {clock.ElapsedMilliseconds} ms" : "no");
    if (seen is not null)
    {
        Report("ownAppId", seen.AppInfo?.AppUserModelId);
        Report("ownAppName", seen.AppInfo?.DisplayInfo?.DisplayName);
    }

    if (acceptance) ToastNotificationManager.History.Remove("probe", producerAppId);
    else await manager!.RemoveAllAsync();
}
catch (Exception e)
{
    Report("ownError", e.ToString());
}
finally
{
    try { manager?.Unregister(); } catch (Exception e) { Report("unregisterError", e.Message.Trim()); }
}

static class Native
{
    public const uint WsOverlappedWindow = 0x00CF0000;
    public const uint WsVisible = 0x10000000;

    [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode, SetLastError = true)]
    public static extern nint CreateWindowEx(uint exStyle, string className, string title, uint style, int x, int y,
        int width, int height, nint parent, nint menu, nint instance, nint parameter);

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    [return: System.Runtime.InteropServices.MarshalAs(System.Runtime.InteropServices.UnmanagedType.Bool)]
    public static extern bool SetForegroundWindow(nint window);

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    [return: System.Runtime.InteropServices.MarshalAs(System.Runtime.InteropServices.UnmanagedType.Bool)]
    public static extern bool DestroyWindow(nint window);
}
