param([Parameter(Mandatory)]$Context)

# One hook for the three WindowManager steps. The runner restarts and signs the guest in
# between them, so the acceptance script never signs out and no password reaches the guest.
$ErrorActionPreference = 'Stop'
$install = Join-Path $env:LOCALAPPDATA 'WindowManager-acceptance'
$results = Join-Path $install 'acceptance-results'
$id = $Context.Step.Id

function Invoke-Script([string]$name, [string]$file, [string]$arguments) {
    $log = Join-Path $Context.OutputPath "$name.log"
    # Not Start-Process -Wait: that also waits for Explorer and the app, which outlive the script.
    $process = Start-Process -FilePath 'powershell.exe' -NoNewWindow -PassThru `
        -ArgumentList "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$file`" $arguments" `
        -RedirectStandardOutput $log -RedirectStandardError (Join-Path $Context.OutputPath "$name.stderr.log")
    $null = $process.Handle
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) { throw "$name exited with $($process.ExitCode). See $name.stderr.log in the step evidence." }
}

function Assert-Phase([string]$expected) {
    $state = Get-Content -LiteralPath (Join-Path $results 'auto-state.json') -Raw | ConvertFrom-Json
    if ($state.phase -ne $expected) { throw "The acceptance run is in phase '$($state.phase)', expected '$expected'." }
}

$auto = Join-Path $install 'Invoke-AcceptanceAuto.ps1'
# Passed explicitly: the pinned script cannot default it under Windows PowerShell's -File.
$target = "-InstallDirectory `"$install`""
try {
    switch ($id) {
        'coexistence' {
            $bootstrap = Join-Path $Context.PackagesDirectory 'bootstrap\Start-AcceptanceVM.ps1'
            $bundle = Join-Path $Context.PackagesDirectory 'bundle\bundle.zip'
            Invoke-Script 'install' $bootstrap "-BundlePath `"$bundle`" -InstallDirectory `"$install`" -NoLaunch"
            $suite = Join-Path $install 'scenario-suite'
            Expand-Archive -LiteralPath (Join-Path $Context.PackagesDirectory 'suite\suite.zip') -DestinationPath $suite -Force
            if (-not (Test-Path -LiteralPath (Join-Path $suite 'Invoke-AcceptanceAuto.ps1') -PathType Leaf)) {
                throw 'The scenario acceptance suite is missing; refusing to run an older bundled suite.'
            }
            Copy-Item -LiteralPath (Join-Path $suite 'Invoke-AcceptanceAuto.ps1') -Destination $auto -Force
            Get-ChildItem -LiteralPath (Join-Path $suite 'acceptance') -File -Filter '*.ps1' | ForEach-Object {
                Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $install 'acceptance') -Force
            }
            # -SnapshotTaken: the runner restored this disposable VM from its checkpoint.
            Invoke-Script $id $auto "-ConfirmDisposableVm -IncludeReplacement -SnapshotTaken -ExternalSignIn $target"
            Assert-Phase 'replacement-run'
        }
        'replacement' {
            Invoke-Script $id $auto "-Resume -ConfirmDisposableVm $target"
            Assert-Phase 'restore-check'
        }
        'restored' {
            Invoke-Script $id $auto "-Resume -ConfirmDisposableVm $target"
            Assert-Phase 'done'
        }
        default { throw "Unknown step '$id'." }
    }
}
finally {
    foreach ($folder in $results, (Join-Path $env:LOCALAPPDATA 'SubZeroDev\WindowManager\logs')) {
        if (-not (Test-Path -LiteralPath $folder)) { continue }
        try { Copy-Item -LiteralPath $folder -Destination (Join-Path $Context.OutputPath (Split-Path $folder -Leaf)) -Recurse -Force }
        catch { Write-Warning "Could not copy ${folder}: $($_.Exception.Message)" }
    }
}

$records = @(Import-Csv -LiteralPath (Join-Path $results 'auto-observations.csv'))
if (-not $records.Count -or @($records | Where-Object { -not $_.gate -or -not $_.check -or $_.verdict -notin 'Pass','Fail','Inconclusive','Skipped' }).Count) {
    throw 'Acceptance observations are empty or malformed; no acceptance verdict can be reported.'
}
$failed = @($records | Where-Object verdict -eq 'Fail' | ForEach-Object { "$($_.gate): $($_.check)" })
$pending = @($records | Where-Object verdict -eq 'Inconclusive' | ForEach-Object { "$($_.gate): $($_.check)" })
$summary = [pscustomobject]@{
    Step = $id
    AcceptanceStatus = if ($failed.Count) { 'Failed' } elseif ($pending.Count) { 'NeedsManualReview' } else { 'AutomatedChecksPassed' }
    Verdicts = (($records | Group-Object verdict | ForEach-Object { '{0} {1}' -f $_.Count, $_.Name }) -join ', ')
    Failed = $failed
    Inconclusive = $pending
}
$summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $Context.OutputPath 'acceptance-summary.json') -Encoding UTF8
$summary
# Probe failures are judged once, at the end, so one does not hide the later stages.
if ($id -eq 'restored' -and $failed.Count) { throw "$($failed.Count) checks failed: $($failed -join '; ')" }
