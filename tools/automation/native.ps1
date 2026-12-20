param([Parameter(Mandatory)]$Context)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$install=Join-Path $env:LOCALAPPDATA 'WindowManager-acceptance'
foreach ($name in 'Common','Probes','Extended','Recovery','FreshSignIn','Notifications','Tray') {
    . (Join-Path $install "acceptance/$name.ps1")
}
$null=Assert-DisposableVm -Acknowledged
$null=Initialize-Acceptance -Install $install -Results (Join-Path $install 'acceptance-results') -Stage 'native-focused'
function Invoke-NativeCheck([string]$Gate,[scriptblock]$Body) {
    try { & $Body }
    catch { Add-Observation $Gate 'probe-error' Fail $_.Exception.ToString() }
    finally { Close-OpenPopups; Stop-Fixtures }
}
try {
    if (-not (Test-ExplorerShell) -or @(Get-HostProcessIds).Count) { throw 'Focused native checks require the clean Explorer checkpoint.' }
    Invoke-ProbeNotificationSetup
    Set-AcceptanceDesktopLayout
    $env:SUBZERODEV_WM_TASKBAR_TRACE=Join-Path $script:Acc.Results 'native-focused-taskbar.jsonl'
    $null=Start-RecoveryGuardian
    Invoke-NativeCheck 'S19' { Invoke-ProbeNativeTray }
    Invoke-NativeCheck 'S22' { Invoke-ProbeNativeIndicatorSettings }
    Invoke-NativeCheck 'S24.8' { Invoke-ProbeIdleCpu }
} catch {
    Add-Observation 'VM' 'native-focused-setup' Fail $_.Exception.ToString()
    throw
} finally {
    try {
        Invoke-SignInRegistration off
        Stop-WindowManager
        Restore-AcceptanceDesktopLayout
        if (-not (Test-ExplorerShell)) { Start-Process explorer.exe | Out-Null }
        if (-not (Wait-Until -TimeoutMs 30000 -Condition { Test-ExplorerShell })) { throw 'Focused native cleanup did not restore Explorer.' }
    } finally {
        foreach ($folder in $script:Acc.Results,(Join-Path $script:Acc.DataRoot 'logs')) {
            if (Test-Path -LiteralPath $folder) { Copy-Item -LiteralPath $folder -Destination (Join-Path $Context.OutputPath (Split-Path $folder -Leaf)) -Recurse -Force }
        }
    }
}
. (Join-Path $install 'scenario-suite/summary.ps1')
# Keep every failure visible while allowing independent session tests to run.
# power-final is the strict aggregate gate for this scenario.
Write-AcceptanceSummary -Results $script:Acc.Results -OutputPath $Context.OutputPath -Step $Context.Step.Id
