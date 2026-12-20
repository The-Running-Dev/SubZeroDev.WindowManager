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
        $item = Find-UiaItem -Handle $window.Handle -NameLike $Name
        if ($item) { return $item }
    }
    return $null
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
        $item = Wait-Until -TimeoutMs 15000 -Condition { Find-NativeTrayIcon $name }
        if (-not $item) { throw 'The real Shell_NotifyIcon icon did not reach the replacement panel.' }
        Add-Observation 'S19.1' 'native-tray-add' Pass 'An independent NotifyIcon app appeared with its actual tooltip.' @($events,(Save-Screen 'native-tray-added'))
        $point = Get-Center $item
        Click-At $point.X $point.Y
        if (-not (Wait-Until -Condition { (Test-Path -LiteralPath $events) -and ([IO.File]::ReadAllText($events).Contains('click-Left')) })) { throw 'The native tray app did not receive the real left-click callback.' }
        Add-Observation 'S19.2' 'native-tray-left-click' Pass 'A physical pointer click on the panel reached the independent app callback.' @($events)
        Click-At $point.X $point.Y -Right
        $entry = Wait-Until -Condition {
            foreach ($window in @(Get-TopWindows -ProcessId @([uint32]$process.Id))) {
                $found = Find-UiaItem -Handle $window.Handle -NameLike 'WM-ACC-TRAY action'
                if ($found) { return $found }
            }
        }
        if (-not $entry) { throw 'The native tray app context menu did not open after a real right click.' }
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
