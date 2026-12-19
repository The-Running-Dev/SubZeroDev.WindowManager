$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$entry = Join-Path (Split-Path -Parent $PSScriptRoot) 'automation/Read-GuestDiagnostics.ps1'
$output = Join-Path ([IO.Path]::GetTempPath()) ('wm-diagnostics-' + [guid]::NewGuid().ToString('N') + '.json')
$credential = [pscredential]::new('fixture', (ConvertTo-SecureString 'mock-only' -AsPlainText -Force))
function Get-VM { param($Name) if ($Name -ne 'fixture') { throw 'Wrong VM.' }; [pscustomobject]@{ State=$script:vmState } }
function New-PSSession { param($VMName,$Credential) $script:connected=$true; 'fixture-session' }
function Remove-PSSession { param($Session) $script:removed=$true }
function Invoke-Command { param($Session,$ScriptBlock) if ($script:failRead) { throw 'read failed' }; [pscustomobject]@{ services=@(); faults=@(); utc='fixture' } }
try {
    $script:vmState='Running'; $script:connected=$false; $script:removed=$false; $script:failRead=$false
    & $entry -VMName fixture -Credential $credential -OutputPath $output
    if (-not $script:connected -or -not $script:removed -or (Get-Content $output -Raw | ConvertFrom-Json).utc -ne 'fixture') { throw 'Diagnostic entry point did not collect and close.' }
    $script:removed=$false; $script:failRead=$true
    $fault=try { & $entry -VMName fixture -Credential $credential -OutputPath $output; $null } catch { $_.Exception.Message }
    if ($fault -ne 'read failed' -or -not $script:removed) { throw 'Read failure lost its error or session cleanup.' }
    $script:vmState='Off'; $script:connected=$false
    $fault=try { & $entry -VMName fixture -Credential $credential -OutputPath $output; $null } catch { $_.Exception.Message }
    if ($fault -ne 'The diagnostic VM must already be running.' -or $script:connected) { throw 'Diagnostics connected to a stopped fixture.' }
} finally { if (Test-Path -LiteralPath $output) { Remove-Item -LiteralPath $output } }
Write-Host 'Read-only guest diagnostic entry point checks passed.'
