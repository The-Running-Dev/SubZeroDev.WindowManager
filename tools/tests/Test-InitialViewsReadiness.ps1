# Pure regression: load only the readiness function; never inspect a desktop.
& {
    $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $modules 'Extended.ps1'), [ref]$null, [ref]$null)
    $function = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Wait-AcceptanceInitialViews' }, $true)
    Invoke-Expression $function.Extent.Text
    $script:HostStart = [DateTimeOffset]::Parse('2026-12-21T03:04:34Z')
    function Get-HostProcessIds { 2096 }
    function Get-Process {
        param($Id)
        if ($script:ReadinessCase -eq 'exited') { return }
        [pscustomobject]@{ Id=$Id; StartTime=$script:HostStart.LocalDateTime }
    }
    function Get-HostLogLines {
        $processId = if ($script:ReadinessCase -eq 'other-host') { 1392 } else { 2096 }
        $time = if ($script:ReadinessCase -eq 'reused-pid') { $script:HostStart.AddMinutes(-7) } else { $script:HostStart.AddSeconds(12) }
        [pscustomobject]@{ Message="InitialViewsReady pid=$processId count=13 utcMs=$($time.ToUnixTimeMilliseconds())." }
    }
    function Wait-Until { param($TimeoutMs,$PollMs,$Condition) & $Condition }
    foreach ($case in 'reused-pid','other-host','exited','current-host') {
        $script:ReadinessCase = $case
        $ready = Wait-AcceptanceInitialViews -TimeoutMs 1
        Assert-Equal ([bool]$ready) ($case -eq 'current-host') "initial views readiness: $case"
    }
}
Pass 'initial views readiness rejects stale records for a reused PID, another host and an exited host.'
