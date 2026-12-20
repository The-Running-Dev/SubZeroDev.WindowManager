param([Parameter(Mandatory)]$Context)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$install=Join-Path $env:LOCALAPPDATA 'WindowManager-acceptance'
foreach ($name in 'Common','Probes','Extended','Recovery','FreshSignIn','Power') { . (Join-Path $install "acceptance/$name.ps1") }
$null=Assert-DisposableVm -Acknowledged
$script:Acc=[pscustomobject]@{
    Install=$install; DataRoot=(Join-Path $env:LOCALAPPDATA 'SubZeroDev/WindowManager')
    Exe=(Join-Path $install 'SubZeroDev.WindowManager.exe'); Results=(Join-Path $install 'acceptance-results')
    Stage=$Context.Step.Id; GateSuffix=''; Records=(New-Object Collections.ArrayList); Fixtures=(New-Object Collections.ArrayList)
}
try {
    if ($Context.Step.Id -eq 'power-final') {
        if (-not (Test-ExplorerShell) -or @(Get-HostProcessIds).Count -or [string](Get-ShellRegistration) -like '*SubZeroDev.WindowManager*') { throw 'Power checks did not return to the Explorer baseline.' }
        Add-Observation 'S21.6' 'power-final-explorer' Pass 'Final reboot restored Explorer; no replacement host or registration remains.'
    } elseif ($Context.Step.Id -eq 'power-lock') { Invoke-ProbePowerLock $Context }
    else { Invoke-ProbePower $Context }
} catch {
    Add-Observation 'S21.6' $Context.Step.Id Fail $_.Exception.ToString()
    throw
} finally {
    foreach ($folder in $script:Acc.Results,(Join-Path $script:Acc.DataRoot 'logs')) {
        if (Test-Path -LiteralPath $folder) { Copy-Item -LiteralPath $folder -Destination (Join-Path $Context.OutputPath (Split-Path $folder -Leaf)) -Recurse -Force }
    }
}
. (Join-Path $install 'scenario-suite/summary.ps1')
Write-AcceptanceSummary -Results $script:Acc.Results -OutputPath $Context.OutputPath -Step $Context.Step.Id -RequireSuccess:($Context.Step.Id -eq 'power-final')
