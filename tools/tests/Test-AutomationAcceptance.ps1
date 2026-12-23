[CmdletBinding()]
param([string]$BundlePath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$tools = Split-Path $PSScriptRoot -Parent
$root = Split-Path $tools -Parent
& (Join-Path $PSScriptRoot 'Test-NotificationFixtureTrust.ps1')
& (Join-Path $PSScriptRoot 'Test-NativeSettingsForeground.ps1')
& (Join-Path $PSScriptRoot 'Test-NativeTrayAccessibility.ps1')
& (Join-Path $PSScriptRoot 'Test-NativeTrayIconTarget.ps1')
& (Join-Path $PSScriptRoot 'Test-NativeTrayFixtureReadiness.ps1')
$temp = Join-Path ([IO.Path]::GetTempPath()) ('wm-automation-' + [guid]::NewGuid().ToString('N'))
$stage = Join-Path $temp 'staged'
$options = @{ OutputDirectory = $stage }
if ($BundlePath) { $options.BundlePath = $BundlePath }
$scenarioPath = & (Join-Path $tools 'Stage-AutomationAcceptance.ps1') @options
$scenario = Get-Content -LiteralPath $scenarioPath -Raw | ConvertFrom-Json
if (($scenario.Steps.Id -join ',') -ne 'notification-trust,coexistence,replacement,restored,signin-prepare,signin-settings,signin-settings-restored,signin-command,signin-budget,signin-missing,signin-shift,signin-final,power-lock,power-signout,power-restart,power-shutdown,power-final' -or
    $scenario.Steps[0].Account -ne 'Administrator' -or $scenario.Steps[0].Integrity -ne 'Elevated' -or
    -not $scenario.Steps[2].FreshSignIn -or -not $scenario.Steps[3].FreshSignIn -or
    $scenario.Steps[2].ShellProcess -ne 'SubZeroDev.WindowManager.exe') { throw 'Incorrect sign-in scenario.' }
$fresh = @($scenario.Steps | Where-Object Id -like 'signin-*')
if ($fresh.Count -ne 8 -or @($fresh | Where-Object Script -ne 'tools/automation/fresh-signin.ps1').Count -or
    @($fresh | Where-Object { $_.Id -ne 'signin-prepare' -and -not $_.FreshSignIn }).Count -or
    -not ($fresh | Where-Object Id -eq 'signin-shift').HoldShiftAtSignIn -or
    -not (Test-Path -LiteralPath (Join-Path $stage 'tools/automation/fresh-signin.ps1'))) { throw 'Fresh sign-in qualification was not staged completely.' }
$power = @($scenario.Steps | Where-Object Id -like 'power-*')
if ($power.Count -ne 5 -or @($power | Where-Object { -not $_.FreshSignIn -or $_.Script -ne 'tools/automation/power.ps1' }).Count -or
    (($power | Where-Object Id -in 'power-signout','power-restart','power-shutdown').SessionEnd -join ',') -ne 'SignOut,Restart,Shutdown' -or
    -not (Test-Path -LiteralPath (Join-Path $stage 'tools/automation/power.ps1'))) { throw 'Native power qualification was not staged completely.' }
foreach ($package in $scenario.Packages.PSObject.Properties) {
    if (-not (Test-Path -LiteralPath (Join-Path $stage $package.Value) -PathType Leaf)) { throw "Missing package $($package.Name)." }
}
$powerOptions = @{ OutputDirectory=(Join-Path $temp 'power'); BundlePath=(Join-Path $stage 'artifacts/bundle.zip'); Scenario='Power' }
$powerPath = & (Join-Path $tools 'Stage-AutomationAcceptance.ps1') @powerOptions
$focused = Get-Content -LiteralPath $powerPath -Raw | ConvertFrom-Json
if (($focused.Steps.Id -join ',') -ne 'power-prepare,power-lock,power-signout,power-restart,power-shutdown,power-final' -or
    $focused.Steps[0].Script -ne 'tools/automation/windowmanager.ps1' -or
    (($focused.Steps | Select-Object -Skip 1 | ConvertTo-Json -Depth 10) -ne ($power | ConvertTo-Json -Depth 10))) {
    throw 'The focused scenario must retain the actual power checks and transitions.'
}
$nativePath = & (Join-Path $tools 'Stage-AutomationAcceptance.ps1') -OutputDirectory (Join-Path $temp 'native') -BundlePath (Join-Path $stage 'artifacts/bundle.zip') -Scenario Native
$native = Get-Content -LiteralPath $nativePath -Raw | ConvertFrom-Json
if (($native.Steps.Id -join ',') -ne 'notification-trust,native-prepare,native-run,power-lock,power-signout,power-restart,power-shutdown,power-final' -or
    (($native.Steps | Select-Object -Skip 3 | ConvertTo-Json -Depth 10) -ne ($power | ConvertTo-Json -Depth 10)) -or
    -not (Test-Path -LiteralPath (Join-Path (Split-Path $nativePath -Parent) 'tools/automation/native.ps1'))) {
    throw 'Focused native checks must retain notification trust and every independent power transition.'
}
function Expect-Failure([scriptblock]$Action, [string]$Message) {
    try { & $Action | Out-Null } catch {
        if ($_.Exception.Message -like "*$Message*") { return }
        throw
    }
    throw "Expected failure containing '$Message'."
}
Expect-Failure { & (Join-Path $tools 'Stage-AutomationAcceptance.ps1') -OutputDirectory $stage } 'must be new or empty'
$bad = Join-Path $temp 'bad.zip'
[IO.File]::WriteAllText($bad, 'not a candidate')
Expect-Failure { & (Join-Path $tools 'Stage-AutomationAcceptance.ps1') -OutputDirectory (Join-Path $temp 'bad-stage') -BundlePath $bad } 'Candidate verification failed'

# Exercise the actual guest hook entry point, replacing only subprocess execution.
# No application is launched, no shell is registered, and no sign-in occurs here.
$savedLocalAppData = $env:LOCALAPPDATA
$env:LOCALAPPDATA = Join-Path $temp 'guest'
$global:wmAutomationTest = [pscustomobject]@{ Mode = 'Pending'; Invocations = $null }
$global:wmAutomationTest.Invocations = [Collections.Generic.List[string]]::new()
$guestResults = Join-Path $env:LOCALAPPDATA 'WindowManager-acceptance/acceptance-results'
[IO.Directory]::CreateDirectory($guestResults) | Out-Null
[IO.Directory]::CreateDirectory((Join-Path $env:LOCALAPPDATA 'WindowManager-acceptance/acceptance')) | Out-Null
# Match the reusable runner's named-package directory structure, not the staging
# layout. This catches accidental dependencies on fields absent from its context.
$packages = Join-Path $temp 'packages'
foreach ($package in $scenario.Packages.PSObject.Properties) {
    $folder = Join-Path $packages $package.Name
    [IO.Directory]::CreateDirectory($folder) | Out-Null
    Copy-Item -LiteralPath (Join-Path $stage $package.Value) -Destination $folder
}
# The runner copies a hook alone into input/guest and renames it per step.
# No sibling from the source checkout is implicitly available there.
$guestHooks = Join-Path $temp 'input/guest'
[IO.Directory]::CreateDirectory($guestHooks) | Out-Null
$hook = Join-Path $guestHooks 'coexistence.hook.ps1'
Copy-Item -LiteralPath (Join-Path $stage 'tools/automation/windowmanager.ps1') -Destination $hook
function Start-Process {
    param($FilePath, [switch]$NoNewWindow, [switch]$PassThru, $ArgumentList, $RedirectStandardOutput, $RedirectStandardError)
    $global:wmAutomationTest.Invocations.Add($ArgumentList)
    if ($ArgumentList -notlike '*Start-AcceptanceVM.ps1*') {
        $phase = if ($ArgumentList -like '*-ExternalSignIn*') { 'replacement-run' }
            elseif ((Get-Content (Join-Path $guestResults 'auto-state.json') -Raw | ConvertFrom-Json).phase -eq 'replacement-run') { 'restore-check' }
            else { 'done' }
        @{ phase = $phase } | ConvertTo-Json | Set-Content (Join-Path $guestResults 'auto-state.json')
        $records = @([pscustomobject]@{ gate='fixture'; check='desktop'; verdict='Pass' })
        if ($global:wmAutomationTest.Mode -eq 'Pending') { $records += [pscustomobject]@{ gate='native'; check='live image'; verdict='Inconclusive' } }
        if ($global:wmAutomationTest.Mode -eq 'Failed') { $records += [pscustomobject]@{ gate='native'; check='probe'; verdict='Fail' } }
        $csv = Join-Path $guestResults 'auto-observations.csv'
        if ($global:wmAutomationTest.Mode -eq 'Empty') { 'gate,check,verdict' | Set-Content $csv }
        else { $records | Export-Csv -LiteralPath $csv -NoTypeInformation }
    }
    $process = [pscustomobject]@{ Handle = 1; ExitCode = 0 }
    $process | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value { }
    $process
}
function Run-Hook([string]$Step) {
    $output = Join-Path $temp ('evidence-' + $Step + '-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($output) | Out-Null
    $context = [pscustomobject]@{ Step = [pscustomobject]@{ Id=$Step }; OutputPath=$output; PackagesDirectory=$packages }
    # The shared runner stages each named package in its own directory.
    & $hook -Context $context | Out-Null
    $summary = Get-Content (Join-Path $output 'acceptance-summary.json') -Raw | ConvertFrom-Json
    if (-not (Test-Path (Join-Path $output 'acceptance-results/auto-state.json'))) { throw 'Guest evidence was not copied.' }
    $summary
}
try {
    foreach ($step in 'coexistence','replacement','restored') {
        $summary = Run-Hook $step
        if ($summary.AcceptanceStatus -ne 'NeedsManualReview' -or $summary.Inconclusive.Count -ne 1) { throw 'Inconclusive evidence was hidden.' }
    }
    if ($global:wmAutomationTest.Invocations.Count -ne 4 -or
        $global:wmAutomationTest.Invocations[1] -notlike '*-ConfirmDisposableVm -IncludeReplacement -SnapshotTaken -ExternalSignIn*' -or
        $global:wmAutomationTest.Invocations[2] -notlike '*-Resume -ConfirmDisposableVm*' -or
        @($global:wmAutomationTest.Invocations | Where-Object { $_ -like '*-AllowSignOut*' }).Count) { throw 'Host must own both sign-ins.' }
    $global:wmAutomationTest.Mode = 'Failed'
    Run-Hook 'coexistence' | Out-Null
    Run-Hook 'replacement' | Out-Null
    $summary = Run-Hook 'restored'
    if ($summary.AcceptanceStatus -ne 'Failed') { throw 'Probe failures must remain recorded before fresh sign-ins.' }
    . (Join-Path $env:LOCALAPPDATA 'WindowManager-acceptance/scenario-suite/summary.ps1')
    Expect-Failure { Write-AcceptanceSummary -Results $guestResults -OutputPath $temp -Step 'signin-final' -RequireSuccess } '1 checks failed'
    $global:wmAutomationTest.Mode = 'Empty'
    Expect-Failure { Run-Hook 'coexistence' } 'empty or malformed'
    # Execute the prepare hook with only disposable desktop observations replaced.
    # Test-ExplorerShell must come from the imported Recovery module.
    $mockSuite = Join-Path $temp 'prepare-suite'
    [IO.Directory]::CreateDirectory((Join-Path $mockSuite 'acceptance')) | Out-Null
    Copy-Item -LiteralPath (Join-Path $tools 'automation/summary.ps1') -Destination $mockSuite
    'function Assert-DisposableVm { param([switch]$Acknowledged) }; function Get-HostProcessIds { @() }; function Get-ShellRegistration { $null }' | Set-Content (Join-Path $mockSuite 'acceptance/Common.ps1')
    '' | Set-Content (Join-Path $mockSuite 'acceptance/Probes.ps1')
    'function Test-ExplorerShell { $true }' | Set-Content (Join-Path $mockSuite 'acceptance/Recovery.ps1')
    '' | Set-Content (Join-Path $mockSuite 'Invoke-AcceptanceAuto.ps1')
    Compress-Archive -Path (Join-Path $mockSuite '*') -DestinationPath (Join-Path $packages 'suite/suite.zip') -Force
    $prepareContext=[pscustomobject]@{Step=[pscustomobject]@{Id='power-prepare'};OutputPath=$temp;PackagesDirectory=$packages}
    & $hook -Context $prepareContext
    # A dirty desktop must still be refused by the actual prepare entry point.
    'function Test-ExplorerShell { $false }' | Set-Content (Join-Path $mockSuite 'acceptance/Recovery.ps1')
    Compress-Archive -Path (Join-Path $mockSuite '*') -DestinationPath (Join-Path $packages 'suite/suite.zip') -Force
    Expect-Failure { & $hook -Context $prepareContext } 'restored clean Explorer checkpoint'
    Remove-Item -LiteralPath (Join-Path $packages 'suite/suite.zip')
    Expect-Failure { Run-Hook 'coexistence' } 'does not exist'
    'PASS: real pinned bundle staging, corruption/overwrite refusal, hook phases, evidence, inconclusive summaries, deferred final failure and missing observations.'
} finally {
    $env:LOCALAPPDATA = $savedLocalAppData
}
