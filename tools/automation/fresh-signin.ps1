param([Parameter(Mandatory)]$Context)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$install = Join-Path $env:LOCALAPPDATA 'WindowManager-acceptance'
$results = Join-Path $install 'acceptance-results'
$modules = Join-Path $install 'acceptance'
foreach ($name in 'Common','Probes','Extended','Recovery','FreshSignIn') {
    . (Join-Path $modules ($name + '.ps1'))
}
$null = Assert-DisposableVm -Acknowledged
$script:Acc = [pscustomobject]@{
    Install=$install; DataRoot=(Join-Path $env:LOCALAPPDATA 'SubZeroDev\WindowManager')
    Exe=(Join-Path $install 'SubZeroDev.WindowManager.exe'); Results=$results
    Stage=$Context.Step.Id; GateSuffix=''; Records=(New-Object Collections.ArrayList)
    Fixtures=(New-Object Collections.ArrayList)
}
try {
    Invoke-ProbeFreshSignIn $Context.Step.Id
} finally {
    foreach ($folder in $results, (Join-Path $script:Acc.DataRoot 'logs')) {
        if (-not (Test-Path -LiteralPath $folder)) { continue }
        try { Copy-Item -LiteralPath $folder -Destination (Join-Path $Context.OutputPath (Split-Path $folder -Leaf)) -Recurse -Force }
        catch { Write-Warning "Could not copy ${folder}: $($_.Exception.Message)" }
    }
    $script:Acc.Records | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $Context.OutputPath 'fresh-signin-observations.json') -Encoding UTF8
}
. (Join-Path $install 'scenario-suite/summary.ps1')
# Final adjudication happens after every independent VM stage has run. Earlier
# failures remain Fail in the observations and still fail the workflow.
Write-AcceptanceSummary -Results $results -OutputPath $Context.OutputPath -Step $Context.Step.Id -RequireSuccess:($Context.Step.Id -eq 'signin-final')
