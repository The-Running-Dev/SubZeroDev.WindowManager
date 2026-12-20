$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$entry=Join-Path (Split-Path -Parent $PSScriptRoot) 'automation/Trace-GuestNotifications.ps1'
$scratch=Join-Path ([IO.Path]::GetTempPath()) ('wm-cpu-check-'+[guid]::NewGuid().ToString('N'))
$guest=Join-Path $scratch 'guest'
$tools=Join-Path $scratch 'tools'
$output=Join-Path $scratch 'output'
$install=Join-Path $scratch 'WindowManager-acceptance/acceptance'
$null=[IO.Directory]::CreateDirectory($install)
$null=[IO.Directory]::CreateDirectory($guest)
foreach ($module in 'Common','Probes','Extended','Recovery','FreshSignIn') { [IO.File]::WriteAllText((Join-Path $install ($module+'.ps1')), '') }
$credential=[pscredential]::new('fixture',(ConvertTo-SecureString 'mock-only' -AsPlainText -Force))
$state=[pscustomobject]@{ Collector=$null; Report=$null; Removed=$false; Started=[Collections.Generic.List[string]]::new(); Unregistered=[Collections.Generic.List[string]]::new() }
function Get-VM { param($Name) [pscustomobject]@{State='Running'} }
function New-PSSession { param($VMName,$Credential) 'fixture' }
function Remove-PSSession { param($Session) $state.Removed=$true }
function Invoke-WebRequest { param($Uri,$OutFile) if ($Uri -notlike '*/v4.0.2/PerfView.exe') { throw 'Unexpected profiler dependency.' }; [IO.File]::WriteAllText($OutFile,'fixture') }
function Copy-Item {
    param($LiteralPath,$Destination,$ToSession,$FromSession,[switch]$Recurse,$ErrorAction)
    Microsoft.PowerShell.Management\Copy-Item -LiteralPath $LiteralPath -Destination $Destination -Recurse:$Recurse -ErrorAction Stop
}
function New-ScheduledTaskAction { param($Execute,$Argument) [pscustomobject]@{Execute=$Execute;Argument=$Argument} }
function New-ScheduledTaskPrincipal { param($UserId,$LogonType,$RunLevel) [pscustomobject]@{UserId=$UserId;RunLevel=$RunLevel} }
function New-ScheduledTaskSettingsSet { param($ExecutionTimeLimit) @{} }
function Register-ScheduledTask {
    param($TaskName,$Action,$Principal,$Settings)
    if ($TaskName -like '*-kernel') {
        if ($Principal.UserId -ne 'SYSTEM' -or $Principal.RunLevel -ne 'Highest') { throw 'Kernel collection needs elevation.' }
        $state.Collector=$Action
    }
}
function Start-ScheduledTask {
    param($TaskName)
    $state.Started.Add($TaskName)
    if ($TaskName -like '*-kernel') { [IO.File]::WriteAllText((Join-Path $guest 'notifications.etl.zip'),'fixture'); return }
    # Execute the generated standard-user entry point with real source and
    # deterministic idle processes. Any EventPipe launch fails this test.
    & ([scriptblock]::Create([IO.File]::ReadAllText((Join-Path $guest 'profile.ps1')))) -Folder $guest
}
function Get-ScheduledTask { param($TaskName) [pscustomobject]@{State='Ready'} }
function Get-ScheduledTaskInfo { param($TaskName) [pscustomobject]@{LastTaskResult=0} }
function Stop-ScheduledTask { param($TaskName,$ErrorAction) }
function Unregister-ScheduledTask { param($TaskName,[switch]$Confirm,$ErrorAction) $state.Unregistered.Add($TaskName) }
function Invoke-Command {
    param($Session,[object[]]$ArgumentList,$ScriptBlock)
    if ($ArgumentList[0] -eq 'fixture-user') { return $guest }
    & $ScriptBlock @ArgumentList
}
function Start-Transcript { param($Path,[switch]$Force) }
function Assert-DisposableVm { param([switch]$Acknowledged) }
function Stop-WindowManager { }
function Test-ExplorerShell { $true }
function Start-RecoveryGuardian { 'fixture-guardian' }
function Start-Sleep { param($Seconds) }
function Get-Process {
    param($Name,$ErrorAction)
    if ($Name -eq 'explorer') { return }
    $worker=[pscustomobject]@{Id=42;TotalProcessorTime=[TimeSpan]::Zero}
    $worker | Add-Member ScriptMethod Refresh { }
    $worker
}
function Start-Process {
    param($FilePath,$ArgumentList,[switch]$PassThru,$WindowStyle)
    if ($ArgumentList -notlike '*UserCommand SaveCPUStacksAsCsv*') { throw 'Kernel profiling launched an EventPipe collector.' }
    $state.Report=$ArgumentList
    $report=[pscustomobject]@{ExitCode=0}
    $report | Add-Member ScriptMethod WaitForExit { param($Milliseconds) $true }
    $report
}
$originalLocal=$env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA=$scratch
    & $entry -VMName fixture -Credential $credential -StandardUser fixture-user -TraceToolDirectory $tools -OutputDirectory $output -KernelCpu
    if (-not $state.Removed -or $state.Started.Count -ne 2 -or $state.Unregistered.Count -ne 2) { throw 'Profiler tasks/session were not cleaned up.' }
    if ($state.Collector.Argument -notlike '*MaxCollectSec:210*' -or $state.Collector.Argument -notlike '*NoGui*') { throw 'Kernel collection was not bounded/headless.' }
    if ($state.Report -notlike '*SubZeroDev.WindowManager.Plugins.Notifications*GreatestMSec*') { throw 'Report did not select production notification CPU stacks.' }
    $samples=Get-Content (Join-Path $output 'cpu.json') -Raw | ConvertFrom-Json
    if (@($samples).Count -ne 14) { throw 'Actual standard-user entry point did not collect every CPU sample.' }
    Write-Host 'Kernel CPU profiler entry point checks passed.'
} finally { $env:LOCALAPPDATA=$originalLocal }
