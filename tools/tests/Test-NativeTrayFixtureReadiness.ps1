$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'acceptance/Tray.ps1')
$script:AccUtf8=New-Object Text.UTF8Encoding($false)
$root=Join-Path ([IO.Path]::GetTempPath()) ('wm-tray-readiness-'+[guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($root) | Out-Null
function Get-Process { param($Name,$ErrorAction) }
function Start-Process {
    param($FilePath,$ArgumentList,[switch]$PassThru,$WindowStyle,$RedirectStandardError)
    $script:fixtureFolder=Split-Path $RedirectStandardError -Parent
    $script:fixture=[pscustomobject]@{Id=123;HasExited=$false;ExitCode=17}
    $script:fixture | Add-Member ScriptMethod WaitForExit { param($Milliseconds) $this.HasExited=$true; return $true }
    return $script:fixture
}
function Wait-Until {
    param($TimeoutMs,$Condition)
    $script:waits.Add($TimeoutMs) | Out-Null
    if ($TimeoutMs -eq 60000) {
        if ($script:mode -eq 'exited') { $script:fixture.HasExited=$true; return (& $Condition) }
        if (& $Condition) { throw 'Fixture cannot be ready before it reports readiness.' }
        if ($script:mode -eq 'timeout') { return $null }
        [IO.File]::WriteAllText((Join-Path $script:fixtureFolder 'events.txt'),"ready`r`n")
        return (& $Condition)
    }
    return (& $Condition)
}
function Find-NativeTrayIcon {
    param($Name)
    $script:iconLookups++
    if (-not (Test-Path -LiteralPath (Join-Path $script:fixtureFolder 'events.txt'))) { throw 'Icon queried before fixture readiness.' }
    return [pscustomobject]@{Name=$Name; X=$(if ($script:iconLookups -gt 1) { 100 } else { 20 })}
}
function Save-Screen { param($Name) $script:screenSaved=$true; return 'screen.png' }
function Add-Observation { if ($script:mode -ne 'reflow') { throw 'stop-after-native-add' } }
function Get-Center { param($Item) [pscustomobject]@{X=$Item.X;Y=5} }
function Click-At {
    param($X,$Y,[switch]$Right)
    if ($Right) {
        if ($X -ne 100) { throw 'Reused coordinates hit the neighbouring icon after panel reflow.' }
        $script:rightClicked=$true
    } elseif ($X -eq 150) { throw 'reflow-complete' }
    else {
        if ($script:screenSaved -and $X -ne 100) { throw 'Left click reused a pre-screenshot rectangle after panel reflow.' }
        [IO.File]::AppendAllText((Join-Path $script:fixtureFolder 'events.txt'),"click-Left`r`n")
    }
}
function Find-NativeTrayMenuEntry { param($ProcessId) [pscustomobject]@{X=150} }
try {
    foreach ($script:mode in @('delayed','timeout','exited','reflow')) {
        $script:Acc=@{Results=$root;Fixtures=(New-Object Collections.ArrayList)}
        $script:waits=New-Object Collections.ArrayList
        $script:iconLookups=0; $script:rightClicked=$false; $script:screenSaved=$false
        $failure=''
        try { Invoke-ProbeNativeTray } catch { $failure=$_.Exception.Message }
        switch ($script:mode) {
            'reflow' {
                if ($failure -ne 'reflow-complete' -or -not $script:rightClicked -or $script:iconLookups -lt 3) {
                    throw "Each physical click must resolve the current icon position: $failure"
                }
            }
            'delayed' {
                if ($failure -ne 'stop-after-native-add' -or ($script:waits -join ',') -ne '60000,15000' -or $script:iconLookups -ne 1) {
                    throw "Cold fixture startup must finish before the unchanged icon deadline: $failure; waits=$($script:waits -join ',')."
                }
            }
            'timeout' {
                if ($failure -notlike '*tray fixture did not become ready*' -or $script:iconLookups) { throw "Fixture timeout must not be reported as a product icon failure: $failure" }
            }
            'exited' {
                if ($failure -notlike '*tray fixture exited*17*' -or $script:iconLookups) { throw "An exited fixture must fail before icon checks: $failure" }
            }
        }
    }
} finally {
    if ([IO.Path]::GetFullPath($root).StartsWith([IO.Path]::GetFullPath([IO.Path]::GetTempPath()),[StringComparison]::OrdinalIgnoreCase)) {
        Remove-Item -LiteralPath $root -Recurse -Force
    }
}
Write-Host 'PASS: Native tray startup readiness precedes the product deadline; fixture timeout and exit remain failures.'
