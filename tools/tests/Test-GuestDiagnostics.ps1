$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$entry = Join-Path (Split-Path -Parent $PSScriptRoot) 'automation/Read-GuestDiagnostics.ps1'
$output = Join-Path ([IO.Path]::GetTempPath()) ('wm-diagnostics-' + [guid]::NewGuid().ToString('N') + '.json')
$credential = [pscredential]::new('fixture', (ConvertTo-SecureString 'mock-only' -AsPlainText -Force))
$diagnosticState=[pscustomobject]@{ VM='Running'; Connected=$false; Removed=$false; FailRead=$false }
function Get-VM { param($Name) if ($Name -ne 'fixture') { throw 'Wrong VM.' }; [pscustomobject]@{ State=$diagnosticState.VM } }
function New-PSSession { param($VMName,$Credential) $diagnosticState.Connected=$true; 'fixture-session' }
function Remove-PSSession { param($Session) $diagnosticState.Removed=$true }
function Invoke-Command { param($Session,$ScriptBlock) if ($diagnosticState.FailRead) { throw 'read failed' }; [pscustomobject]@{ services=@(); faults=@(); utc='fixture' } }
try {
    $diagnosticState.VM='Running'; $diagnosticState.Connected=$false; $diagnosticState.Removed=$false; $diagnosticState.FailRead=$false
    & $entry -VMName fixture -Credential $credential -OutputPath $output
    if (-not $diagnosticState.Connected -or -not $diagnosticState.Removed -or (Get-Content $output -Raw | ConvertFrom-Json).utc -ne 'fixture') { throw 'Diagnostic entry point did not collect and close.' }
    $diagnosticState.Removed=$false; $diagnosticState.FailRead=$true
    $fault=try { & $entry -VMName fixture -Credential $credential -OutputPath $output; $null } catch { $_.Exception.Message }
    if ($fault -ne 'read failed' -or -not $diagnosticState.Removed) { throw 'Read failure lost its error or session cleanup.' }
    $diagnosticState.VM='Off'; $diagnosticState.Connected=$false
    $fault=try { & $entry -VMName fixture -Credential $credential -OutputPath $output; $null } catch { $_.Exception.Message }
    if ($fault -ne 'The diagnostic VM must already be running.' -or $diagnosticState.Connected) { throw 'Diagnostics connected to a stopped fixture.' }
} finally { if (Test-Path -LiteralPath $output) { Remove-Item -LiteralPath $output } }
Write-Host 'Read-only guest diagnostic entry point checks passed.'
