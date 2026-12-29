# Real recovery commands and crash paths, confined to the acknowledged disposable VM.
# Called last: each fallback deliberately returns ownership of the desktop to Explorer.
function Test-ExplorerShell {
    $owner = [WmAcc]::ShellProcess()
    if (-not $owner) { return $false }
    $process = Get-Process -Id $owner -ErrorAction SilentlyContinue
    return ($process -and $process.ProcessName -eq 'explorer')
}

function Start-RecoveryGuardian {
    $process = Start-Process -FilePath $script:Acc.Exe -WorkingDirectory $script:Acc.Install -ArgumentList '--mode replacement --take-over' -PassThru -WindowStyle Hidden
    if ($process.WaitForExit(4000)) { throw "Recovery Guardian exited early with $($process.ExitCode)." }
    if (-not (Wait-AcceptanceInitialViews -TimeoutMs 120000)) { throw 'Recovery host never made its initial contributions live.' }
    if (Test-ExplorerShell) { throw 'Explorer still owns the shell after replacement takeover.' }
    return $process
}

function Get-RecoveryDialog {
    param([int]$GuardianId)
    Get-TopWindows -ProcessId @([uint32]$GuardianId) -ClassName '#32770' | Select-Object -First 1
}

function Invoke-ProbeRecovery {
    $path = Join-Path $script:Acc.DataRoot 'settings.json'
    $existed = Test-Path -LiteralPath $path
    $original = if ($existed) { [IO.File]::ReadAllBytes($path) } else { $null }
    $hostOverride = $env:SUBZERODEV_WM_HOST_EXE
    $settings = if ($existed) { Get-Content -LiteralPath $path -Raw | ConvertFrom-Json } else { [pscustomobject]@{ schemaVersion = 1 } }
    if (-not $settings.PSObject.Properties['hotkeys']) { $settings | Add-Member hotkeys ([pscustomobject]@{}) }
    $settings.hotkeys | Add-Member -NotePropertyName 'host.settings.open' -NotePropertyValue 'Ctrl+Alt+S' -Force
    $settings.hotkeys | Add-Member -NotePropertyName 'host.shell.restoreExplorer' -NotePropertyValue 'Ctrl+Alt+R' -Force
    $settings | Add-Member -NotePropertyName restartPolicy -NotePropertyValue ([pscustomobject]@{ maxRestarts = 0; windowSeconds = 300 }) -Force
    try {
        [IO.File]::WriteAllText($path, ($settings | ConvertTo-Json -Depth 30), $script:AccUtf8)
        Stop-WindowManager -PreserveShellRuntime
        $since = [DateTimeOffset]::UtcNow
        $guardian = Start-RecoveryGuardian
        $bindings = Wait-Until -TimeoutMs 15000 -Condition {
            $lines = @(Get-HostLogLines -Since $since)
            ($lines | Where-Object { $_.Message -like '*Ctrl+Alt+S invokes host.settings.open*' }) -and
            ($lines | Where-Object { $_.Message -like '*Ctrl+Alt+R invokes host.shell.restoreExplorer*' })
        }
        if (-not $bindings) { throw 'The real Settings and Restore Explorer command bindings were not registered.' }
        Send-Chord @('CTRL', 'ALT') 'S'
        $window = Wait-Until -TimeoutMs 15000 -Condition { Get-TopWindows -ProcessId @(Get-HostProcessIds) -TitleLike 'SubZeroDev.WindowManager settings' | Select-Object -First 1 }
        if (-not $window) { throw 'The real Settings command did not open its window.' }
        if (-not (Set-ForegroundByClick $window)) { throw 'The real Settings window could not take foreground before the Appearance click.' }
        $page = Find-UiaItem -Handle $window.Handle -NameLike 'Appearance page'
        if (-not $page) { throw 'The Appearance page is missing.' }
        $point = Get-Center $page; Click-At -X $point.X -Y $point.Y
        $toggle = Wait-Until -TimeoutMs 5000 -Condition { Find-UiaItem -Handle $window.Handle -NameLike 'Use as my shell' }
        if (-not $toggle) { throw 'The real shell registration toggle is missing.' }
        $point = Get-Center $toggle; Click-At -X $point.X -Y $point.Y
        $off = Wait-Until -TimeoutMs 10000 -Condition { [string](Get-ShellRegistration) -notlike '*SubZeroDev.WindowManager*' }
        $alive = @(Get-HostProcessIds).Count -eq 1
        Add-Observation 'WaysBack' 'settings-appearance-shell-off' $(if ($off -and $alive) { 'Pass' } else { 'Fail' }) "Actual Appearance toggle removed replacement registration=$([bool]$off); current host remains alive=$alive." @((Save-Screen 'recovery-settings-off'),(Save-UiaDump $window.Handle 'recovery-settings-off'))
        if (-not $off -or -not $alive) { throw 'Settings did not unregister the shell while keeping the current desktop usable.' }
        $registered = Invoke-Guardian @('--shell', 'on') 'recovery-rearm'
        if ($registered.ExitCode -ne 0) { throw 'Could not restore replacement registration after the Settings check.' }
        [WmAcc]::Close($window.Handle)
        Send-Chord @('CTRL', 'ALT') 'R'
        $restored = Wait-Until -TimeoutMs 60000 -PollMs 250 -Condition { (Test-ExplorerShell) -and -not @(Get-HostProcessIds).Count }
        $ended = $guardian.WaitForExit(10000)
        $normal = $ended -and $guardian.ExitCode -eq 0
        Add-Observation 'WaysBack' 'same-session-restore-command' $(if ($restored -and $normal) { 'Pass' } else { 'Fail' }) "Actual Restore Explorer command; Explorer owns the desktop and host exited=$([bool]$restored); Guardian normal exit=$normal." @((Save-Screen 'recovery-restore-command'))
        if (-not $restored -or -not $normal) { throw 'Restore Explorer did not return this session to Explorer normally.' }

        # A real host crash with the documented zero-restart policy must restore
        # Explorer BEFORE its recovery dialog is acknowledged.
        $guardian = Start-RecoveryGuardian
        $hosts = @(Get-HostProcessIds)
        if ($hosts.Count -ne 1) { throw 'Expected exactly one actual replacement host before crashing it.' }
        Stop-Process -Id $hosts[0] -Force
        $dialog = Wait-Until -TimeoutMs 60000 -PollMs 250 -Condition { if (Test-ExplorerShell) { Get-RecoveryDialog $guardian.Id } }
        $shot = Save-Screen 'recovery-spent-budget-before-dismiss'
        if (-not $dialog) { throw 'The real exhausted-budget path did not restore Explorer and show its recovery dialog.' }
        $dump = Save-UiaDump $dialog.Handle 'recovery-spent-budget'
        if (-not (Set-ForegroundByClick $dialog)) { throw 'The recovery dialog could not take foreground above the restored desktop.' }
        $ok = Find-UiaItem -Handle $dialog.Handle -NameLike 'OK'
        if (-not $ok) { throw 'The recovery dialog has no accessible OK button.' }
        $point = Get-Center $ok; Click-At -X $point.X -Y $point.Y
        $ended = $guardian.WaitForExit(10000)
        $spent = $ended -and $guardian.ExitCode -eq 3 -and (Test-ExplorerShell)
        Add-Observation 'WaysBack' 'spent-restart-budget' $(if ($spent) { 'Pass' } else { 'Fail' }) "A real host crash with maxRestarts=0 restored the actual Explorer shell before dismissal; Guardian exit is 3=$spent." @($shot,$dump)
        if (-not $spent) { throw 'The exhausted-budget Guardian did not exit with RestartBudgetSpent (3).' }

        Stop-WindowManager -PreserveShellRuntime
        try {
            $env:SUBZERODEV_WM_HOST_EXE = Join-Path $script:Acc.Results ('missing-host-' + [guid]::NewGuid().ToString('N') + '.exe')
            $missing = Start-Process -FilePath $script:Acc.Exe -WorkingDirectory $script:Acc.Install -ArgumentList '--mode replacement --take-over' -PassThru -WindowStyle Hidden
            $ended = $missing.WaitForExit(60000)
            $shell = Wait-Until -TimeoutMs 30000 -Condition { Test-ExplorerShell }
            $passed = $ended -and $missing.ExitCode -eq 4 -and $shell -and -not @(Get-HostProcessIds).Count
            Add-Observation 'WaysBack' 'missing-host-fallback' $(if ($passed) { 'Pass' } else { 'Fail' }) "Documented host path override names a nonexistent file; Guardian exit 4, no host and actual Explorer ownership=$([bool]$passed)." @((Save-Screen 'recovery-missing-host'))
            if (-not $passed) { throw 'Missing-host fallback did not restore Explorer and exit HostNotStarted (4).' }
        } finally { $env:SUBZERODEV_WM_HOST_EXE = $hostOverride }

        # This is real keyboard state at Guardian entry, deliberately reported
        # separately from holding Shift during a fresh Windows sign-in.
        Stop-WindowManager -PreserveShellRuntime
        Send-KeyDown SHIFT
        try {
            $shift = Start-Process -FilePath $script:Acc.Exe -WorkingDirectory $script:Acc.Install -ArgumentList '--mode replacement' -PassThru -WindowStyle Hidden
            $ended = $shift.WaitForExit(30000)
        } finally { Send-KeyUp SHIFT }
        $shell = Wait-Until -TimeoutMs 30000 -Condition { Test-ExplorerShell }
        $passed = $ended -and $shift.ExitCode -eq 0 -and $shell -and -not @(Get-HostProcessIds).Count
        Add-Observation 'WaysBack' 'shift-at-guardian-entry' $(if ($passed) { 'Pass' } else { 'Fail' }) "Real held Shift at replacement Guardian entry returned normal exit and actual Explorer ownership=$([bool]$passed). This does not qualify a fresh Windows sign-in." @((Save-Screen 'recovery-shift-entry'))
        if (-not $passed) { throw 'The real held-Shift Guardian escape failed.' }
    } finally {
        $env:SUBZERODEV_WM_HOST_EXE = $hostOverride
        if ($existed) { [IO.File]::WriteAllBytes($path, $original) } else { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
    }
}
