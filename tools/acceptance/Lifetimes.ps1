# An ordinary SDK plugin observes the production host.windows feed. Native HWNDs
# come from a separate process, never from the product's synthetic test hook.
function Read-LifetimeSnapshot {
    param([string]$Path, [long]$First, [long]$Second, [int]$ProcessId, [int]$ObserverPid = 0)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $lines = @(Read-SharedLines $Path)
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
        try { $value = $lines[$i] | ConvertFrom-Json } catch { continue }
        if ($value.Stale -or -not $value.ObserverPid -or ($ObserverPid -and $value.ObserverPid -ne $ObserverPid)) { return $null }
        $windows = @($value.Windows)
        if ($windows.Count -ne 2) { return $null }
        $a = @($windows | Where-Object { $_.Hwnd -eq $First -and $_.ProcessId -eq $ProcessId -and $_.WindowKey })
        $b = @($windows | Where-Object { $_.Hwnd -eq $Second -and $_.ProcessId -eq $ProcessId -and $_.WindowKey })
        if ($a.Count -eq 1 -and $b.Count -eq 1 -and $a[0].WindowKey -ne $b[0].WindowKey) {
            return [pscustomobject]@{ ObserverPid = $value.ObserverPid; FirstKey = $a[0].WindowKey; SecondKey = $b[0].WindowKey; Revision = $value.Revision }
        }
        return $null
    }
    return $null
}

function Invoke-ProbeWindowLifetimes {
    $source = Join-Path $script:Acc.Install 'notification-fixture\probe\window-lifetimes'
    $plugin = Join-Path $script:Acc.DataRoot 'plugins\acceptance.window-lifetimes'
    $data = Join-Path $script:Acc.DataRoot 'plugin-data\acceptance.window-lifetimes'
    $feed = Join-Path $data 'windows.jsonl'
    $layoutPath = Join-Path $script:Acc.DataRoot 'layouts\subzerodev.default.json'
    $statePath = Join-Path $script:Acc.Results 'window-lifetimes-state.json'
    $control = Join-Path $script:Acc.Results 'window-lifetimes-control.txt'
    if (Test-Path -LiteralPath $plugin) { throw 'Refusing to overwrite an existing acceptance.window-lifetimes plugin.' }
    if (Test-Path -LiteralPath $data) { throw 'Refusing to overwrite existing window-lifetime observer data.' }
    if (-not (Test-Path -LiteralPath (Join-Path $source 'WindowLifetimeProbe.exe'))) { throw 'The native window-lifetime fixture is missing.' }
    $original = [IO.File]::ReadAllBytes($layoutPath)
    $settingsPath = Join-Path $script:Acc.DataRoot 'settings.json'
    $settingsExisted = Test-Path -LiteralPath $settingsPath
    $originalSettings = if ($settingsExisted) { [IO.File]::ReadAllBytes($settingsPath) } else { $null }
    $settings = if ($settingsExisted) { Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json } else { [pscustomobject]@{ schemaVersion = 1 } }
    if (-not $settings.PSObject.Properties['plugins']) { $settings | Add-Member plugins ([pscustomobject]@{}) }
    # User-installed plugins default to disabled. This real SDK observer needs
    # explicit fixture consent; production enablement policy remains unchanged.
    $settings.plugins | Add-Member -NotePropertyName 'acceptance.window-lifetimes' -NotePropertyValue ([pscustomobject]@{ enabled = $true }) -Force
    $layout = [Text.Encoding]::UTF8.GetString($original) | ConvertFrom-Json
    $layout.panels[0].zones.end = @($layout.panels[0].zones.end) + @([pscustomobject]@{
        id = [guid]::NewGuid().ToString(); plugin = 'acceptance.window-lifetimes'; contribution = 'status'
    })
    $process = $null
    try {
        [IO.Directory]::CreateDirectory($plugin) | Out-Null
        Get-ChildItem -LiteralPath $source -Force | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $plugin -Recurse -Force }
        [IO.File]::WriteAllText($layoutPath, ($layout | ConvertTo-Json -Depth 30), $script:AccUtf8)
        [IO.File]::WriteAllText($settingsPath, ($settings | ConvertTo-Json -Depth 30), $script:AccUtf8)
        Restart-AcceptanceShell
        $hostIds = @(Get-HostProcessIds)
        if ($hostIds.Count -ne 1) { throw 'Expected exactly one host before the window-lifetime test.' }
        $exe = Join-Path $plugin 'WindowLifetimeProbe.exe'
        $arguments = '--windows "' + $statePath + '" "' + $control + '"'
        $process = Start-Process -FilePath $exe -WorkingDirectory $plugin -ArgumentList $arguments -PassThru
        [void]$script:Acc.Fixtures.Add($process)
        $state = Wait-Until -TimeoutMs 15000 -Condition {
            if (Test-Path -LiteralPath $statePath) { Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json }
        }
        if (-not $state -or $state.phase -ne 'initial' -or $state.pid -ne $process.Id) { throw 'Native fixture did not publish its actual initial HWNDs.' }
        $before = Wait-Until -TimeoutMs 15000 -Condition {
            Read-LifetimeSnapshot $feed $state.first $state.second $state.pid
        }
        if (-not $before) { throw 'The native two-window feed did not contain distinct keys.' }
        Add-Observation 'S25.1' 'native-two-windows-distinct-keys' Pass 'Two real top-level HWNDs from one process have different production WindowKeys.' @($statePath)
        Stop-Process -Id $before.ObserverPid -Force
        $after = Wait-Until -TimeoutMs 30000 -Condition {
            $candidate = Read-LifetimeSnapshot $feed $state.first $state.second $state.pid
            if ($candidate -and $candidate.ObserverPid -ne $before.ObserverPid) { $candidate }
        }
        $sameHost = (@(Get-HostProcessIds) -join ',') -eq ($hostIds -join ',')
        $stable = $after -and $sameHost -and $after.FirstKey -eq $before.FirstKey -and $after.SecondKey -eq $before.SecondKey
        Add-Observation 'S25.7' 'native-worker-restart-keeps-window-keys' $(if ($stable) { 'Pass' } else { 'Fail' }) 'Killing only the observer worker must replace its PID without changing the host PID or either native window key.'
        if (-not $stable) { throw 'Window identities or the host changed across the worker restart.' }
        [IO.File]::WriteAllText($control, 'reuse', $script:AccUtf8)
        $reused = Wait-Until -TimeoutMs 195000 -PollMs 500 -Condition {
            $value = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
            if ($value.phase -ne 'initial') { $value }
        }
        if (-not $reused -or $reused.phase -ne 'reused' -or $reused.first -ne $state.first) {
            Add-Observation 'S25.9' 'native-hwnd-reuse-new-key' Inconclusive 'Windows did not reuse the original full HWND within the bounded native allocation search; this software gate remains open.' @($statePath)
            return
        }
        $fresh = Wait-Until -TimeoutMs 15000 -Condition {
            $candidate = Read-LifetimeSnapshot $feed $reused.first $reused.second $reused.pid $after.ObserverPid
            if ($candidate -and $candidate.FirstKey -ne $before.FirstKey) { $candidate }
        }
        Start-Sleep -Milliseconds 1500
        $settled = Read-LifetimeSnapshot $feed $reused.first $reused.second $reused.pid $after.ObserverPid
        $valid = $fresh -and $settled -and $settled.FirstKey -eq $fresh.FirstKey -and $settled.SecondKey -eq $before.SecondKey -and ((@(Get-HostProcessIds) -join ',') -eq ($hostIds -join ','))
        Add-Observation 'S25.9' 'native-hwnd-reuse-new-key' $(if ($valid) { 'Pass' } else { 'Fail' }) 'Windows reused the exact native HWND; its new lifetime must get a new key and survive delayed destroy events while the untouched window retains its key.' @($statePath)
    } finally {
        [IO.File]::WriteAllText($control, 'stop', $script:AccUtf8)
        if ($process -and -not $process.WaitForExit(5000)) { Stop-Process -Id $process.Id -Force }
        Stop-WindowManager -PreserveShellRuntime
        if (Test-Path -LiteralPath $feed) { Copy-Item -LiteralPath $feed -Destination (Join-Path $script:Acc.Results 'window-lifetimes-feed.jsonl') -Force }
        [IO.File]::WriteAllBytes($layoutPath, $original)
        if ($settingsExisted) { [IO.File]::WriteAllBytes($settingsPath, $originalSettings) }
        else { Remove-Item -LiteralPath $settingsPath -Force -ErrorAction SilentlyContinue }
        # Both exact paths were verified absent before this fixture created them.
        foreach ($owned in @($plugin, $data)) {
            $resolved = [IO.Path]::GetFullPath($owned)
            $root = [IO.Path]::GetFullPath($script:Acc.DataRoot).TrimEnd('\') + '\'
            if (-not $resolved.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { throw 'Fixture cleanup escaped its data root.' }
            if (Test-Path -LiteralPath $resolved) { Remove-Item -LiteralPath $resolved -Recurse -Force }
        }
        Restart-AcceptanceShell
    }
}
