# Test identities and consent are set up outside the product, only in the disposable guest.
function Save-AcceptanceNotificationPlatform {
    param([string]$Label)
    # Read-only broker diagnostics, without reading any notification contents.
    try {
        [pscustomobject]@{
            utc = [DateTime]::UtcNow.ToString('o')
            services = @(Get-CimInstance Win32_Service -Filter "Name LIKE 'Wpn%'" |
                Select-Object Name, State, StartMode, ProcessId, ExitCode)
            processes = @(Get-Process explorer,ShellExperienceHost,RuntimeBroker,StartMenuExperienceHost -ErrorAction SilentlyContinue |
                Select-Object ProcessName, Id, SessionId)
            packages = @(Get-AppxPackage Microsoft.Windows.ShellExperienceHost |
                Select-Object Name, PackageFullName, Status, InstallLocation)
            # Service crashes can make both the independent producer and the
            # listener fail. Preserve Windows' fault evidence without toast text.
            faults = @(foreach ($log in 'Application','System') {
                Get-WinEvent -FilterHashtable @{ LogName=$log; StartTime=(Get-Date).AddHours(-3); Level=1,2 } -MaxEvents 100 -ErrorAction SilentlyContinue |
                    Where-Object { $_.ProviderName -in 'Application Error','Windows Error Reporting','Service Control Manager' } |
                    Select-Object TimeCreated, ProviderName, Id, Message
            })
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $script:Acc.Results ("notification-platform-$Label.json")) -Encoding UTF8
    } catch { Write-Warning "Notification platform diagnostics: $($_.Exception.Message)" }
}

function Grant-AcceptanceNotificationAccess {
    param([string]$Directory, [string]$FamilyPrefix)
    $name = if ($FamilyPrefix -eq 'SubZeroDev.WindowManager.Notifications') { 'NotificationAccess.exe' } else { 'SubZeroDev.WindowManager.NotificationProbe.exe' }
    $exe = Join-Path $Directory $name
    $process = Start-Process -FilePath $exe -WorkingDirectory $Directory -ArgumentList '--access-only' -PassThru
    [void]$script:Acc.Fixtures.Add($process)
    $clock = [Diagnostics.Stopwatch]::StartNew()
    while (-not $process.HasExited -and $clock.Elapsed.TotalSeconds -lt 135) {
        foreach ($window in @(Get-TopWindows)) {
            $allow = Find-UiaItem -Handle $window.Handle -NameLike 'Allow'
            if ($allow -and $allow.Type -eq 'Button') {
                $point = Get-Center $allow
                Click-At -X $point.X -Y $point.Y
                break
            }
        }
        Start-Sleep -Milliseconds 500
    }
    $log = Join-Path $Directory 'probe-output.txt'
    $saved = Join-Path $script:Acc.Results ($FamilyPrefix + '-notification-access.txt')
    if (Test-Path -LiteralPath $log) { Copy-Item -LiteralPath $log -Destination $saved -Force }
    $text = if (Test-Path -LiteralPath $saved) { [IO.File]::ReadAllText($saved) } else { '' }
    if (-not $process.HasExited -or $process.ExitCode -ne 0 -or $text -notmatch 'accessAfter: Allowed' -or $text -notmatch ('packageIdentity: ' + [regex]::Escape($FamilyPrefix) + '_')) {
        throw "Notification consent/identity failed for $FamilyPrefix. See $saved."
    }
    Add-Observation 'S24.9' ($FamilyPrefix + '-real-consent') Pass 'Registered test identity; Windows consent was granted through its real dialog, and the listener reported Allowed.' @($saved)
}

function Invoke-ProbeNotificationSetup {
    $fixture = Join-Path $script:Acc.Install 'notification-fixture'
    if (-not (Test-Path -LiteralPath (Join-Path $fixture 'worker.msix'))) { throw 'The signed notification fixture is missing from this bundle.' }
    Stop-WindowManager
    $worker = Get-ChildItem -LiteralPath $script:Acc.Install -Recurse -File -Filter 'SubZeroDev.WindowManager.Plugins.Notifications.exe' | Select-Object -First 1
    if (-not $worker) { throw 'The production notifications worker is missing.' }
    $helper = Join-Path $worker.Directory.FullName 'acceptance-access'
    [IO.Directory]::CreateDirectory($helper) | Out-Null
    Get-ChildItem -LiteralPath (Join-Path $fixture 'probe/access') -Force | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $helper -Recurse -Force }
    Add-AppxPackage -Path (Join-Path $fixture 'worker.msix') -ExternalLocation $worker.Directory.FullName
    Add-AppxPackage -Path (Join-Path $fixture 'probe.msix') -ExternalLocation (Join-Path $fixture 'probe')
    Grant-AcceptanceNotificationAccess -Directory $helper -FamilyPrefix 'SubZeroDev.WindowManager.Notifications'
    Grant-AcceptanceNotificationAccess -Directory (Join-Path $fixture 'probe') -FamilyPrefix 'SubZeroDev.WindowManager.NotificationProbe'
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications'
    $value = Get-AcceptanceToastEnabled
    if ($null -ne $value -and $value -eq 0) { throw 'Windows notifications are switched off in this fixture.' }
    Add-Observation 'S24.9' 'windows-notifications-switch' Pass 'Windows notification switch is enabled (or uses its enabled default); test trust and access were prepared outside the product.'
    Save-AcceptanceNotificationPlatform 'prepared'
}

function Get-AcceptanceToastEnabled {
    # Missing values are the enabled default. Get-ItemPropertyValue throws for
    # a missing property even with SilentlyContinue in Windows PowerShell 5.1.
    $key = Get-Item -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications' -ErrorAction SilentlyContinue
    if ($key) { return $key.GetValue('ToastEnabled', $null) }
    return $null
}

function Invoke-ProbeNotificationSwitch {
    # External fixture setup, never product policy: use the real account switch
    # that Windows and RealHistory read, then restore its original absent/value state.
    $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications'
    $original = Get-AcceptanceToastEnabled
    if ($null -ne $original -and $original -eq 0) { throw 'The notification fixture must start with notifications enabled.' }
    try {
        Set-ItemProperty -Path $key -Name ToastEnabled -Value 0 -Type DWord
        Restart-AcceptanceShell
        Send-Chord 'WIN' 'N'
        $popup = Wait-PopupOpen 8000
        if (-not $popup) { throw 'The notification setup popup did not open with the account switch off.' }
        $off = Wait-Until -TimeoutMs 15000 -Condition {
            Find-UiaItem -Handle $popup.Handle -NameLike 'Notifications are switched off for your account.'
        }
        $stillOff = (Get-ItemPropertyValue -Path $key -Name ToastEnabled) -eq 0
        Add-Observation 'S24.9' 'account-switch-off-is-observed' $(if ($off -and $stillOff) { 'Pass' } else { 'Fail' }) 'The fixture set the real Windows account switch off; the normally launched worker must show its switched-off setup state and leave the switch off.' @((Save-Screen 'notification-switch-off'), (Save-UiaDump $popup.Handle 'notification-switch-off'))
        if (-not $off -or -not $stillOff) { throw 'The production notification worker did not respect the account switch.' }
    } finally {
        if ($null -eq $original) { Remove-ItemProperty -Path $key -Name ToastEnabled -ErrorAction SilentlyContinue }
        else { Set-ItemProperty -Path $key -Name ToastEnabled -Value $original -Type DWord }
        Restart-AcceptanceShell
    }
    Send-Chord 'WIN' 'N'
    $popup = Wait-PopupOpen 8000
    if (-not $popup) { throw 'The notification centre did not reopen after restoring the account switch.' }
    $enabled = Wait-Until -TimeoutMs 15000 -Condition {
        Find-UiaItem -Handle $popup.Handle -NameLike 'Clear all notifications'
    }
    Add-Observation 'S24.9' 'account-switch-restored' $(if ($enabled) { 'Pass' } else { 'Fail' }) 'Restoring the original enabled/default switch must restore the real notification centre.' @((Save-Screen 'notification-switch-restored'), (Save-UiaDump $popup.Handle 'notification-switch-restored'))
    Close-OpenPopups
}

function Find-AcceptanceNotificationCentre {
    param([string] $ItemName)
    # Arrival toasts share the host's popup title. Resolve the actual centre on
    # every poll: a toast can expire, and the centre can be recreated while the
    # asynchronous native history read completes.
    foreach ($candidate in @(Get-PopupWindows)) {
        if (-not (Find-UiaItem -Handle $candidate.Handle -NameLike 'Clear all notifications')) { continue }
        if ($ItemName -and -not (Find-UiaItem -Handle $candidate.Handle -NameLike $ItemName)) { continue }
        return $candidate
    }
}

function Invoke-ProbeNativeNotifications {
    Save-AcceptanceNotificationPlatform 'replacement-before'
    $probe = Join-Path $script:Acc.Install 'notification-fixture\probe'
    $exe = Join-Path $probe 'SubZeroDev.WindowManager.NotificationProbe.exe'
    $activation = Join-Path $probe 'acceptance-activation.txt'
    Remove-Item -LiteralPath $activation -Force -ErrorAction SilentlyContinue
    # Only the producer started by this invocation can satisfy readiness.
    Remove-Item -LiteralPath (Join-Path $probe 'probe-output.txt') -Force -ErrorAction SilentlyContinue
    $process = $null
    try {
    $process = Start-Process -FilePath $exe -WorkingDirectory $probe -ArgumentList '--visible --acceptance-hold' -PassThru
    [void]$script:Acc.Fixtures.Add($process)
    $shown = Wait-Until -TimeoutMs 25000 -Condition {
        $file = Join-Path $probe 'probe-output.txt'
        (Test-Path -LiteralPath $file) -and ([IO.File]::ReadAllText($file) -match 'acceptanceMarker: [a-f0-9]{32}')
    }
    if (-not $shown) { throw 'The native notification producer did not publish its synthetic marker.' }
    $log = [IO.File]::ReadAllText((Join-Path $probe 'probe-output.txt'))
    if ($log -notmatch 'ownShown: True') { throw 'The native producer did not show a real notification.' }
    $marker = [regex]::Match($log, 'acceptanceMarker: ([a-f0-9]{32})').Groups[1].Value
    $shot = Save-Screen 'native-notification-raised'
    $windows = Save-WindowDump 'native-notification-raised'
    Send-Chord 'WIN' 'N'
    $popup = Wait-Until -TimeoutMs 8000 -Condition { Find-AcceptanceNotificationCentre }
    if (-not $popup) { throw 'The notification centre did not open with Win+N.' }
    $seen = Wait-Until -TimeoutMs 90000 -PollMs 1000 -Condition { Find-AcceptanceNotificationCentre -ItemName $marker }
    if ($seen) { $popup = $seen }
    $dump = Save-UiaDump $popup.Handle 'native-notification-centre'
    $centre = Save-Screen 'native-notification-centre'
    $explorerFree = -not (Get-Process explorer -ErrorAction SilentlyContinue)
    Add-Observation 'S24.1' 'explorer-free-native-history' $(if ($seen -and $explorerFree) { 'Pass' } else { 'Fail' }) "Real Windows producer marker read by the production worker under its normal suspended/job launch; marker visible=$([bool]$seen); Explorer absent=$explorerFree." @($shot,$windows,$dump,$centre)
    if (-not $seen) { throw 'The production worker did not expose the real Windows notification in its centre.' }
    # AUMID activation may reuse a running application. Close only our producer
    # after its real history is visible, leaving the notification and marker in
    # place, so the subsequent UI click must launch it and produce a receipt.
    if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction Stop }
    if (-not $process.WaitForExit(10000)) { throw 'The native notification producer did not exit before the activation check.' }
    # Native history arrives asynchronously and resizes this bottom-anchored
    # popup. Do not send a physical click to a stale, moving UIA rectangle.
    $clickState = @{ Previous = '' }
    $target = Wait-Until -TimeoutMs 8000 -PollMs 300 -Condition {
        $current = Find-AcceptanceNotificationCentre -ItemName $marker
        if (-not $current -or (Get-ForegroundInfo).Handle -ne $current.Handle) { $clickState.Previous = ''; return }
        $open = Find-UiaItem -Handle $current.Handle -NameLike 'Open the application'
        if (-not $open -or $open.Right -le $open.Left -or $open.Bottom -le $open.Top) { $clickState.Previous = ''; return }
        $bounds = '{0}:{1},{2},{3},{4}' -f $current.Handle,$open.Left,$open.Top,$open.Right,$open.Bottom
        if ($bounds -eq $clickState.Previous) { return [pscustomobject]@{ Window=$current; Button=$open } }
        $clickState.Previous = $bounds
    }
    if (-not $target) {
        $null = Save-Screen 'native-notification-activation-target-failed'
        $null = Save-WindowDump 'native-notification-activation-target-failed'
        throw 'The current notification centre did not own foreground with a stable Open the application control.'
    }
    $point = Get-Center $target.Button
    Click-At -X $point.X -Y $point.Y
    $activated = Wait-Until -TimeoutMs 20000 -Condition { (Test-Path -LiteralPath $activation) -and (Get-Item -LiteralPath $activation).Length -gt 0 }
    if ($activated) { Copy-Item -LiteralPath $activation -Destination (Join-Path $script:Acc.Results 'notification-aumid-activation.txt') -Force }
    $activationEvidence = @()
    if (-not $activated) {
        $activationEvidence += Save-Screen 'native-notification-activation-failed'
        $activationEvidence += Save-WindowDump 'native-notification-activation-failed'
        foreach ($candidate in @(Get-PopupWindows)) { $activationEvidence += Save-UiaDump $candidate.Handle 'native-notification-activation-failed' }
    }
    Add-Observation 'S24.1' 'native-aumid-activation' $(if ($activated) { 'Pass' } else { 'Fail' }) 'With the original producer stopped and its real Windows history retained, clicking the actual notification must launch it by its registered AUMID and write an independent activation receipt.' $activationEvidence
    } finally {
        if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
        Save-AcceptanceNotificationPlatform 'replacement-after'
        $logPath = Join-Path $probe 'probe-output.txt'
        if (Test-Path -LiteralPath $logPath) {
            Copy-Item -LiteralPath $logPath -Destination (Join-Path $script:Acc.Results 'notification-producer.txt') -Force
        }
        # The producer was deliberately terminated before AUMID activation;
        # its own finally cannot remove the still-visible native Windows toast.
        # Do this after preserving history/activation evidence, never by turning
        # off notifications or dismissing another application's notifications.
        $cleanupReceipt = Join-Path $probe 'acceptance-cleanup.txt'
        Remove-Item -LiteralPath $cleanupReceipt -Force -ErrorAction SilentlyContinue
        $cleanup = Start-Process -FilePath $exe -WorkingDirectory $probe -ArgumentList '--acceptance-cleanup' -PassThru -WindowStyle Hidden
        if (-not $cleanup.WaitForExit(15000) -or $cleanup.ExitCode -ne 0) { throw 'The native notification fixture did not remove its own notification after the activation check.' }
        if (-not (Test-Path -LiteralPath $cleanupReceipt)) { throw 'The native notification fixture did not write its cleanup receipt.' }
        Copy-Item -LiteralPath $cleanupReceipt -Destination (Join-Path $script:Acc.Results 'notification-cleanup.txt') -Force
    }
}
