# An independent Windows Forms app uses Shell_NotifyIcon through NotifyIcon.
# No host test hook, injected tray payload or synthetic callback is used.
function Invoke-ProbeVmCapabilities {
    $path = Join-Path $script:Acc.Results 'vm-capabilities.json'
    [pscustomobject]@{
        utc = [DateTime]::UtcNow.ToString('o')
        sleep = @(& "$env:WINDIR/System32/powercfg.exe" /a 2>&1 | ForEach-Object { "$_" })
        graphics = @(Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion)
        batteries = @(Get-CimInstance Win32_Battery | Select-Object Name,BatteryStatus)
        screens = @([Windows.Forms.Screen]::AllScreens | ForEach-Object { $_.DeviceName + ': ' + $_.Bounds.ToString() })
    } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $path -Encoding UTF8
    Add-Observation 'VM' 'native-device-capabilities' Pass 'Captured actual sleep, graphics, battery and display capabilities. This receipt does not qualify unavailable hardware.' @($path)
}

function Find-NativeTrayIcon {
    param([string]$Name)
    foreach ($window in @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' })) {
        # A visible tooltip and its text share the icon's accessible name and
        # may precede the real button in the UIA tree. Click only the icon.
        $item = Get-UiaItems -Handle $window.Handle | Where-Object {
            $_.Name -eq $Name -and $_.Type -eq 'Button' -and $_.AutomationId -eq 'icon' -and
            $_.Enabled -and $_.Right -gt $_.Left -and $_.Bottom -gt $_.Top
        } | Select-Object -First 1
        if ($item) { return $item }
    }
    return $null
}

# Windows PowerShell's .NET Framework ToolStrip can expose an empty UIA pane
# while its real MSAA menu contains the entry. Read that public accessibility
# provider; the caller still clicks the actual item and requires its callback.
function Get-NativeAccessibleMenuItems {
    param([long]$Handle)
    if (-not ('WmNativeTrayAccessibility' -as [type])) {
        Add-Type -AssemblyName System.Windows.Forms,Accessibility
        $compiler=@{ ReferencedAssemblies=@([Accessibility.IAccessible].Assembly.Location) }
        if ($PSVersionTable.PSEdition -eq 'Core') {
            $compiler.ReferencedAssemblies += Join-Path $PSHOME 'ref/System.Collections.dll'
            # The shipped COM interop assembly references System.Runtime 4.0;
            # PowerShell Core supplies the current compatible runtime contract.
            $compiler.CompilerOptions='/nowarn:1701'
        }
        Add-Type @compiler -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using Accessibility;
public static class WmNativeTrayAccessibility {
    public sealed class Item {
        public string Name; public string Type = "MenuItem"; public bool Enabled = true;
        public int Left, Top, Right, Bottom;
    }
    [DllImport("oleacc.dll")] static extern int AccessibleObjectFromWindow(IntPtr hwnd, uint id,
        ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IAccessible value);
    [DllImport("oleacc.dll")] static extern int AccessibleChildren(IAccessible value, int start,
        int count, [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex=2)] object[] children, out int got);
    public static Item[] Read(long hwnd) {
        var result = new List<Item>();
        if (hwnd == 0) return result.ToArray();
        IAccessible root; Guid id = typeof(IAccessible).GUID;
        if (AccessibleObjectFromWindow(new IntPtr(hwnd), 0xFFFFFFFC, ref id, out root) >= 0 && root != null)
            Read(root, 0, 0, result);
        return result.ToArray();
    }
    static void Read(IAccessible value, object child, int depth, List<Item> result) {
        if (depth > 8 || result.Count >= 200) return;
        try {
            int state = Convert.ToInt32(value.get_accState(child));
            if ((state & (1 | 0x8000 | 0x10000)) != 0) return; // unavailable, invisible, offscreen
            if (Convert.ToInt32(value.get_accRole(child)) == 12) { // ROLE_SYSTEM_MENUITEM
                int x, y, w, h; value.accLocation(out x, out y, out w, out h, child);
                if (w > 0 && h > 0) result.Add(new Item {
                    Name=value.get_accName(child), Left=x, Top=y, Right=x+w, Bottom=y+h });
            }
            if (!child.Equals(0)) return;
            int count = Math.Min(value.accChildCount, 200), got;
            if (count <= 0) return;
            var children = new object[count];
            if (AccessibleChildren(value, 0, count, children, out got) < 0) return;
            for (int i=0; i<got; i++) {
                var accessible = children[i] as IAccessible;
                if (accessible != null) Read(accessible, 0, depth+1, result);
                else if (children[i] is int) Read(value, children[i], depth+1, result);
            }
        } catch (COMException) { } // A closing popup is retried by Wait-Until.
    }
}
'@
    }
    [WmNativeTrayAccessibility]::Read($Handle)
}

function Find-NativeTrayMenuEntry {
    param([uint32]$ProcessId)
    foreach ($window in @(Get-TopWindows -ProcessId @($ProcessId))) {
        $found=Find-UiaItem -Handle $window.Handle -NameLike 'WM-ACC-TRAY action'
        if ($found) { return $found }
        foreach ($item in @(Get-NativeAccessibleMenuItems -Handle $window.Handle)) {
            if ($item.Name -eq 'WM-ACC-TRAY action' -and $item.Type -eq 'MenuItem' -and $item.Enabled -and
                $item.Right -gt $item.Left -and $item.Bottom -gt $item.Top -and
                $item.Left -ge $window.Left -and $item.Top -ge $window.Top -and
                $item.Right -le $window.Right -and $item.Bottom -le $window.Bottom) { return $item }
        }
    }
    return $null
}

# Exercise shell32's public app-bar protocol, not the host's WM_COPYDATA test helper.
function Invoke-ProbeNativeAppBar {
    if (Get-Process explorer -ErrorAction SilentlyContinue) { throw 'Native app-bar acceptance requires replacement mode.' }
    if (-not ('WmNativeAppBar' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class WmNativeAppBar {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct Data {
        public uint Size; public IntPtr Window; public uint Callback, Edge; public Rect Rect; public IntPtr Param;
    }
    [DllImport("shell32.dll")] public static extern UIntPtr SHAppBarMessage(uint message, ref Data data);
    [DllImport("user32.dll", SetLastError=true)] public static extern bool SystemParametersInfo(uint action, uint param, out Rect rect, uint flags);
    public static Rect WorkArea() {
        Rect result;
        if (!SystemParametersInfo(0x30, 0, out result, 0)) throw new System.ComponentModel.Win32Exception();
        return result;
    }
    public static Data Create(IntPtr window) {
        Data value = new Data(); value.Size = (uint)Marshal.SizeOf(typeof(Data)); value.Window = window;
        return value;
    }
}
'@
    }
    $form = New-Object Windows.Forms.Form
    $bar = [WmNativeAppBar]::Create($form.Handle)
    $registered = $false
    $receipt = [ordered]@{ before = [WmNativeAppBar]::WorkArea() }
    $path = Join-Path $script:Acc.Results 'native-appbar.json'
    try {
        if ([WmNativeAppBar]::SHAppBarMessage(0,[ref]$bar).ToUInt64() -eq 0) { throw 'Native ABM_NEW was rejected.' }
        $registered = $true
        $screen = [Windows.Forms.Screen]::PrimaryScreen.Bounds
        $bar.Edge = 1
        $rect = New-Object WmNativeAppBar+Rect
        $rect.Left=$screen.Left; $rect.Top=$screen.Top; $rect.Right=$screen.Right; $rect.Bottom=$screen.Top+24
        $bar.Rect=$rect
        if ([WmNativeAppBar]::SHAppBarMessage(2,[ref]$bar).ToUInt64() -eq 0) { throw 'Native ABM_QUERYPOS was rejected.' }
        $receipt.queried=$bar.Rect
        if ([WmNativeAppBar]::SHAppBarMessage(3,[ref]$bar).ToUInt64() -eq 0) { throw 'Native ABM_SETPOS was rejected.' }
        $receipt.position=$bar.Rect
        $receipt.during=[WmNativeAppBar]::WorkArea()
        if ($receipt.during.Top -ne $receipt.before.Top+24 -or $receipt.during.Bottom -ne $receipt.before.Bottom) { throw 'The real work area did not shrink by exactly the top app-bar height.' }
        foreach ($panel in @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' -and [WmAcc]::Topmost($_.Handle) })) {
            if ($bar.Rect.Left -lt $panel.Right -and $bar.Rect.Right -gt $panel.Left -and $bar.Rect.Top -lt $panel.Bottom -and $bar.Rect.Bottom -gt $panel.Top) { throw 'The native app-bar rectangle overlaps a reserved host panel.' }
        }
        $taskbar = [WmNativeAppBar]::Create([IntPtr]::Zero)
        if ([WmNativeAppBar]::SHAppBarMessage(5,[ref]$taskbar).ToUInt64() -eq 0) { throw 'Native ABM_GETTASKBARPOS failed.' }
        $receipt.taskbar=$taskbar.Rect
        $matches = @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' -and $_.Left -eq $taskbar.Rect.Left -and $_.Top -eq $taskbar.Rect.Top -and $_.Right -eq $taskbar.Rect.Right -and $_.Bottom -eq $taskbar.Rect.Bottom })
        if (-not $matches.Count) { throw 'ABM_GETTASKBARPOS did not return a real host panel rectangle.' }
        $receipt.state=[WmNativeAppBar]::SHAppBarMessage(4,[ref]$taskbar).ToUInt64()
        # The acceptance fixture uses the shipped, non-auto-hiding replacement panel.
        if (($receipt.state -band 1) -ne 0) { throw 'ABM_GETSTATE reports auto-hide for the reserved acceptance panel.' }
    } finally {
        if ($registered) { $receipt.remove=[WmNativeAppBar]::SHAppBarMessage(1,[ref]$bar).ToUInt64() }
        $receipt.after=[WmNativeAppBar]::WorkArea()
        $receipt | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $path -Encoding UTF8
        $form.Dispose()
    }
    if ($receipt.remove -eq 0 -or $receipt.after.Top -ne $receipt.before.Top -or $receipt.after.Bottom -ne $receipt.before.Bottom -or $receipt.after.Left -ne $receipt.before.Left -or $receipt.after.Right -ne $receipt.before.Right) { throw 'Removing the real app bar did not restore the work area.' }
    Add-Observation 'S19.6' 'native-appbar-work-area' Pass 'Public SHAppBarMessage registered, placed and removed a real app bar; work-area, panel exclusion, taskbar position and non-auto-hide state were verified.' @($path)
}

function Invoke-ProbeNativeIndicatorSettings {
    if (Get-Process explorer -ErrorAction SilentlyContinue) { throw 'Settings-link acceptance requires replacement mode.' }
    foreach ($indicator in @(
        @{ label='Network'; link='Network settings'; page='Network' },
        @{ label='Volume'; link='Sound settings'; page='Sound' }
    )) {
        Close-OpenPopups
        $button=$null
        foreach ($panel in @(Get-HostWindows | Where-Object Title -like 'SubZeroDev.WindowManager panel*')) {
            $button=Get-UiaItems $panel.Handle | Where-Object { $_.Type -eq 'Button' -and $_.Name -eq $indicator.label } | Select-Object -First 1
            if ($button) { break }
        }
        if (-not $button) { throw ('The real '+$indicator.page+' indicator was not found.') }
        $point=Get-Center $button; Click-At $point.X $point.Y
        $link=Wait-Until -Condition { foreach ($popup in @(Get-PopupWindows)) { $found=Find-UiaItem $popup.Handle $indicator.link; if ($found) { return $found } } }
        if (-not $link) { throw ('The '+$indicator.link+' link did not appear.') }
        $point=Get-Center $link; Click-At $point.X $point.Y
        $settings=Wait-Until -TimeoutMs 20000 -Condition {
            # ApplicationFrameHost can expose duplicate frames with the same UIA
            # page. Qualify and close the frame that actually received focus.
            $window=Get-ForegroundInfo
            if ($window.Title -eq 'Settings' -and (Find-UiaItem $window.Handle ($indicator.page+'*'))) { return $window }
        }
        if (-not $settings) {
            $null=Save-Screen ('native-settings-'+$indicator.page+'-failed')
            $windows=@(Get-TopWindows)
            $windows | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $script:Acc.Results ('native-settings-'+$indicator.page+'-windows.json')) -Encoding UTF8
            foreach ($window in $windows) { $null=Save-UiaDump $window.Handle ('native-settings-'+$indicator.page+'-failed-'+$window.Handle) }
            throw ('The actual '+$indicator.page+' Settings page did not open without Explorer.')
        }
        $shot=Save-Screen ('native-settings-'+$indicator.page)
        $dump=Save-UiaDump $settings.Handle ('native-settings-'+$indicator.page)
        if (Get-Process explorer -ErrorAction SilentlyContinue) { throw 'Opening Settings unexpectedly started Explorer.' }
        Add-Observation 'S22' ('native-settings-'+$indicator.page.ToLowerInvariant()) Pass ('The real indicator link opened the '+$indicator.page+' Settings UI while Explorer remained absent.') @($shot,$dump)
        if (-not (Set-ForegroundByClick $settings)) { throw 'The Settings window could not take foreground for cleanup.' }
        [Windows.Forms.SendKeys]::SendWait('%{F4}')
        Start-Sleep -Seconds 1
    }
}

function Invoke-ProbeNativeTray {
    if (Get-Process explorer -ErrorAction SilentlyContinue) { throw 'The native tray check requires replacement mode without Explorer.' }
    $folder = Join-Path $script:Acc.Results ('native-tray-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($folder) | Out-Null
    $name = 'WM-ACC-TRAY-' + [guid]::NewGuid().ToString('N').Substring(0,8)
    $modified = $name + '-modified'
    $events = Join-Path $folder 'events.txt'
    $command = Join-Path $folder 'command.txt'
    $source = @'
param([string]$Folder,[string]$Name)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
$events = Join-Path $Folder 'events.txt'
$command = Join-Path $Folder 'command.txt'
$icon = New-Object Windows.Forms.NotifyIcon
$icon.Icon = [Drawing.SystemIcons]::Application
$icon.Text = $Name
$menu = New-Object Windows.Forms.ContextMenuStrip
$entry = $menu.Items.Add('WM-ACC-TRAY action')
$entry.Add_Click({ [IO.File]::AppendAllText($events,"menu-selected`r`n") })
$icon.ContextMenuStrip = $menu
$icon.Add_MouseClick({ param($sender,$event) [IO.File]::AppendAllText($events,('click-' + $event.Button + "`r`n")) })
$icon.Add_BalloonTipShown({ [IO.File]::AppendAllText($events,"balloon-shown`r`n") })
$icon.Add_BalloonTipClosed({ [IO.File]::AppendAllText($events,"balloon-closed`r`n") })
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 200
$life = [Diagnostics.Stopwatch]::StartNew()
$last = ''
$timer.Add_Tick({
    if ($life.Elapsed.TotalMinutes -gt 10) { [Windows.Forms.Application]::ExitThread(); return }
    if (-not (Test-Path -LiteralPath $command)) { return }
    $value = [IO.File]::ReadAllText($command).Trim()
    if ($value -eq $script:last) { return }
    $script:last = $value
    switch ($value) {
        'modify' { $icon.Text = $Name + '-modified' }
        'balloon' { $icon.ShowBalloonTip(1000, $Name, 'Native tray balloon', [Windows.Forms.ToolTipIcon]::Info) }
        'delete' { $icon.Visible = $false }
        'add' { $icon.Visible = $true }
        'stop' { [Windows.Forms.Application]::ExitThread() }
    }
})
try {
    $icon.Visible = $true
    [IO.File]::AppendAllText($events,"ready`r`n")
    $timer.Start()
    [Windows.Forms.Application]::Run()
} catch { $_ | Out-String | Set-Content (Join-Path $Folder 'error.txt'); exit 1 }
finally { $timer.Dispose(); $icon.Dispose(); $menu.Dispose() }
'@
    $path = Join-Path $folder 'fixture.ps1'
    [IO.File]::WriteAllText($path,$source,$script:AccUtf8)
    $process = Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -STA -ExecutionPolicy Bypass -File "{0}" -Folder "{1}" -Name "{2}"' -f $path,$folder,$name) -PassThru -WindowStyle Hidden -RedirectStandardError (Join-Path $folder 'stderr.txt')
    [void]$script:Acc.Fixtures.Add($process)
    try {
        $ready = Wait-Until -TimeoutMs 60000 -Condition {
            if ($process.HasExited) { throw "The native tray fixture exited before readiness (exit $($process.ExitCode)); see $folder." }
            (Test-Path -LiteralPath $events) -and (@([IO.File]::ReadAllLines($events)) -contains 'ready')
        }
        if (-not $ready) { throw "The native tray fixture did not become ready within 60 seconds; see $folder." }
        $item = Wait-Until -TimeoutMs 15000 -Condition { Find-NativeTrayIcon $name }
        if (-not $item) {
            Save-Screen 'native-tray-add-failed' | Out-Null
            foreach ($panel in @(Get-HostWindows | Where-Object Title -like 'SubZeroDev.WindowManager panel*')) {
                Save-UiaDump $panel.Handle 'native-tray-add-failed' | Out-Null
            }
            throw 'The real Shell_NotifyIcon icon did not reach the replacement panel.'
        }
        Add-Observation 'S19.1' 'native-tray-add' Pass 'An independent NotifyIcon app appeared with its actual tooltip.' @($events,(Save-Screen 'native-tray-added'))
        # Evidence capture and another window closing can reflow the panel.
        # Resolve again immediately before the first physical click too.
        $item = Wait-Until -Condition { Find-NativeTrayIcon $name }
        if (-not $item) { throw 'The native tray icon disappeared before its left click.' }
        $point = Get-Center $item
        Click-At $point.X $point.Y
        if (-not (Wait-Until -Condition { (Test-Path -LiteralPath $events) -and ([IO.File]::ReadAllText($events).Contains('click-Left')) })) {
            Save-Screen 'native-tray-left-click-failed' | Out-Null
            foreach ($panel in @(Get-HostWindows | Where-Object Title -like 'SubZeroDev.WindowManager panel*')) { Save-UiaDump $panel.Handle 'native-tray-left-click-failed' | Out-Null }
            throw 'The native tray app did not receive the real left-click callback.'
        }
        Add-Observation 'S19.2' 'native-tray-left-click' Pass 'A physical pointer click on the panel reached the independent app callback.' @($events)
        # A callback may add a task button and reflow the panel. Do not reuse
        # the previous click's coordinates for another icon after that layout.
        $item = Wait-Until -Condition { Find-NativeTrayIcon $name }
        if (-not $item) { throw 'The native tray icon disappeared before its context-menu click.' }
        $point = Get-Center $item
        Click-At $point.X $point.Y -Right
        $entry = Wait-Until -Condition { Find-NativeTrayMenuEntry -ProcessId $process.Id }
        if (-not $entry) {
            $null=Save-Screen 'native-tray-menu-failed'
            $windows=@(Get-TopWindows)
            $windows | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $folder 'menu-failed-windows.json') -Encoding UTF8
            foreach ($window in $windows) { $null=Save-UiaDump $window.Handle ('native-tray-menu-failed-'+$window.Handle) }
            throw 'The native tray app context menu did not open after a real right click.'
        }
        $shot = Save-Screen 'native-tray-menu'
        $point = Get-Center $entry
        Click-At $point.X $point.Y
        if (-not (Wait-Until -Condition { [IO.File]::ReadAllText($events).Contains('menu-selected') })) { throw 'The real tray menu entry did not execute.' }
        Add-Observation 'S19.2' 'native-tray-context-menu' Pass 'The app-owned context menu opened and its actual menu action ran.' @($events,$shot)
        [IO.File]::WriteAllText($command,'modify')
        if (-not (Wait-Until -Condition { Find-NativeTrayIcon $modified })) { throw 'The native tooltip modification did not reach the panel.' }
        Add-Observation 'S19.1' 'native-tray-modify' Pass 'The actual NotifyIcon tooltip modification appeared in the panel.'
        [IO.File]::WriteAllText($command,'balloon')
        $balloon = Wait-Until -Condition {
            foreach ($window in @(Get-HostWindows)) {
                if (Find-UiaItem -Handle $window.Handle -NameLike '*Native tray balloon*') { return $true }
            }
        }
        if (-not $balloon -or -not [IO.File]::ReadAllText($events).Contains('balloon-shown')) { throw 'The real tray balloon was not visible with its app callback.' }
        Add-Observation 'S19.3' 'native-tray-balloon' Pass 'The app balloon appeared through the production tray feed and the app received BalloonTipShown.' @($events,(Save-Screen 'native-tray-balloon'))
        if (-not (Wait-Until -TimeoutMs 35000 -Condition { [IO.File]::ReadAllText($events).Contains('balloon-closed') })) { throw 'The native balloon timeout callback did not reach the app.' }
        Add-Observation 'S19.3' 'native-tray-balloon-timeout' Pass 'The independent app received BalloonTipClosed after timeout.' @($events)
        [IO.File]::WriteAllText($command,'delete')
        if (-not (Wait-Until -Condition { -not (Find-NativeTrayIcon $modified) })) { throw 'The deleted native tray icon remained visible.' }
        Add-Observation 'S19.1' 'native-tray-delete' Pass 'Setting the app NotifyIcon invisible removed the actual panel icon.'
        [IO.File]::WriteAllText($command,'add')
        if (-not (Wait-Until -Condition { Find-NativeTrayIcon $modified })) { throw 'The real tray icon did not return after re-add.' }
        Restart-AcceptanceShell
        if (-not (Wait-Until -TimeoutMs 15000 -Condition { Find-NativeTrayIcon $modified })) { throw 'The app did not re-register its icon after TaskbarCreated on host restart.' }
        Add-Observation 'S19.5' 'native-tray-taskbar-created' Pass 'The surviving independent app re-registered its real icon after the shell restarted.'
        Stop-Process -Id $process.Id -Force
        if (-not (Wait-Until -TimeoutMs 10000 -Condition { -not (Find-NativeTrayIcon $modified) })) { throw 'The native icon remained after its owner process died.' }
        Add-Observation 'S19.4' 'native-tray-dead-owner' Pass 'Killing the real owner process removed its orphan icon.'
    } finally {
        if (-not $process.HasExited) { [IO.File]::WriteAllText($command,'stop'); if (-not $process.WaitForExit(3000)) { Stop-Process -Id $process.Id -Force } }
    }
}
