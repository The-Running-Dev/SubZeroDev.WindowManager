# Native software acceptance fixtures. Only called after Assert-DisposableVm.
# No test-hook state or synthetic shell snapshots are used.
function Set-AcceptanceDesktopLayout {
    $path = Join-Path $script:Acc.DataRoot 'layouts\subzerodev.default.json'
    $backup = Join-Path $script:Acc.Results 'layout-before-fixture.json'
    $receipt = Join-Path $script:Acc.Results 'layout-fixture.json'
    if (Test-Path -LiteralPath $receipt) { throw 'A previous layout fixture has not been restored.' }
    $existed = Test-Path -LiteralPath $path
    if ($existed) { Copy-Item -LiteralPath $path -Destination $backup }
    $source = @(Get-ShippedLayoutCandidates -Install $script:Acc.Install -FileName 'subzerodev.shell.json' | Where-Object { Test-Path -LiteralPath $_ })[0]
    if (-not $source) { throw 'The packaged replacement layout is missing.' }
    $layout = Get-Content -LiteralPath $source -Raw | ConvertFrom-Json
    $layout.id = 'subzerodev.default'
    $layout.panels = @($layout.panels) + @([pscustomobject]@{
        id = [guid]::NewGuid().ToString(); monitor = 'primary'
        placement = @{ float = @{ x = 25; y = 35; width = 650; height = 540 } }
        thickness = 96; behaviour = 'desktop'
        zones = @{ start = @(@{ id = [guid]::NewGuid().ToString(); plugin = 'subzerodev.desktop-icons'; contribution = 'icons' }) }
    })
    [IO.Directory]::CreateDirectory((Split-Path $path -Parent)) | Out-Null
    [IO.File]::WriteAllText($receipt, (@{ existed = [bool]$existed } | ConvertTo-Json), $script:AccUtf8)
    [IO.File]::WriteAllText($path, ($layout | ConvertTo-Json -Depth 30), $script:AccUtf8)
}

function Restore-AcceptanceDesktopLayout {
    $receipt = Join-Path $script:Acc.Results 'layout-fixture.json'
    if (-not (Test-Path -LiteralPath $receipt)) { return }
    $path = Join-Path $script:Acc.DataRoot 'layouts\subzerodev.default.json'
    $state = Get-Content -LiteralPath $receipt -Raw | ConvertFrom-Json
    if ($state.existed) { Copy-Item -LiteralPath (Join-Path $script:Acc.Results 'layout-before-fixture.json') -Destination $path -Force }
    else { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $receipt -Force
}

function Restart-AcceptanceShell {
    # Hand-edited plugin enablement takes effect on the next host start. Kill
    # Guardian first so this deliberate restart is not charged to its crash budget.
    # Keep the application broker during an intentional replacement restart.
    # Releasing its shell window lets Windows restore Explorer between hosts.
    Stop-WindowManager -PreserveShellRuntime
    $script:CurrentTaskbarTrace = Join-Path $script:Acc.Results ('host-taskbar-trace-' + [guid]::NewGuid().ToString('N') + '.jsonl')
    $env:SUBZERODEV_WM_TASKBAR_TRACE = $script:CurrentTaskbarTrace
    $worker = Start-Process -FilePath $script:Acc.Exe -WorkingDirectory $script:Acc.Install -ArgumentList '--mode replacement' -PassThru -WindowStyle Hidden
    if ($worker.WaitForExit(4000)) { throw "Replacement Guardian exited with $($worker.ExitCode) during fixture restart." }
    $ready = Start-WindowManager
    if (-not $ready.Ready) { throw $ready.Reason }
    $live = Wait-AcceptanceInitialViews -TimeoutMs 120000
    if (-not $live) { throw 'Replacement host did not make every initial contribution live after the fixture restart.' }
    if (Get-Process explorer -ErrorAction SilentlyContinue) { throw 'Explorer unexpectedly started during the replacement fixture restart.' }
}

function Wait-AcceptanceInitialViews {
    param([int] $TimeoutMs = 120000)
    Wait-Until -TimeoutMs $TimeoutMs -PollMs 300 -Condition {
        # Logs survive both host restarts and guest reboots. Windows can reuse
        # the PID, so an earlier host's readiness must not qualify this process.
        $starts = @{}
        foreach ($hostId in @(Get-HostProcessIds)) {
            try {
                $process = Get-Process -Id $hostId -ErrorAction Stop
                if ($process) { $starts[[uint32]$hostId] = ([DateTimeOffset]$process.StartTime).ToUnixTimeMilliseconds() }
            } catch { } # A disappearing/inaccessible host cannot be ready.
        }
        Get-HostLogLines | Where-Object {
            $_.Message -match 'InitialViewsReady pid=(\d+) count=(\d+) utcMs=(\d+)\.' -and
            $starts.ContainsKey([uint32]$Matches[1]) -and
            [long]$Matches[3] -ge $starts[[uint32]$Matches[1]]
        } | Select-Object -Last 1
    }
}

function Invoke-ProbeSwitcherFallback {
    $path = Join-Path $script:Acc.DataRoot 'settings.json'
    $existed = Test-Path -LiteralPath $path
    $original = if ($existed) { [IO.File]::ReadAllBytes($path) } else { $null }
    $settings = if ($existed) { Get-Content -LiteralPath $path -Raw | ConvertFrom-Json } else { [pscustomobject]@{ schemaVersion = 1 } }
    if (-not $settings.PSObject.Properties['plugins']) { $settings | Add-Member plugins ([pscustomobject]@{}) }
    $settings.plugins | Add-Member -NotePropertyName 'subzerodev.switcher' -NotePropertyValue ([pscustomobject]@{ enabled = $false }) -Force
    try {
        [IO.File]::WriteAllText($path, ($settings | ConvertTo-Json -Depth 30), $script:AccUtf8)
        Restart-AcceptanceShell
        $disabled = [bool](Wait-Until -TimeoutMs 20000 -PollMs 200 -Condition { -not (Get-Process -Name 'SubZeroDev.WindowManager.Plugins.Switcher' -ErrorAction SilentlyContinue) })
        if (-not $disabled) { throw 'The switcher worker did not stop after disabling it in settings.' }
        $a = Start-FixtureWindow 'WM-ACC-FALLBACK-A' 'Plum' 80 80
        $b = Start-FixtureWindow 'WM-ACC-FALLBACK-B' 'LightSalmon' 390 260
        if (-not (Set-ForegroundByClick $a) -or -not (Set-ForegroundByClick $b)) { throw 'Cannot focus the fallback fixtures.' }
        $before = @(Get-HostWindows | ForEach-Object { $_.Handle })
        Send-KeyDown ALT
        try {
            Send-KeyTap TAB
            Start-Sleep -Milliseconds 800
            $overlay = @(Get-HostWindows | Where-Object { $before -notcontains $_.Handle })
            $shot = Save-Screen 'switcher-disabled-fallback'
        } finally { Send-KeyUp ALT }
        $returned = [bool](Wait-Until -TimeoutMs 5000 -Condition { [WmAcc]::Foreground() -eq $a.Handle })
        Add-Observation 'S31' 'disabled-fallback' $(if ($disabled -and $returned -and -not $overlay.Count) { 'Pass' } else { 'Fail' }) "switcher stopped=$disabled; native Alt+Tab selected fixture A=$returned; new host overlays=$($overlay.Count)" @($shot)
    } finally {
        if ($existed) { [IO.File]::WriteAllBytes($path, $original) } else { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
        Stop-Fixtures
        Restart-AcceptanceShell
        $ready = Wait-Until -TimeoutMs 20000 -Condition { Get-Process -Name 'SubZeroDev.WindowManager.Plugins.Switcher' -ErrorAction SilentlyContinue }
        Add-Observation 'S31' 'enabled-after-fallback' $(if ($ready) { 'Pass' } else { 'Fail' }) 'The original settings were restored and the switcher worker must restart.'
    }
}

function Invoke-ProbeIdleCpu {
    Close-OpenPopups
    Stop-Fixtures
    Move-MouseTo 900 600
    Start-Sleep -Seconds 30
    $processes = @(Get-Process | Where-Object { $_.ProcessName -like 'SubZeroDev.WindowManager*' })
    $samples = @()
    for ($index = 1; $index -le 3; $index++) {
        $before = @{}
        foreach ($process in $processes) { $before[$process.Id] = $process.TotalProcessorTime.TotalSeconds }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        Start-Sleep -Seconds 10
        $after = @(Get-Process | Where-Object { $_.ProcessName -like 'SubZeroDev.WindowManager*' })
        $duration = $clock.Elapsed.TotalSeconds
        $changed = @($after | Where-Object { -not $before.ContainsKey($_.Id) }).Count -or $after.Count -ne $before.Count
        $workers = @($after | Where-Object ProcessName -eq 'SubZeroDev.WindowManager.Plugins.Notifications')
        $seconds = 0.0
        $workerSeconds = 0.0
        foreach ($process in $after) {
            if ($before.ContainsKey($process.Id)) {
                $delta = $process.TotalProcessorTime.TotalSeconds - $before[$process.Id]
                $seconds += $delta
                if ($workers.Id -contains $process.Id) { $workerSeconds += $delta }
            }
        }
        # The S24.8 contract is percent of ONE CORE, regardless of VM vCPU count.
        $percent = 100.0 * $workerSeconds / $duration
        $samples += @{ window=$index; durationSeconds=$duration; workerCpuSeconds=$workerSeconds; workerOneCorePercent=$percent; totalOneCorePercent=(100.0 * $seconds / $duration); processIds=@($after.Id); processSetChanged=[bool]$changed }
        Add-Observation 'S24.8' ('notification-idle-one-core-' + $index) $(if (-not $changed -and $workers.Count -eq 1 -and $percent -lt 2.0) { 'Pass' } else { 'Fail' }) ('Notification worker: {0:N3}% of one core over {1:N1}s; workers={2}; process set changed={3}; strict <2% limit.' -f $percent, $duration, $workers.Count, $changed)
        $processes = $after
    }
    $sample = @{ logicalProcessors=[Environment]::ProcessorCount; samples=$samples }
    $file = Join-Path $script:Acc.Results ('idle-cpu-' + $script:Acc.Stage + '.json')
    [IO.File]::WriteAllText($file, ($sample | ConvertTo-Json -Depth 5), $script:AccUtf8)
}

function Open-AcceptanceOverview {
    Close-OpenPopups
    foreach ($panel in @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' })) {
        $button = Find-UiaItem -Handle $panel.Handle -NameLike 'Desktops'
        if ($button) {
            $point = Get-Center $button
            Click-At -X $point.X -Y $point.Y
            $popup = Wait-PopupOpen 5000
            if ($popup) { return $popup }
        }
    }
    throw 'The real Desktops button did not open its overview.'
}

function Invoke-ProbeOtherDesktop {
    $fixture = Start-FixtureWindow 'WM-ACC-OTHER-DESKTOP' 'Plum' 180 140
    $overview = Open-AcceptanceOverview
    $create = Find-UiaItem -Handle $overview.Handle -NameLike 'Add a desktop'
    if (-not $create) { throw 'The overview has no Add a desktop button.' }
    $point = Get-Center $create
    Click-At -X $point.X -Y $point.Y
    Start-Sleep -Seconds 2
    $second = Find-UiaItem -Handle $overview.Handle -NameLike 'Desktop 2'
    if (-not $second) { throw 'The native overview did not publish the new desktop.' }
    $point = Get-Center $second
    Click-At -X $point.X -Y $point.Y
    $hidden = [bool](Wait-Until -TimeoutMs 8000 -Condition { @(Get-TopWindows -IncludeHidden | Where-Object { $_.Handle -eq $fixture.Handle -and -not $_.Visible }).Count })
    Add-Observation 'S26.9' 'switch-hides-other-desktop-window' $(if ($hidden) { 'Pass' } else { 'Fail' }) 'Selecting Desktop 2 must hide the real fixture HWND on Desktop 1.' @((Save-Screen 'other-desktop-hidden'))
    try {
        $overview = Open-AcceptanceOverview
        $entry = Find-OverviewWindowButton -Handle $overview.Handle -Title 'WM-ACC-OTHER-DESKTOP'
        $dump = Save-UiaDump $overview.Handle 'other-desktop-overview'
        $shot = Save-Screen 'other-desktop-overview'
        if (-not $entry) { throw 'The overview omitted the real window on the other shell desktop.' }
        $point = Get-Center $entry
        Click-At -X $point.X -Y $point.Y
        $activated = [bool](Wait-Until -TimeoutMs 8000 -Condition { [WmAcc]::Foreground() -eq $fixture.Handle })
        Add-Observation 'S26.9' 'other-desktop-card-activates-window' $(if ($hidden -and $activated) { 'Pass' } else { 'Fail' }) "Other-desktop entry exposed through UIA; selecting it switched back and activated the original HWND=$activated. Hidden-window live pixels are not inferred from a card." @($dump, $shot, (Save-Screen 'other-desktop-activated'))
    } finally {
        Close-OpenPopups
        Stop-Fixtures
    }
}

function Invoke-ProbeShellRoleCloaking {
    $exe = Join-Path $script:Acc.Install 'notification-fixture\probe\shell-role\ShellRoleProbe.exe'
    $output = Join-Path $script:Acc.Results 'shell-role-cloaking.json'
    if (-not (Test-Path -LiteralPath $exe)) { throw 'The native shell-role fixture is missing.' }
    Remove-Item -LiteralPath $output -Force -ErrorAction SilentlyContinue
    $process = $null
    try {
        $target = Start-FixtureWindow 'WM-ACC-CLOAK'
        Stop-WindowManager -PreserveShellRuntime
        if (Get-Process explorer -ErrorAction SilentlyContinue) { throw 'Shell-role qualification requires Explorer to be absent.' }
        $arguments = "$($target.Handle) $($target.ProcessId) `"$output`""
        $process = Start-Process -FilePath $exe -WorkingDirectory (Split-Path $exe -Parent) -ArgumentList $arguments -WindowStyle Hidden -PassThru
        if (-not $process.WaitForExit(20000)) { throw 'The native shell-role fixture timed out.' }
        if (-not (Test-Path -LiteralPath $output)) { throw 'The native shell-role fixture produced no result.' }
        $result = Get-Content -LiteralPath $output -Raw | ConvertFrom-Json
        $shellOwner = $result.shellPid -gt 0 -and ($result.shellPid -eq $process.Id -or $result.shellRuntime -eq $true)
        $identity = $result.probePid -eq $process.Id -and $result.hookPid -eq $process.Id -and $shellOwner -and $result.targetPid -eq $target.ProcessId -and $result.expectedPid -eq $target.ProcessId -and $process.Id -ne $target.ProcessId
        $restored = $result.restored -eq $true -and $result.before -eq 0 -and $result.after -eq 0
        $supported = $result.supported -eq $true -and $result.setResult -eq 0 -and $result.during -ne 0 -and $result.restoreResult -eq 0
        $denied = $result.supported -eq $false -and $result.setResult -eq -2147024891
        $ok = $process.ExitCode -eq 0 -and $result.passed -eq $true -and $identity -and $restored -and ($supported -or $denied)
        Add-Observation 'S26.9' 'native-shell-role-cloaking' $(if ($ok) { 'Pass' } else { 'Fail' }) "Production shell hook PID=$($result.hookPid); shell owner PID=$($result.shellPid); trusted Windows runtime=$($result.shellRuntime); external target PID=$($result.targetPid); supported=$supported; HRESULT=$($result.setResult); before/during/after=$($result.before)/$($result.during)/$($result.after). Access denied records an unsupported capability; other-desktop live pixels remain disabled." @($output)
    } finally {
        try {
            if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
        } finally {
            try { Stop-Fixtures } finally { Restart-AcceptanceShell }
        }
    }
}

function Test-AcceptanceColdBoot {
    $current = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().ToString('o')
    $baseline = Join-Path $script:Acc.Results 'boot-before-replacement.txt'
    if (-not (Test-Path -LiteralPath $baseline)) { throw 'The pre-replacement boot record is missing.' }
    $previous = [IO.File]::ReadAllText($baseline)
    Add-Observation 'WaysBack' 'cold-boot-replacement-shell' $(if ($previous -ne $current -and -not (Get-Process explorer -ErrorAction SilentlyContinue) -and (Get-HostProcessIds).Count) { 'Pass' } else { 'Fail' }) "Native runner reboot: before=$previous; now=$current. The replacement shell must be running without Explorer after this actual reboot."
}

function Invoke-ProbeFolderWindow {
    $hosts = @(Get-HostProcessIds)
    $explorers = @(Get-Process explorer -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
    $windows = @(Get-TopWindows -ClassName 'CabinetWClass' | ForEach-Object { $_.Handle })
    $owner = [WmAcc]::ShellProcess()
    $runtime = $owner -and (Test-AcceptanceShellRuntime (Get-Process -Id $owner -ErrorAction SilentlyContinue))
    if ($hosts.Count -ne 1 -or ($owner -ne $hosts[0] -and -not $runtime) -or $explorers.Count) {
        throw 'Folder qualification requires one replacement shell and no Explorer process.'
    }
    try {
        Send-Chord @('WIN') 'E'
        $folder = Wait-Until -TimeoutMs 30000 -Condition {
            Get-TopWindows -ClassName 'CabinetWClass' | Where-Object { $windows -notcontains $_.Handle } | Select-Object -First 1
        }
        if (-not $folder) { throw 'Real Win+E did not open a File Explorer folder window.' }
        $process = Get-Process -Id $folder.ProcessId -ErrorAction SilentlyContinue
        $sameHost = @(Get-HostProcessIds)
        $ok = $process -and $process.ProcessName -eq 'explorer' -and $sameHost.Count -eq 1 -and
            $sameHost[0] -eq $hosts[0] -and [WmAcc]::ShellProcess() -eq $owner
        Add-Observation 'S18.7' 'folder-without-second-shell' $(if ($ok) { 'Pass' } else { 'Fail' }) "Real Win+E opened CabinetWClass HWND=$($folder.Handle), PID=$($folder.ProcessId); original host PID=$($hosts[0]) and shell owner PID=$owner unchanged=$([bool]$ok); trusted Windows runtime=$runtime." @((Save-Screen 'folder-without-second-shell'), (Save-UiaDump $folder.Handle 'folder-without-second-shell'))
        if (-not $ok) { throw 'Opening the real Explorer folder changed shell ownership or the replacement host.' }
    } finally {
        # This probe starts with no Explorer process. Close its folder windows,
        # then drain only processes it introduced before later shell restarts.
        foreach ($window in @(Get-TopWindows -ClassName 'CabinetWClass' | Where-Object { $windows -notcontains $_.Handle })) { [WmAcc]::Close($window.Handle) }
        $null = Wait-Until -TimeoutMs 3000 -Condition { -not @(Get-TopWindows -ClassName 'CabinetWClass' | Where-Object { $windows -notcontains $_.Handle }).Count }
        foreach ($process in @(Get-Process explorer -ErrorAction SilentlyContinue | Where-Object { $explorers -notcontains $_.Id })) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
    }
}
