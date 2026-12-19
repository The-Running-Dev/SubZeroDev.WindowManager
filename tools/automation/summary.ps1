function Write-AcceptanceSummary {
    param([string]$Results, [string]$OutputPath, [string]$Step, [switch]$RequireSuccess)
    $id = $Step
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
    $summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $OutputPath 'acceptance-summary.json') -Encoding UTF8
    $summary
    # Probe failures are judged once, at the end, so one does not hide the later stages.
    if ($RequireSuccess -and $failed.Count) { throw "$($failed.Count) checks failed: $($failed -join '; ')" }

}
