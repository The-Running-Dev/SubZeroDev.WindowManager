$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$tools=Split-Path $PSScriptRoot -Parent
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('wm-focused-check-'+[guid]::NewGuid().ToString('N'))
$install=Join-Path $scratch 'WindowManager-acceptance'
$modules=Join-Path $install 'acceptance'
$output=Join-Path $scratch 'evidence'
foreach ($path in $modules,$output,(Join-Path $install 'scenario-suite')) { [IO.Directory]::CreateDirectory($path) | Out-Null }
$state=[pscustomobject]@{HostPresent=$false;Calls=[Collections.Generic.List[string]]::new()}
$common=@'
function Assert-DisposableVm { param([switch]$Acknowledged) }
function Initialize-Acceptance {
    param($Install,$Results,$Stage)
    [IO.Directory]::CreateDirectory($Results) | Out-Null
    $script:Acc=[pscustomobject]@{Install=$Install;Results=$Results;DataRoot=$Install}
}
function Get-HostProcessIds { if ($state.HostPresent) { [uint32]77 } }
function Get-TopWindows { param($ProcessId,[switch]$IncludeHidden) if ($state.HostPresent) { [pscustomobject]@{Handle=77;Title='SubZeroDev.WindowManager panel 1'} } }
function Find-UiaItem { param($Handle,$NameLike) if ($Handle -eq 77 -and $NameLike -eq 'fixture-tray') { [pscustomobject]@{Name='fixture-tray'} } }
function Wait-Until { param($TimeoutMs,$Condition) & $Condition }
function Add-Observation {
    param($Gate,$Check,$Verdict,$Detail)
    [pscustomobject]@{gate=$Gate;check=$Check;verdict=$Verdict;detail=$Detail} | Export-Csv -LiteralPath (Join-Path $script:Acc.Results 'auto-observations.csv') -NoTypeInformation -Append
}
function Stop-Fixtures { $state.Calls.Add('fixtures') }
function Stop-WindowManager { $state.HostPresent=$false; $state.Calls.Add('stop') }
'@
[IO.File]::WriteAllText((Join-Path $modules 'Common.ps1'),$common)
Copy-Item -LiteralPath (Join-Path $tools 'acceptance/Probes.ps1') -Destination $modules
Copy-Item -LiteralPath (Join-Path $tools 'acceptance/Tray.ps1') -Destination $modules
@'
function Invoke-ProbeNativeTray {
    if (-not (Find-NativeTrayIcon 'fixture-tray')) { throw 'Real tray lookup did not enumerate the one host.' }
    $state.Calls.Add('tray')
    Add-Observation S19 native-tray Pass 'fixture desktop observation'
}
function Invoke-ProbeNativeIndicatorSettings { $state.Calls.Add('settings'); throw 'deliberate Settings failure' }
'@ | Add-Content -LiteralPath (Join-Path $modules 'Tray.ps1')
@'
function Invoke-ProbeIdleCpu { $state.Calls.Add('cpu'); Add-Observation S24.8 idle Pass 'fixture CPU observation' }
'@ | Set-Content -LiteralPath (Join-Path $modules 'Extended.ps1')
@'
function Test-ExplorerShell { -not $state.HostPresent }
function Start-RecoveryGuardian { $state.HostPresent=$true }
'@ | Set-Content -LiteralPath (Join-Path $modules 'Recovery.ps1')
@'
function Set-AcceptanceDesktopLayout { }
function Restore-AcceptanceDesktopLayout { $state.Calls.Add('layout') }
function Invoke-SignInRegistration { param($Mode) $state.Calls.Add('registration-'+$Mode) }
'@ | Set-Content -LiteralPath (Join-Path $modules 'FreshSignIn.ps1')
'function Invoke-ProbeNotificationSetup { }' | Set-Content -LiteralPath (Join-Path $modules 'Notifications.ps1')
Copy-Item -LiteralPath (Join-Path $tools 'automation/summary.ps1') -Destination (Join-Path $install 'scenario-suite')
$savedLocal=$env:LOCALAPPDATA
$savedTrace=$env:SUBZERODEV_WM_TASKBAR_TRACE
try {
    $env:LOCALAPPDATA=$scratch
    $context=[pscustomobject]@{OutputPath=$output;Step=[pscustomobject]@{Id='native-run'}}
    & (Join-Path $tools 'automation/native.ps1') -Context $context | Out-Null
    if (($state.Calls | Where-Object { $_ -in 'tray','settings','cpu' }) -join ',' -ne 'tray,settings,cpu') { throw 'A probe failure hid the later native checks.' }
    if ($state.HostPresent -or 'registration-off' -notin $state.Calls -or 'layout' -notin $state.Calls) { throw 'Focused native cleanup did not restore the desktop.' }
    $summary=Get-Content (Join-Path $output 'acceptance-summary.json') -Raw | ConvertFrom-Json
    if ($summary.AcceptanceStatus -ne 'Failed' -or @($summary.Failed).Count -ne 1 -or $summary.Failed[0] -ne 'S22: probe-error') { throw 'The deliberate failure did not survive the summary.' }
    if (-not (Test-Path -LiteralPath (Join-Path $output 'acceptance-results/auto-observations.csv'))) { throw 'Native evidence was not copied.' }
    Write-Host 'Focused native entry point, real tray lookup, failure isolation and cleanup checks passed.'
} finally {
    $env:LOCALAPPDATA=$savedLocal
    $env:SUBZERODEV_WM_TASKBAR_TRACE=$savedTrace
}
