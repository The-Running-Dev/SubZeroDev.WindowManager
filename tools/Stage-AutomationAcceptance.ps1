<#
.SYNOPSIS
Stages this checkout's pinned VM candidate and scenario for SubZeroDev.Automation.
.DESCRIPTION
Does not start or reset a VM. The output is a self-contained scenario directory,
usable locally with Invoke-VmScenario.ps1 or as the reusable workflow input artifact.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutputDirectory,
    [string]$BundlePath,
    [ValidateSet('Full','Power','Native')][string]$Scenario = 'Full'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path $PSScriptRoot -Parent
$pin = Get-Content -LiteralPath (Join-Path $root 'docs/acceptance/bootstrap-build.json') -Raw | ConvertFrom-Json
$output = [IO.Path]::GetFullPath($OutputDirectory)
if (Test-Path -LiteralPath $output) {
    if (-not (Test-Path -LiteralPath $output -PathType Container) -or
        @(Get-ChildItem -LiteralPath $output -Force).Count) {
        throw "OutputDirectory must be new or empty: $output"
    }
}
[IO.Directory]::CreateDirectory((Join-Path $output 'artifacts')) | Out-Null
[IO.Directory]::CreateDirectory((Join-Path $output 'tools/automation')) | Out-Null
$target = Join-Path $output 'artifacts/bundle.zip'
if ($BundlePath) {
    Copy-Item -LiteralPath $BundlePath -Destination $target
} else {
    if (-not $pin.url.StartsWith('https://github.com/The-Running-Dev/SubZeroDev.WindowManager/releases/download/', [StringComparison]::Ordinal)) {
        throw 'The candidate must be a WindowManager HTTPS release asset.'
    }
    Invoke-WebRequest -Uri $pin.url -OutFile $target -UseBasicParsing
}
$stream = [IO.File]::OpenRead($target)
$hasher = [Security.Cryptography.SHA256]::Create()
try { $actual = ([BitConverter]::ToString($hasher.ComputeHash($stream))).Replace('-', '').ToLowerInvariant() }
finally { $hasher.Dispose(); $stream.Dispose() }
if ($actual -ne $pin.sha256 -or (Get-Item -LiteralPath $target).Length -ne $pin.bytes) {
    throw "Candidate verification failed. Expected SHA256 $($pin.sha256), got $actual. Nothing was executed."
}
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Start-AcceptanceVM.ps1') -Destination (Join-Path $output 'artifacts/Start-AcceptanceVM.ps1')
$scenarioFile = switch ($Scenario) { 'Power' { 'windows-vm-power.json' } 'Native' { 'windows-vm-native.json' } default { 'windows-vm.json' } }
Copy-Item -LiteralPath (Join-Path $root $scenarioFile) -Destination (Join-Path $output 'windows-vm.json')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'automation/windowmanager.ps1') -Destination (Join-Path $output 'tools/automation/windowmanager.ps1')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'automation/notification-trust.ps1') -Destination (Join-Path $output 'tools/automation/notification-trust.ps1')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'automation/fresh-signin.ps1') -Destination (Join-Path $output 'tools/automation/fresh-signin.ps1')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'automation/power.ps1') -Destination (Join-Path $output 'tools/automation/power.ps1')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'automation/native.ps1') -Destination (Join-Path $output 'tools/automation/native.ps1')
# Stage the suite from the same immutable checkout as the scenario. Product binaries
# remain pinned to the verified release; a harness correction need not rebuild them.
$suite = Join-Path $output 'artifacts/suite'
[IO.Directory]::CreateDirectory((Join-Path $suite 'acceptance')) | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Invoke-AcceptanceAuto.ps1') -Destination $suite
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'automation/summary.ps1') -Destination $suite
Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'acceptance') -Filter '*.ps1' -File | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $suite 'acceptance')
}
Compress-Archive -Path (Join-Path $suite '*') -DestinationPath (Join-Path $output 'artifacts/suite.zip')
Write-Host "Staged $($pin.releaseTag). No VM was started."
Write-Output (Join-Path $output 'windows-vm.json')
