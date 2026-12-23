# Unit-tests the pure decision logic of the scripted VM acceptance suite and statically checks the
# scripts. Changes no desktop, registry, process or input; reads the caller's own
# Windows logon identity and confines fixture file changes to temporary folders.
# Run with Windows PowerShell 5.1 and with PowerShell 7.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$tools = Join-Path $repo 'tools'
$modules = Join-Path $tools 'acceptance'
$files = @(
    (Join-Path $modules 'Logic.ps1'), (Join-Path $modules 'Common.ps1'), (Join-Path $modules 'Probes.ps1'),
    (Join-Path $modules 'Extended.ps1'), (Join-Path $modules 'Notifications.ps1'),
    (Join-Path $modules 'Recovery.ps1'),
    (Join-Path $modules 'Lifetimes.ps1'),
    (Join-Path $modules 'Tray.ps1'),
    (Join-Path $modules 'FreshSignIn.ps1'),
    (Join-Path $modules 'Power.ps1'),
    (Join-Path $tools 'Invoke-AcceptanceAuto.ps1')
)

function Assert-Equal($Actual, $Expected, [string] $What) {
    if ("$Actual" -ne "$Expected") { throw "$What : expected '$Expected', got '$Actual'" }
}
function Assert-True($Value, [string] $What) { if (-not $Value) { throw "Not true: $What" } }
function Pass([string] $Message) { Write-Host "PASS: $Message" }

# ---------------------------------------------------------------- the documented command line

# Run each script the way the instructions do: Windows PowerShell, -File, no -InstallDirectory.
# In an empty folder both stop at the missing launcher, before they touch anything.
$bare = Join-Path ([IO.Path]::GetTempPath()) ('wm-default-directory-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($bare) | Out-Null
try {
    foreach ($name in 'Invoke-AcceptanceAuto.ps1', 'Test-AcceptanceVM.ps1') {
        Copy-Item -LiteralPath (Join-Path $tools $name) -Destination $bare
        $ErrorActionPreference = 'Continue'
        $output = (& powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $bare $name) 2>&1 | ForEach-Object { "$_" }) -join ''
        $ErrorActionPreference = 'Stop'
        $expected = "Launcher missing: $bare\SubZeroDev.WindowManager.exe" -replace '\s', ''
        Assert-True (($output -replace '\s', '').Contains($expected)) "$name defaults -InstallDirectory to its own folder; got: $output"
    }
}
finally { Remove-Item -LiteralPath $bare -Recurse -Force }
$global:LASTEXITCODE = 0   # both were expected to fail; CI exits with the last native code
Pass 'both scripts find their own folder when run with -File.'

# ---------------------------------------------------------------- static checks

$asts = @{}
foreach ($file in $files) {
    $tokens = $null; $errors = $null
    $ast = [Management.Automation.Language.Parser]::ParseFile($file, [ref]$tokens, [ref]$errors)
    if ($errors.Count) { throw ("Parse errors in $file`n" + ($errors | Out-String)) }
    $asts[$file] = $ast
    $modern = @($tokens | Where-Object { @('AndAnd', 'OrOr', 'QuestionQuestion', 'QuestionQuestionEquals', 'QuestionDot', 'QuestionMark', 'QuestionLBracket') -contains $_.Kind.ToString() })
    if ($modern.Count) { throw "$file uses PowerShell 7-only syntax ($($modern[0].Kind) at line $($modern[0].Extent.StartLineNumber)); the guest runs Windows PowerShell 5.1." }
}
Pass 'all acceptance scripts parse and avoid PowerShell 7-only operators.'

$defined = @{}
foreach ($file in $files) {
    foreach ($f in $asts[$file].FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $defined[$f.Name] = $true }
}
$unknown = @()
foreach ($file in $files) {
    foreach ($c in $asts[$file].FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $true)) {
        $first = $c.CommandElements[0]
        if ($first -isnot [Management.Automation.Language.StringConstantExpressionAst]) { continue }
        $name = $first.Value
        if ($defined.ContainsKey($name)) { continue }
        if (Get-Command $name -ErrorAction SilentlyContinue) { continue }
        $unknown += "$([IO.Path]::GetFileName($file)):$($c.Extent.StartLineNumber) $name"
    }
}
if ($unknown.Count) { throw ("Commands that are neither defined nor installed:`n" + ($unknown -join "`n")) }
Pass 'every command the scripts call is defined in them or installed.'

& {
    $stop = $asts[(Join-Path $modules 'Common.ps1')].Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Stop-WindowManager' }, $true)
    Invoke-Expression $stop.Extent.Text
    function Release-AcceptanceShellRuntime { $script:shutdownEvents += 'release:Runtime' }
    $script:shutdownEvents = @()
    $script:stopped = @{}
    $script:respawned = $false
    function Get-Process {
        param([string[]]$Name)
        Assert-Equal $Name.Count 1 'Guardian and host must be stopped separately'
        if ($Name[0] -eq 'SubZeroDev.WindowManager') {
            Assert-True ($script:shutdownEvents -contains 'wait:Host') 'Host has fully exited before Guardian enumeration, preventing its delayed Guardian relaunch'
        }
        if ($script:stopped.ContainsKey($Name[0])) {
            if ($Name[0] -eq 'SubZeroDev.WindowManager' -and $script:stopped.ContainsKey('SubZeroDev.WindowManager.Host') -and -not $script:respawned) {
                # The host relaunched Guardian while its own shutdown was pending.
                $script:respawned = $true
                $replacement = [pscustomobject]@{ Id=43 }
                $replacement | Add-Member ScriptMethod WaitForExit { param($Milliseconds) $script:shutdownEvents += 'wait:Replacement'; return $true }
                return $replacement
            }
            return
        }
        $process = [pscustomobject]@{ Id=$(if ($Name[0] -eq 'SubZeroDev.WindowManager') { 41 } else { 42 }); Name=$Name[0] }
        $process | Add-Member ScriptMethod WaitForExit {
            param($Milliseconds)
            $script:shutdownEvents += $(if ($this.Id -eq 41) { 'wait:Guardian' } else { 'wait:Host' })
            $script:stopped[$this.Name] = $true
            return $true
        }
        $process
    }
    function Stop-Process { param($Id,[switch]$Force) $script:shutdownEvents += "stop:$Id" }
    Stop-WindowManager
    Assert-Equal ($script:shutdownEvents -join ',') 'stop:42,wait:Host,stop:41,wait:Guardian,stop:43,wait:Replacement,release:Runtime' 'shutdown drains a Guardian relaunched by the dying host before releasing the application broker'
    $script:shutdownEvents = @()
    $script:stopped = @{}
    $script:respawned = $false
    Stop-WindowManager -PreserveShellRuntime
    Assert-Equal ($script:shutdownEvents -join ',') 'stop:42,wait:Host,stop:41,wait:Guardian,stop:43,wait:Replacement' 'a fixture restart drains both peers while retaining the Windows application broker'
}
Pass 'actual shutdown entry point waits for both peers and drains a late Guardian relaunch.'

& {
    $restart = $asts[(Join-Path $modules 'Extended.ps1')].Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Restart-AcceptanceShell' }, $true)
    Invoke-Expression $restart.Extent.Text
    $script:preservedRestartRuntime = $false
    $script:Acc = [pscustomobject]@{ Results = $bare; Exe = 'fixture.exe'; Install = $bare }
    function Stop-WindowManager { param([switch]$PreserveShellRuntime) $script:preservedRestartRuntime = [bool]$PreserveShellRuntime }
    function Start-Process {
        param($FilePath,$WorkingDirectory,$ArgumentList,[switch]$PassThru,$WindowStyle)
        Assert-True $script:preservedRestartRuntime 'replacement restart retains the application broker before launching Guardian'
        $process = [pscustomobject]@{ ExitCode = 0 }
        $process | Add-Member ScriptMethod WaitForExit { param($Milliseconds) $false }
        $process
    }
    function Start-WindowManager { [pscustomobject]@{ Ready = $true } }
    function Wait-AcceptanceInitialViews { param($TimeoutMs) $true }
    function Get-Process { param($Name) }
    $previousTrace = $env:SUBZERODEV_WM_TASKBAR_TRACE
    try { Restart-AcceptanceShell }
    finally { $env:SUBZERODEV_WM_TASKBAR_TRACE = $previousTrace }
}
Pass 'actual fixture restart preserves the broker while final shutdown still releases it.'

& {
    $abort = $asts[(Join-Path $tools 'Invoke-AcceptanceAuto.ps1')].Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-AbortRun' }, $true)
    Invoke-Expression $abort.Extent.Text
    function Initialize-Acceptance { param($Install,$Results,$Stage) }
    function Invoke-Guardian {
        param($Arguments,$Label)
        Assert-Equal ($Arguments -join ' ') '--shell off' 'abort unregisters the shell'
        $script:abortEvents += 'off'
        [pscustomobject]@{ ExitCode=$script:abortExit }
    }
    function Stop-WindowManager { $script:abortEvents += 'stop' }
    function Restore-AcceptanceDesktopLayout { $script:abortEvents += 'layout' }
    function Remove-ResumeTask { }
    function Remove-TaskbarTraceVariable { }
    function Read-State { }
    function Save-State { param($State) throw 'No state was returned.' }
    foreach ($exit in 0,4) {
        $script:abortExit=$exit; $script:abortEvents=@(); $failed=$false
        try { Invoke-AbortRun } catch { $failed=$true }
        Assert-Equal $failed ($exit -ne 0) 'abort rejects failed unregistration'
        Assert-Equal ($script:abortEvents -join ',') $(if ($exit -eq 0) { 'off,stop,layout' } else { 'off' }) 'abort releases the runtime only after successful unregistration'
    }
}
Pass 'actual abort unregisters before runtime release and stops if unregistration fails.'

# Exercise the actual fixture setup and rollback on isolated files. No native
# input or host is involved, and an existing layout must survive byte for byte.
. (Join-Path $modules 'Extended.ps1')
. (Join-Path $modules 'Logic.ps1')
$script:AccUtf8 = New-Object Text.UTF8Encoding($false)
# Exercise the measurement entry point with controlled process counters. In
# particular, extra vCPUs must never turn a busy notification worker into a pass.
& {
    $script:idleCall = 0
    $script:idleMode = 'Quiet'
    $script:idleRecords = New-Object Collections.Generic.List[object]
    $idleRoot = Join-Path ([IO.Path]::GetTempPath()) ('wm-idle-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($idleRoot) | Out-Null
    $script:Acc = [pscustomobject]@{ Results=$idleRoot; Stage='unit' }
    function Close-OpenPopups { }
    function Stop-Fixtures { }
    function Move-MouseTo { param($X,$Y) }
    function Start-Sleep { param($Seconds) }
    function Get-Process {
        $script:idleCall++
        $pidValue = if ($script:idleMode -eq 'Restarted') { $script:idleCall } else { 42 }
        $cpu = if ($script:idleMode -eq 'Busy') { 100.0 * $script:idleCall } else { 0.0 }
        $name = if ($script:idleMode -eq 'Missing') { 'SubZeroDev.WindowManager.Host.App' } else { 'SubZeroDev.WindowManager.Plugins.Notifications' }
        [pscustomobject]@{ Id=$pidValue; ProcessName=$name; TotalProcessorTime=[TimeSpan]::FromSeconds($cpu) }
    }
    function Add-Observation {
        param($Gate,$Check,$Verdict,$Detail,$Evidence)
        $script:idleRecords.Add([pscustomobject]@{ Verdict=$Verdict; Detail=$Detail })
    }
    try {
        foreach ($mode in 'Quiet','Busy','Missing','Restarted') {
            $script:idleMode = $mode
            $script:idleCall = 0
            $script:idleRecords.Clear()
            Invoke-ProbeIdleCpu
            Assert-Equal $script:idleRecords.Count 3 'three consecutive idle windows'
            $expected = if ($mode -eq 'Quiet') { 'Pass' } else { 'Fail' }
            foreach ($record in $script:idleRecords) { Assert-Equal $record.Verdict $expected ('idle ' + $mode) }
        }
    } finally { Remove-Item -LiteralPath $idleRoot -Recurse -Force }
}
Pass 'idle measurement rejects a busy, missing or restarted notification worker without vCPU normalization.'
$fixtureRoot = Join-Path ([IO.Path]::GetTempPath()) ('wm-layout-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory((Join-Path $fixtureRoot 'layouts')) | Out-Null
[IO.Directory]::CreateDirectory((Join-Path $fixtureRoot 'results')) | Out-Null
$script:AccUtf8 = New-Object Text.UTF8Encoding($false)
$script:Acc = [pscustomobject]@{ DataRoot=$fixtureRoot; Install=$repo; Results=(Join-Path $fixtureRoot 'results') }
$layoutPath = Join-Path $fixtureRoot 'layouts/subzerodev.default.json'
try {
    Set-AcceptanceDesktopLayout
    $fixture = Get-Content -LiteralPath $layoutPath -Raw | ConvertFrom-Json
    Assert-Equal $fixture.id 'subzerodev.default' 'fixture overrides the actually selected default layout'
    Assert-True (Test-LayoutPlacesPlugin ([IO.File]::ReadAllText($layoutPath)) 'subzerodev.desktop-icons') 'fixture includes desktop icons'
    Assert-True (Test-LayoutPlacesPlugin ([IO.File]::ReadAllText($layoutPath)) 'subzerodev.running-windows') 'fixture preserves the replacement taskbar'
    Restore-AcceptanceDesktopLayout
    Assert-True (-not (Test-Path -LiteralPath $layoutPath)) 'a previously absent default is absent after rollback'
    $original = [byte[]]@(123,32,34,111,119,110,101,114,34,58,34,98,101,110,34,125,10)
    [IO.File]::WriteAllBytes($layoutPath, $original)
    Set-AcceptanceDesktopLayout
    $rejected = $false
    try { Set-AcceptanceDesktopLayout } catch { $rejected = $_.Exception.Message -like '*not been restored*' }
    Assert-True $rejected 'fixture refuses to overwrite an outstanding restoration record'
    Restore-AcceptanceDesktopLayout
    Assert-Equal ([Convert]::ToBase64String([IO.File]::ReadAllBytes($layoutPath))) ([Convert]::ToBase64String($original)) 'original saved layout is restored byte for byte'
} finally { Remove-Item -LiteralPath $fixtureRoot -Recurse -Force }
Pass 'the real desktop fixture selects the active layout, preserves the taskbar and restores absent/existing layouts.'

& {
    . (Join-Path $modules 'Extended.ps1')
    $probeRoot = Join-Path ([IO.Path]::GetTempPath()) ('wm-fallback-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($probeRoot) | Out-Null
    $script:Acc = [pscustomobject]@{ DataRoot=$probeRoot }
    $settingsPath = Join-Path $probeRoot 'settings.json'
    $settingsBefore = '{"schemaVersion":1,"plugins":{"subzerodev.switcher":{"enabled":true}}}'
    [IO.File]::WriteAllText($settingsPath, $settingsBefore)
    $script:RestartStates = @()
    function Restart-AcceptanceShell {
        $script:RestartStates += (Get-Content -LiteralPath $settingsPath -Raw | ConvertFrom-Json).plugins.'subzerodev.switcher'.enabled
    }
    function Wait-Until { param($TimeoutMs, $PollMs, $Condition) $true }
    function Start-FixtureWindow { throw 'fixture-failure-sentinel' }
    function Stop-Fixtures { }
    function Add-Observation { param($Gate, $Check, $Verdict, $Detail) }
    try {
        $failed = $false
        try { Invoke-ProbeSwitcherFallback } catch { $failed = $_.Exception.Message -eq 'fixture-failure-sentinel' }
        Assert-True $failed 'fixture failure propagates instead of passing fallback'
        Assert-Equal ($script:RestartStates -join ',') 'False,True' 'actual fallback entry point restarts after disabling and restoring settings'
        Assert-Equal ([IO.File]::ReadAllText($settingsPath)) $settingsBefore 'fallback restores exact settings even when a native fixture fails'
    } finally { Remove-Item -LiteralPath $probeRoot -Recurse -Force }
}
Pass 'fallback entry point applies enablement through restarts and restores settings on failure.'

foreach ($file in $files) {
    $text = [IO.File]::ReadAllText($file)
    if ($text -match '\$env:SUBZERODEV_WM_TEST_HOOK\s*=') { throw "$file sets the test hook; the real-desktop suite must not." }
}
$orchestrator = [IO.File]::ReadAllText((Join-Path $tools 'Invoke-AcceptanceAuto.ps1'))
foreach ($name in 'TaskbarTransport', 'ShowDesktop', 'FullScreen', 'Samples') {
    Assert-True ($orchestrator -match "'$name'") "the orchestrator accepts -Only $name"
}
Assert-True ($orchestrator -match '(?s)if \(-not \$ExternalSignIn\) \{.{0,400}Register-ResumeTask') '-ExternalSignIn registers no sign-in task'
Assert-True ($orchestrator -match 'elseif \(\$ExternalSignIn\)') '-ExternalSignIn does not sign the guest out'
Assert-True ($orchestrator -match '-Resume -ConfirmDisposableVm -AllowSignOut ') 'the sign-in task keeps -AllowSignOut for the second sign-out'
Assert-True ($orchestrator -match 'Remove-TaskbarTraceVariable') 'the orchestrator removes the taskbar trace variable'
Assert-True ([regex]::Matches($orchestrator, 'Remove-TaskbarTraceVariable').Count -ge 4) 'the trace variable is removed on every way out'
Pass 'the orchestrator exposes the new probes and cleans up the trace variable.'
$common = [IO.File]::ReadAllText((Join-Path $modules 'Common.ps1'))
Assert-True ($common -match "if \(\`$env:SUBZERODEV_WM_TEST_HOOK\) \{ throw") 'the guard refuses to run with the test hook set'
Pass 'the suite never sets the test hook and refuses to run with it set.'

# ---------------------------------------------------------------- pure logic

. (Join-Path $modules 'Logic.ps1')

Assert-Equal (Test-VmIdentity 'Microsoft Corporation' 'Virtual Machine' $true) 'True' 'Hyper-V guest'
Assert-Equal (Test-VmIdentity 'VMware, Inc.' 'VMware7,1' $true) 'True' 'VMware guest'
Assert-Equal (Test-VmIdentity 'innotek GmbH' 'VirtualBox' $true) 'True' 'VirtualBox guest'
Assert-Equal (Test-VmIdentity 'QEMU' 'Standard PC (Q35 + ICH9, 2009)' $true) 'True' 'QEMU guest'
Assert-Equal (Test-VmIdentity 'Dell Inc.' 'XPS 15 9530' $true) 'False' 'dev PC with VBS reports a hypervisor but is not a VM'
Assert-Equal (Test-VmIdentity 'Microsoft Corporation' 'Surface Laptop 5' $true) 'False' 'Surface with VBS'
Assert-Equal (Test-VmIdentity 'VMware, Inc.' 'VMware7,1' $false) 'False' 'a VM name without a hypervisor flag is not trusted'
Pass 'Test-VmIdentity needs both a hypervisor and a VM manufacturer or model.'

Assert-Equal (Get-Verdict -Attempts 20 -Successes 20) 'Pass' 'all succeed'
Assert-Equal (Get-Verdict -Attempts 20 -Successes 19) 'Fail' 'one loss fails the gate'
Assert-Equal (Get-Verdict -Attempts 20 -Successes 12 -Unobservable 8) 'Inconclusive' 'unobservable attempts could close the gap'
Assert-Equal (Get-Verdict -Attempts 20 -Successes 10 -Unobservable 2) 'Fail' 'unobservable attempts cannot close the gap'
Assert-Equal (Get-Verdict -Attempts 0 -Successes 0) 'Inconclusive' 'nothing attempted'
Assert-Equal (Get-Verdict -Attempts 10 -Successes 8 -Required 8) 'Pass' 'explicit threshold'
Assert-Equal (Get-Verdict -Attempts 10 -Successes 7 -Required 8) 'Fail' 'below explicit threshold'
Pass 'Get-Verdict never passes without every required success.'

$line = '2026-11-07T10:11:12.1234567+02:00 Warning [taskbar] message 0xC155 not decoded'
$parsed = ConvertFrom-HostLogLine $line
Assert-Equal $parsed.Level 'Warning' 'log level'
Assert-Equal $parsed.Area 'taskbar' 'log area'
Assert-Equal $parsed.Message 'message 0xC155 not decoded' 'log message'
Assert-Equal $parsed.When.UtcDateTime.ToString('HH:mm:ss') '08:11:12' 'log time converted'
Assert-Equal (ConvertFrom-HostLogLine '2026-11-07T10:11:12Z Info [host] ready').Area 'host' 'Z suffix'
Assert-True ($null -eq (ConvertFrom-HostLogLine 'not a log line')) 'garbage is rejected'
Assert-True ($null -eq (ConvertFrom-HostLogLine '2026-11-07T10:11:12Z Debug [x] y')) 'unknown level is rejected'
Pass 'ConvertFrom-HostLogLine parses the host log format and rejects the rest.'

Assert-Equal (Get-NextPhase 'new' $false) 'coexistence' 'new'
Assert-Equal (Get-NextPhase 'coexistence' $false) 'done' 'coexistence only'
Assert-Equal (Get-NextPhase 'coexistence' $true) 'replacement-arm' 'coexistence then replacement'
Assert-Equal (Get-NextPhase 'replacement-arm' $true) 'replacement-run' 'arm'
Assert-Equal (Get-NextPhase 'replacement-run' $true) 'restore-check' 'run always goes to the restore check'
Assert-Equal (Get-NextPhase 'restore-check' $true) 'done' 'restore check'
Assert-Equal (Get-NextPhase 'done' $true) 'done' 'done is final'
try { Get-NextPhase 'bogus' $true | Out-Null; throw 'no exception' } catch { Assert-True ($_.Exception.Message -like "Unknown phase*") 'unknown phase throws' }
Pass 'Get-NextPhase always routes the replacement run through the restore check.'

Assert-Equal (ConvertTo-RunnerResult 'Pass') 'Pass' 'Pass'
Assert-Equal (ConvertTo-RunnerResult 'Fail') 'Fail' 'Fail'
Assert-Equal (ConvertTo-RunnerResult 'Inconclusive') 'Blocked' 'Inconclusive is never a Pass'
Assert-Equal (ConvertTo-RunnerResult 'Skipped') 'NotRun' 'Skipped'
Pass 'ConvertTo-RunnerResult never turns an unobserved check into a Pass.'

Assert-Equal (Get-GateVerdict @('Pass', 'Pass')) 'Pass' 'all pass'
Assert-Equal (Get-GateVerdict @('Pass', 'Fail', 'Inconclusive')) 'Fail' 'any fail'
Assert-Equal (Get-GateVerdict @('Pass', 'Inconclusive')) 'Inconclusive' 'a pass beside an inconclusive'
Assert-Equal (Get-GateVerdict @('Pass', 'Skipped')) 'Inconclusive' 'a skipped check keeps the gate from passing'
Assert-Equal (Get-GateVerdict @('Skipped', 'Skipped')) 'Skipped' 'all skipped'
Assert-Equal (Get-GateVerdict @()) 'Skipped' 'empty'
Pass 'Get-GateVerdict passes a gate only when every check passed.'

Assert-Equal (Get-RunnerTest 'Coexistence') 'Coexistence' 'Coexistence'
Assert-Equal (Get-RunnerTest 'S28') 'WinX' 'S28'
Assert-Equal (Get-RunnerTest 'S29.2') 'Hover' 'S29.2'
Assert-Equal (Get-RunnerTest 'S31') 'AltTab' 'S31'
Assert-Equal (Get-RunnerTest 'S30') 'Desktop' 'S30'
Assert-Equal (Get-RunnerTest 'ExplorerRestore') 'ExplorerRestore' 'ExplorerRestore'
Assert-Equal (Get-RunnerTest 'Replacement') 'ReplacementSignIn' 'Replacement'
Assert-Equal (Get-RunnerTest 'WaysBack') 'ReplacementSignIn' 'WaysBack'
Assert-Equal (Get-RunnerTest 'S28 (replacement)') 'WinX' 'S28 runs only under the replacement shell'
Assert-Equal (Get-RunnerTest 'S31 (replacement)') 'AltTab' 'S31 runs only under the replacement shell'
Assert-Equal (Get-RunnerTest 'S30 (replacement)') 'Other' 'replacement-shell reruns stay separate'
Assert-Equal (Get-RunnerTest 'S29.4') 'Other' 'S29.4'
$runnerSource = [IO.File]::ReadAllText((Join-Path $tools 'Test-AcceptanceVM.ps1'))
foreach ($name in 'Coexistence', 'WinX', 'Hover', 'AltTab', 'Desktop', 'ExplorerRestore', 'ReplacementSignIn', 'Other') {
    Assert-True ($runnerSource.Contains("'$name'")) "the manual runner accepts -Test $name"
}
Pass 'every scripted gate maps onto a -Test value the manual runner accepts.'

$still = @(Get-StillManual)
foreach ($needle in 'S27.4', 'S12.1 / S12.2', '150 %', 'S12.3', 'S22', 'sleep/resume', 'week of daily use') {
    Assert-True (@($still | Where-Object { $_ -like "*$needle*" }).Count -ge 1) "still-manual list mentions $needle"
}
Pass 'the still-manual list names physical-device and sustained-use coverage; VM failures remain in their observed rows.'

$probeLog = @(
    '2026-11-07T10:00:00.000Z qpc=1 run=0 TaskbarButtonCreated-received hwnd=0x1',
    '2026-11-07T10:00:00.100Z qpc=2 run=1 sequence-start',
    '2026-11-07T10:00:00.200Z qpc=3 run=1 call-begin SetProgressState',
    '2026-11-07T10:00:00.210Z qpc=4 run=1 SetProgressState hr=0x00000000',
    '2026-11-07T10:00:02.210Z qpc=5 run=1 SetOverlayIcon hr=0x00000000',
    '2026-11-07T10:00:22.000Z qpc=6 run=1 sequence-end',
    '2026-11-07T10:00:23.000Z qpc=7 run=1 cleanup-begin',
    '2026-11-07T10:00:23.500Z qpc=8 run=1 end readinessReceived=1 runs=1',
    'garbage line'
)
$probe = Get-TaskbarProbeFacts -Lines $probeLog
Assert-Equal $probe.Lines 8 'probe lines parsed'
Assert-True $probe.Readiness 'probe readiness'
Assert-Equal $probe.NativeCalls 2 'probe native calls'
Assert-Equal $probe.FailedCalls 0 'probe failed calls'
Assert-Equal $probe.SequencesEnded 1 'probe sequences ended'
Assert-True $probe.CleanEnd 'probe clean end'
Assert-Equal $probe.Runs 1 'probe runs'
$failed = Get-TaskbarProbeFacts -Lines ($probeLog + '2026-11-07T10:00:03.000Z qpc=9 run=1 SetOverlayIcon hr=0x80004005')
Assert-Equal $failed.FailedCalls 1 'a failing HRESULT is counted'
Assert-Equal @($failed.FailedDetail).Count 1 'a failing HRESULT is described'
$empty = Get-TaskbarProbeFacts -Lines @()
Assert-Equal $empty.Lines 0 'no probe lines'
Assert-True (-not $empty.Readiness) 'no readiness without lines'
Pass 'Get-TaskbarProbeFacts counts what the probe log states.'

$initLog = @(
    '2026-12-15T00:59:49.000Z qpc=1 run=0 start x64',
    '2026-12-15T00:59:49.100Z qpc=2 run=0 CoCreateInstance-TaskbarList3 hr=0x00000000',
    '2026-12-15T00:59:49.200Z qpc=3 run=0 HrInit hr=0x80004001 readiness=0',
    '2026-12-15T00:59:49.300Z qpc=4 run=0 HrInit-failed-continuing 0x80004001'
)
$initFacts = Get-TaskbarProbeFacts -Lines $initLog
Assert-Equal $initFacts.InitHr '0x80004001' 'HrInit result is read from the log'
Assert-Equal $probe.InitHr $null 'a log without HrInit has no init result'
$initVerdict = Get-TaskbarTransportVerdict -Probe $initFacts -Trace $null -TraceFailedInLog $false -Baseline ([pscustomobject]@{ InitHr = '0x0'; Readiness = $true; NativeCalls = 10; FailedCalls = 0; SequencesEnded = 1 })
Assert-Equal $initVerdict.Verdict 'Inconclusive' 'a refused HrInit stays inconclusive'
Assert-True ($initVerdict.Reason -match 'HrInit returned 0x80004001 under the host; under Explorer it returned 0x0') 'the HrInit result and its baseline are named'
Assert-True ($initVerdict.Reason -match 'HrInit result') 'an HrInit difference from the baseline is named'
Pass 'The taskbar verdict names a failed HrInit.'

$traceLines = @(
    '{"type":"start","utc":"2026-11-07T10:00:00Z"}',
    '{"type":"message","message":"0xC155","hwnd":1}',
    '{"type":"message","message":"0xC155","hwnd":1}',
    '{"type":"message","message":"0xC156","hwnd":1}',
    'not json',
    '{"type":"end","eligible":3,"captured":3,"dropped":0}'
)
$trace = Get-TraceFacts -Lines $traceLines
Assert-True $trace.Started 'trace started'
Assert-True $trace.Ended 'trace ended'
Assert-Equal $trace.Messages 3 'trace messages'
Assert-Equal $trace.Unparsable 1 'trace unparsable'
Assert-Equal $trace.Eligible 3 'trace eligible'
Assert-Equal @($trace.Distinct).Count 2 'trace distinct messages'
$live = Get-TraceFacts -Lines $traceLines[0..2]
Assert-True ($live.Started -and -not $live.Ended) 'a live trace has no end record'
Pass 'Get-TraceFacts reads the host trace, live or finished.'

$baseline = [pscustomobject]@{ Readiness = $true; NativeCalls = 2; FailedCalls = 0; SequencesEnded = 1 }
$ok = Get-TaskbarTransportVerdict -Probe $probe -Trace $live -TraceFailedInLog $false -Baseline $baseline
Assert-Equal $ok.Verdict 'Inconclusive' 'the transport verdict is never a Pass on its own'
Assert-True ($ok.Reason -match 'button badge text was not observed') 'a matching baseline alone cannot prove badges'
$mismatch = Get-TaskbarTransportVerdict -Probe $probe -Trace $live -TraceFailedInLog $false -Baseline ([pscustomobject]@{ Readiness = $true; NativeCalls = 10; FailedCalls = 0; SequencesEnded = 1 })
Assert-True ($mismatch.Reason -match 'differs from the Explorer baseline in native call count') 'a baseline mismatch is named'
Assert-True ((Get-TaskbarTransportVerdict -Probe $probe -Trace $null -TraceFailedInLog $false -Baseline $baseline).Reason -match 'no host trace file') 'a missing trace is named'
Assert-True ((Get-TaskbarTransportVerdict -Probe $probe -Trace $live -TraceFailedInLog $true -Baseline $baseline).Reason -match 'TaskbarTraceFailed') 'a failed trace start is named'
Assert-True ((Get-TaskbarTransportVerdict -Probe $probe -Trace $live -TraceFailedInLog $false -Baseline $null).Reason -match 'no Explorer baseline') 'a missing baseline is named'
Assert-True ((Get-TaskbarTransportVerdict -Probe $empty -Trace $live -TraceFailedInLog $false -Baseline $baseline).Reason -match 'no log') 'an empty probe log is named'
$badges = @('17%', '61%', 'Taskbar probe warning', 'Taskbar probe information')
Assert-Equal (Get-TaskbarTransportVerdict -Probe $probe -Trace $live -Baseline $baseline -BadgeText $badges).Verdict 'Pass' 'native comparison and observed badges'
foreach ($missingBadge in $badges) {
    Assert-Equal (Get-TaskbarTransportVerdict -Probe $probe -Trace $live -Baseline $baseline -BadgeText @($badges | Where-Object { $_ -ne $missingBadge })).Verdict 'Inconclusive' "missing $missingBadge"
}
$unclean = Get-TaskbarProbeFacts -Lines @($probeLog | Where-Object { $_ -notmatch ' run=1 end ' })
Assert-Equal (Get-TaskbarTransportVerdict -Probe $unclean -Trace $live -Baseline $baseline -BadgeText $badges).Verdict 'Inconclusive' 'visible badges do not excuse missing cleanup'
Pass 'Taskbar acceptance requires native comparison, cleanup, trace and every observed badge.'

# Real bitmap pixels: borders, a stale first frame and unrelated colours cannot
# stand in for the known fixture paint or its subsequent repaint.
Add-Type -AssemblyName System.Drawing
$bitmap = New-Object Drawing.Bitmap 160, 100
$graphics = [Drawing.Graphics]::FromImage($bitmap)
try {
    $graphics.Clear([Drawing.Color]::Black)
    $graphics.DrawRectangle([Drawing.Pens]::White, 0, 0, 159, 99)
    Assert-Equal (Get-BitmapColourRatio $bitmap 'Plum') 0 'empty bordered popup is not a thumbnail'
    $graphics.FillRectangle([Drawing.Brushes]::Plum, 20, 20, 120, 60)
    Assert-True ((Get-BitmapColourRatio $bitmap 'Plum') -ge 0.05) 'fixture paint is detected'
    Assert-Equal (Get-BitmapColourRatio $bitmap 'DeepSkyBlue') 0 'stale frame is not an update'
    $graphics.Clear([Drawing.Color]::DeepSkyBlue)
    Assert-True ((Get-BitmapColourRatio $bitmap 'DeepSkyBlue') -ge 0.05 -and (Get-BitmapColourRatio $bitmap 'Plum') -lt 0.01) 'source repaint replaces old paint'
}
finally { $graphics.Dispose(); $bitmap.Dispose() }
Pass 'Thumbnail checks reject empty and stale frames.'

# Capture coexistence only after the workers have had the stability wait to start.
# Boundary mocks ensure this entry-point test never touches the real desktop.
& {
    . (Join-Path $modules 'Probes.ps1')
    $script:Soaked = $false
    $script:Captured = 0
    $script:PanelVerdict = ''
    function Start-WindowManager { @{ Ready = $true; Since = [DateTimeOffset]::UtcNow } }
    function Get-Process { param($Name, $ErrorAction) @{ Id = 1 } }
    function Get-HostProcessIds { 7 }
    function Start-Sleep { param($Seconds) $script:Soaked = $true }
    function Get-HostWindows {
        Assert-True $script:Soaked 'host windows are inspected after the stability wait'
        @{ Title = 'SubZeroDev.WindowManager panel' }
    }
    function Save-Screen {
        Assert-True $script:Soaked 'screenshot is captured after the stability wait'
        $script:Captured++
        'mock.png'
    }
    function Save-WindowDump { 'mock.json' }
    function Get-HostProblems { param($Since) @() }
    function Add-Observation { param($Gate, $Check, $Verdict, $Detail, $Evidence)
        if ($Check -eq 'panels-visible') { $script:PanelVerdict = $Verdict }
    }
    Assert-True (Invoke-ProbeCoexistence -SoakSeconds 30) 'coexistence entry point completes'
    Assert-Equal $script:Captured 1 'one settled screenshot'
    Assert-Equal $script:PanelVerdict 'Inconclusive' 'capture timing does not turn an unreviewed picture into a pass'
}
Pass 'Coexistence entry point captures appearance after its stability wait.'

# Run the taskbar probe entry point with process/window/UIA boundaries mocked.
# A console window enumerates before the actual GUI window, reproducing r16's
# missing shutdown record when the class filter is removed. No native input runs.
& {
    . (Join-Path $modules 'Probes.ps1')
    $badgeFunction = $asts[(Join-Path $modules 'Common.ps1')].FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-TaskbarProbeBadgeText' }, $true)[0]
    . ([scriptblock]::Create($badgeFunction.Extent.Text))
    function Get-UiaItems {
        @(
            [pscustomobject]@{ Type = 'Button'; Name = 'Taskbar probe | F5 repeat'; Left = 10; Top = 10; Right = 110; Bottom = 40 },
            [pscustomobject]@{ Type = 'Text'; Name = '17%'; Left = 80; Top = 10; Right = 100; Bottom = 20 },
            [pscustomobject]@{ Type = 'Text'; Name = '61%'; Left = 180; Top = 10; Right = 200; Bottom = 20 }
        )
    }
    Assert-Equal (@(Get-TaskbarProbeBadgeText 5) -join ',') '17%' 'another button percentage does not count'
    Add-Type -TypeDefinition 'public static class WmAcc { public static long Closed, Posted; public static uint ShellOwner; public static uint ShellProcess() { return ShellOwner; } public static void Close(long handle) { Closed = handle; } public static void PostKey(long handle, int key) { Posted = handle; } }'
    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('wm-probe-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($scratch) | Out-Null
    $script:Acc = @{ Install = $scratch; Results = $scratch; Stage = 'mock'; }
    $script:AccUtf8 = New-Object Text.UTF8Encoding($false)
    try {
        [IO.File]::WriteAllText((Join-Path $scratch 'TaskbarProbe.exe'), 'mock')
        [IO.File]::WriteAllText((Join-Path $scratch 'trace'), 'mock')
        [IO.File]::WriteAllText((Join-Path $scratch 'taskbar-baseline.json'), ($probe | ConvertTo-Json))
        function Start-Process {
            $p = [pscustomobject]@{ Id = 7 }
            $p | Add-Member ScriptMethod WaitForExit { param($Milliseconds) return $true }
            return $p
        }
        function Get-TopWindows { param($ProcessId, $ClassName)
            @([pscustomobject]@{ Handle = 99; ClassName = 'ConsoleWindowClass' }, [pscustomobject]@{ Handle = 42; ClassName = 'SubZeroDev.TaskbarProbe' }) | Where-Object { -not $ClassName -or $_.ClassName -eq $ClassName }
        }
        function Wait-Until { param($TimeoutMs, $PollMs, $Condition) & $Condition }
        function Read-SharedLines { param($Path)
            if ($Path -eq (Join-Path $scratch 'trace')) { return $traceLines }
            if ([WmAcc]::Closed -eq 42) { return $probeLog }
            return @($probeLog | Where-Object { $_ -notmatch ' run=1 end ' })
        }
        function Get-Stamp { 'stamp' }
        function Get-HostWindows { [pscustomobject]@{ Handle = 5; Title = 'SubZeroDev.WindowManager panel 1' } }
        function Get-TaskbarProbeBadgeText { $badges }
        function Save-Screen { 'mock.png' }
        function Save-UiaDump { 'mock-uia.json' }
        $script:TraceFailure = $false
        function Get-Process { param($Name, $ErrorAction) [pscustomobject]@{ StartTime = [datetime]'2026-12-19T17:20:00Z' } }
        function Get-HostLogLines { param($Since)
            Assert-Equal $Since ([DateTimeOffset][datetime]'2026-12-19T17:20:00Z') 'trace failures are scoped to this host lifetime'
            if ($script:TraceFailure) { [pscustomobject]@{ Message = 'TaskbarTraceFailed: There is not enough space on the disk.' } }
        }
        function Add-Observation { param($Gate, $Check, $Verdict, $Detail, $Evidence)
            Assert-Equal $Verdict $(if ($script:TraceFailure) { 'Inconclusive' } else { 'Pass' }) "taskbar entry point: $Detail"
            Assert-Equal @($Evidence).Count 11 'log, final screenshot, four paired badge captures and trace'
        }
        Invoke-ProbeTaskbarTransport -Mode Host -TracePath (Join-Path $scratch 'trace')
        Assert-Equal ([WmAcc]::Closed) 42 'close the GUI window, not the console'
        $script:TraceFailure = $true
        Invoke-ProbeTaskbarTransport -Mode Host -TracePath (Join-Path $scratch 'trace')
    }
    finally { Remove-Item -LiteralPath $scratch -Recurse -Force }
}
Pass 'Taskbar entry point selects the native GUI window and records badges before closing.'

# Run the jump-list entry point against mocked OS boundaries. A committed list
# without a fresh receipt must fail; neither an existing file nor UI text suffices.
& {
    . (Join-Path $modules 'Probes.ps1')
    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('wm-jumplist-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($scratch) | Out-Null
    $script:Acc = @{ Install = $scratch; Results = $scratch; Stage = 'replacement-run'; Fixtures = (New-Object Collections.ArrayList) }
    $script:JumpLaunch = $false
    $script:JumpLayout = 0
    function Start-Process {
        param($FilePath, $ArgumentList, [switch]$PassThru, $WindowStyle)
        Assert-True ($WindowStyle -ne 'Hidden') 'native jump-list window must be visible'
        Assert-True ($ArgumentList -match '^--jump-list "([^"]+)" "([^"]+)" "SubZeroDev.Acceptance.JumpList\.[a-f0-9]+"$') 'unique jump-list fixture arguments'
        $script:JumpReceipt = $Matches[2]
        $p = [pscustomobject]@{ Id = 7; HasExited = $true }
        return $p
    }
    function Get-TopWindows { param($ProcessId, $ClassName)
        Assert-Equal $ClassName 'SubZeroDev.JumpListProbe' 'select the native jump-list window'
        [pscustomobject]@{ Handle = 42 }
    }
    function Wait-Until { param($TimeoutMs, $PollMs, $Condition) & $Condition }
    function Read-SharedLines { param($Path) 'native-jump-list commit=0x0 window-identity=0x00000000 pid=7' }
    function Get-HostWindows { [pscustomobject]@{ Handle = 5; Title = 'SubZeroDev.WindowManager panel' } }
    function Get-UiaItems { param($Handle)
        [pscustomobject]@{Name='WM-ACC-JUMPLIST'; Type='ToolTip'; AutomationId=''; Enabled=$true; Left=1;Top=1;Right=20;Bottom=20;Layout=$script:JumpLayout}
        [pscustomobject]@{Name='WM-ACC-JUMPLIST'; Type='Button'; AutomationId='window'; Enabled=$true; Left=1;Top=1;Right=20;Bottom=20;Layout=$script:JumpLayout}
    }
    function Find-UiaItem { param($Handle, $NameLike)
        $script:JumpName = $NameLike
        [pscustomobject]@{ Name = $NameLike }
    }
    function Get-Center { param($Item)
        if ($Item.Name -like '*WM-ACC-JUMPLIST*') {
            Assert-Equal $Item.Type 'Button' 'jump-list lookup excludes same-name tooltips'
            Assert-Equal $Item.AutomationId 'window' 'jump-list targets the real running-window button'
            Assert-Equal $Item.Layout $script:JumpLayout 'each right click refreshes the button after popup dismissal'
        }
        [pscustomobject]@{ X = 100; Y = 200 }
    }
    function Click-At { param($X, $Y, [switch]$Right)
        if (-not $Right -and $script:JumpLaunch) {
            $targetReceipt = if ($script:JumpName -eq 'WM-ACC custom destination') { $script:JumpReceipt + '.category' } else { $script:JumpReceipt }
            [IO.File]::WriteAllText($targetReceipt, 'native jump-list entry launched')
        }
    }
    function Close-OpenPopups { $script:JumpLayout++ }
    function Wait-PopupOpen { param($TimeoutMs) [pscustomobject]@{ Handle = 9 } }
    function Save-Screen { 'jump.png' }
    function Save-UiaDump { 'jump.json' }
    function Get-Process { param($Name, $ErrorAction) }
    function Add-Observation { param($Gate, $Check, $Verdict, $Detail, $Evidence)
        Assert-Equal $Verdict $(if ($script:JumpLaunch) { 'Pass' } else { 'Fail' }) 'fresh launch receipt required'
        Assert-Equal @($Evidence).Count 4 'native log, UIA, screenshot and receipt retained'
    }
    try {
        Invoke-ProbeJumpListEvidence
        $script:JumpLaunch = $true
        Invoke-ProbeJumpListEvidence
    } finally { Remove-Item -LiteralPath $scratch -Recurse -Force }
}
Pass 'Jump-list entry point requires a fresh native launch receipt after the real menu click.'

# Exercise hover timing and repaint decisions through the actual probe, with no
# windows or input on the development desktop. The first frame is deliberately blank.
& {
    . (Join-Path $modules 'Probes.ps1')
    function Start-FixtureWindow { [pscustomobject]@{ Handle = 42; Title = 'fixture' } }
    function Start-Sleep { param($Seconds, $Milliseconds) }
    function Stop-Fixtures { }
    function Find-UiaItem { [pscustomobject]@{ Left = 10; Top = 10; Right = 110; Bottom = 40 } }
    function Get-Center { [pscustomobject]@{ X = 60; Y = 25 } }
    function Move-MouseTo { $script:Moves++ }
    function Get-HostWindows {
        [pscustomobject]@{ Handle = 5; Title = 'SubZeroDev.WindowManager panel 1'; Left = 0; Top = 700 }
        if ($script:Moves -ge 3 -and $script:Moves -lt 5) { [pscustomobject]@{ Handle = 6; Title = 'preview' } }
    }
    function Wait-Until { param($TimeoutMs, $PollMs, $Condition)
        for ($poll = 0; $poll -lt 3; $poll++) { $result = & $Condition; if ($result) { return $result } }
    }
    function Get-RegionColourRatio { param($Window, $Colour)
        if ([WmAcc]::Posted -eq 0) {
            $script:PaintPolls++
            if ($script:PaintPolls -gt 1 -and $Colour -eq 'Plum') { return 0.2 }
        }
        elseif ($script:Repaint -and $Colour -eq 'DeepSkyBlue') { return 0.2 }
        elseif (-not $script:Repaint -and $Colour -eq 'Plum') { return 0.2 }
        return 0
    }
    function Save-Screen { 'mock.png' }
    function Add-Observation { param($Gate, $Check, $Verdict, $Detail, $Evidence) $script:Observed[$Check] = $Verdict }
    foreach ($repaint in @($true, $false)) {
        $script:Repaint = $repaint; $script:Moves = 0; $script:PaintPolls = 0; $script:Observed = @{}; [WmAcc]::Posted = 0
        Invoke-ProbeHover
        Assert-True ($script:PaintPolls -ge 2) 'hover waits past the initial blank frame'
        Assert-Equal $script:Observed['preview-shows-live-picture'] 'Pass' 'painted frame is required'
        Assert-Equal $script:Observed['preview-updates-while-open'] $(if ($repaint) { 'Pass' } else { 'Fail' }) 'stale thumbnail must fail'
        Assert-Equal $script:Observed['preview-closes'] 'Pass' 'pointer exit closes preview'
    }
    function Start-FixtureWindow { throw 'simulated capture failure' }
    function Send-KeyUp { param($Name) $script:Released = $Name }
    $script:Released = ''
    try { Invoke-ProbeAltTab; throw 'expected simulated failure' }
    catch { Assert-Equal $_.Exception.Message 'simulated capture failure' 'original failure is preserved' }
    Assert-Equal $script:Released 'ALT' 'Alt is released after a probe error'
}
Pass 'Hover entry point waits for paint, rejects stale content and Alt+Tab releases its modifier on error.'

$wins = @(
    [pscustomobject]@{ Handle = 10; Visible = $true }, [pscustomobject]@{ Handle = 20; Visible = $true },
    [pscustomobject]@{ Handle = 99; Visible = $true }, [pscustomobject]@{ Handle = 30; Visible = $true }
)
Assert-Equal (Get-PanelZState -Windows $wins -Panels @(10, 20) -Fixture 99) 'above' 'panels above the fixture'
Assert-Equal (Get-PanelZState -Windows $wins -Panels @(30) -Fixture 99) 'below' 'panel below the fixture'
Assert-Equal (Get-PanelZState -Windows $wins -Panels @(10, 30) -Fixture 99) 'mixed' 'panels on both sides'
Assert-Equal (Get-PanelZState -Windows $wins -Panels @(10) -Fixture 5) 'unknown' 'fixture missing'
Assert-Equal (Get-PanelZState -Windows $wins -Panels @(77) -Fixture 99) 'unknown' 'panel missing'
$hidden = @([pscustomobject]@{ Handle = 10; Visible = $false }, [pscustomobject]@{ Handle = 99; Visible = $true })
Assert-Equal (Get-PanelZState -Windows $hidden -Panels @(10) -Fixture 99) 'hidden' 'panels hidden'
Pass 'Get-PanelZState classifies the panel z-order against a fixture window.'

$settingsText = "{`n  `"theme`": `"dark`",`n  `"activePreset`" : `"subzerodev.default`",`n  `"x`": 1`n}"
$switched = Set-PresetInSettingsText -Text $settingsText -PresetId 'subzerodev.sample-retro'
Assert-True ($switched -match '"activePreset" : "subzerodev.sample-retro"') 'the preset is replaced in place'
Assert-True ($switched -match '"theme": "dark"') 'the rest of the settings is untouched'
Assert-Equal ($switched.Length - $settingsText.Length) ('subzerodev.sample-retro'.Length - 'subzerodev.default'.Length) 'only the preset text changed'
Assert-True ($null -eq (Set-PresetInSettingsText -Text '{"a":1}' -PresetId 'x')) 'no activePreset means no edit'
Pass 'Set-PresetInSettingsText swaps only the activePreset string.'

$records = @(
    [pscustomobject]@{ gate = 'S28'; check = 'winx-real-mouse-x20'; verdict = 'Fail'; detail = '12 of 20'; stage = 'coexistence'; evidence = '' },
    [pscustomobject]@{ gate = 'S31'; check = 'commit'; verdict = 'Pass'; detail = '10 of 10'; stage = 'coexistence'; evidence = '' },
    [pscustomobject]@{ gate = 'S31'; check = 'live-thumbnails'; verdict = 'Inconclusive'; detail = 'look'; stage = 'coexistence'; evidence = '' }
)
$report = Get-AcceptanceReport -Records $records -StillManual @('item one') -Facts @{ Machine = 'Test VM' }
Assert-True ($report -match '\| S28 \| Fail \|') 'failed gate shown as Fail'
Assert-True ($report -match '\| S31 \| Inconclusive \|') 'a gate with an inconclusive check is not shown as Pass'
Assert-True ($report -match 'Still manual') 'report lists the manual items'
Assert-True ($report -match 'Machine: Test VM') 'report lists the facts'
Assert-True ($report -notmatch '\| S31 \| Pass \|') 'no false pass'
Pass 'Get-AcceptanceReport reports honest per-gate verdicts and the manual items.'

Assert-Equal (Get-FixtureFailureReason -ExitCode 1 -HiddenWindows 0 -ErrorText "boom`r`n  at line") 'its process exited with 1; stderr: boom at line' 'exited fixture'
Assert-Equal (Get-FixtureFailureReason -ExitCode $null -HiddenWindows 1 -ErrorText '') 'its window exists but stayed hidden' 'hidden fixture'
Assert-Equal (Get-FixtureFailureReason -ExitCode $null -HiddenWindows 0 -ErrorText $null) 'its process was still running with no window' 'slow fixture'
Assert-Equal (Get-FixtureFailureReason -ExitCode 0 -HiddenWindows 0 -ErrorText ('x' * 400)).Length ('its process exited with 0; stderr: '.Length + 300) 'long stderr is cut'
Pass 'Get-FixtureFailureReason says why a fixture window never appeared.'

Write-Host 'All scripted-acceptance checks passed.'

# ---------------------------------------------------------------- layouts and click points

$shellLayout = Get-Content -Raw -LiteralPath (Join-Path $repo 'content\layouts\subzerodev.shell.json')
$defaultLayout = Get-Content -Raw -LiteralPath (Join-Path $repo 'content\layouts\subzerodev.default.json')
Assert-True (Test-LayoutPlacesPlugin -LayoutJson $shellLayout -Plugin 'subzerodev.running-windows') 'the shell layout places the running-windows plugin'
Assert-True (-not (Test-LayoutPlacesPlugin -LayoutJson $defaultLayout -Plugin 'subzerodev.running-windows')) 'the default layout places no running-windows plugin'
Assert-True (-not (Test-LayoutPlacesPlugin -LayoutJson $shellLayout -Plugin 'subzerodev.desktop-icons')) 'no shipped layout places the desktop icons'
Assert-True (-not (Test-LayoutPlacesPlugin -LayoutJson 'not json' -Plugin 'x')) 'unreadable layout text places nothing'
Pass 'Test-LayoutPlacesPlugin reads what the layouts place.'

$candidates = @(Get-ShippedLayoutCandidates -Install 'C:\Install' -FileName 'subzerodev.shell.json')
Assert-Equal $candidates[0] 'C:\Install\host\content\layouts\subzerodev.shell.json' 'the packaged layout path comes first'
Assert-Equal $candidates[1] 'C:\Install\content\layouts\subzerodev.shell.json' 'the source-checkout layout path is the second choice'
Pass 'Get-ShippedLayoutCandidates names the packaged and the checkout layout paths.'

function New-Win($Handle, $Left, $Top, $Right, $Bottom) { [pscustomobject]@{ Handle = $Handle; Left = $Left; Top = $Top; Right = $Right; Bottom = $Bottom; Visible = $true } }
# The r6 geometry: three 520x340 fixtures, A raised just before B; B's title centre lies inside A.
$wa = New-Win 1 80 100 600 440; $wb = New-Win 2 260 160 780 500; $wc = New-Win 3 440 220 960 560
$stack = @($wa, $wc, $wb)
$centre = [int](($wb.Left + $wb.Right) / 2)
Assert-True (($centre -ge $wa.Left) -and ($centre -lt $wa.Right) -and (($wb.Top + 14) -ge $wa.Top)) 'the old click point is covered by the window above'
$point = Get-ClickablePoint -Window $wb -Windows $stack
Assert-True ($point -ne $null) 'an uncovered title-bar point is found'
Assert-True ($point.X -ge $wb.Left -and $point.X -lt $wb.Right -and $point.Y -ge $wb.Top -and $point.Y -lt $wb.Bottom) 'the point is inside the window'
Assert-True (-not ($point.X -ge $wa.Left -and $point.X -lt $wa.Right -and $point.Y -ge $wa.Top -and $point.Y -lt $wa.Bottom)) 'the point is not under the window above'
$top = Get-ClickablePoint -Window $wa -Windows @($wa, $wb)
Assert-Equal $top.X ([int](($wa.Left + $wa.Right) / 2)) 'a window on top is clicked at its title centre'
$covering = New-Win 9 0 0 2000 2000
Assert-True ((Get-ClickablePoint -Window $wb -Windows @($covering, $wb)) -eq $null) 'a fully covered title bar gives no point'
Pass 'Get-ClickablePoint avoids windows above the target.'

# Exercise every recovery entry point against isolated files and mocked native
# boundaries. The production probe still uses real commands, input and ownership.
& {
    . (Join-Path $modules 'Recovery.ps1')
    $directory = Join-Path ([IO.Path]::GetTempPath()) ('wm-recovery-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($directory) | Out-Null
    $script:Acc = [pscustomobject]@{ DataRoot=$directory; Results=$directory; Install=$directory; Exe='fixture.exe' }
    $script:AccUtf8 = New-Object Text.UTF8Encoding($false)
    $path = Join-Path $directory 'settings.json'
    $bytes = [Text.Encoding]::UTF8.GetBytes("{`r`n  `"schemaVersion`": 1, `"activePreset`": `"subzerodev.default`"`r`n}")
    $before = $env:SUBZERODEV_WM_HOST_EXE
    function Wait-Until { param($Condition,$TimeoutMs,$PollMs) & $Condition }
    function Stop-WindowManager {
        param([switch]$PreserveShellRuntime)
        Assert-True ([bool]$PreserveShellRuntime) 'recovery fixtures retain the registered shell runtime between Guardian starts'
        $script:Live=$false
    }
    function Start-RecoveryGuardian {
        $script:Live=$true; $script:Shell=$false
        $p = [pscustomobject]@{ Id=42; ExitCode=0 }
        $p | Add-Member ScriptMethod WaitForExit { param($Ms) return $true }
        $script:Guardian=$p
        return $p
    }
    function Get-HostLogLines {
        param($Since)
        [pscustomobject]@{ Message='Ctrl+Alt+S invokes host.settings.open.' }
        [pscustomobject]@{ Message='Ctrl+Alt+R invokes host.shell.restoreExplorer.' }
    }
    function Send-Chord {
        param($Modifiers,$Key)
        Assert-Equal ($Modifiers -join '+') 'CTRL+ALT' 'both real command modifiers'
        if ($Key -eq 'R') { $script:Live=$false; $script:Shell=$true }
    }
    function Get-TopWindows { param($ProcessId,$TitleLike) [pscustomobject]@{ Handle=99 } }
    function Set-ForegroundByClick {
        param($Window)
        if (($Window.Handle -eq 99 -and $script:Case -eq 'settings-covered') -or
            ($Window.Handle -eq 77 -and $script:Case -eq 'dialog-covered')) { return $false }
        $script:RecoveryForeground=$Window.Handle
        return $true
    }
    function Find-UiaItem {
        param($Handle,$NameLike)
        Assert-Equal $script:RecoveryForeground $Handle 'real recovery input requires its window in foreground'
        [pscustomobject]@{ Left=0; Right=10; Top=0; Bottom=10; Name=$NameLike }
    }
    function Get-Center { param($Rect) $script:Clicked=$Rect.Name; [pscustomobject]@{ X=5; Y=5 } }
    function Click-At { param($X,$Y) if ($script:Clicked -eq 'Use as my shell') { $script:Registered=$false } }
    function Get-ShellRegistration { if ($script:Registered) { 'SubZeroDev.WindowManager.exe --mode replacement' } else { 'explorer.exe' } }
    function Get-HostProcessIds { if ($script:Live) { 43 } }
    function Invoke-Guardian { param($Arguments,$Label) $script:Registered=$true; [pscustomobject]@{ ExitCode=0 } }
    function Test-ExplorerShell { return ($script:Shell -and $script:Case -ne 'no-shell') }
    function Stop-Process { param($Id,[switch]$Force) $script:Live=$false; $script:Shell=$true; $script:Guardian.ExitCode=3 }
    function Get-RecoveryDialog { param($GuardianId) if ($script:Case -ne 'missing-dialog') { [pscustomobject]@{ Handle=77 } } }
    function Save-Screen { param($Name) return $Name }
    function Save-UiaDump { param($Handle,$Name) return $Name }
    function Add-Observation { param($Gate,$Check,$Verdict,$Detail,$Evidence) $script:RecoveryVerdicts[$Check]=$Verdict }
    function Send-KeyDown { param($Name) Assert-Equal $Name SHIFT 'native held key'; $script:Held=$true }
    function Send-KeyUp { param($Name) Assert-Equal $Name SHIFT 'released key'; $script:Held=$false }
    function Start-Process {
        param($FilePath,$WorkingDirectory,$ArgumentList,[switch]$PassThru,$WindowStyle)
        $missing = $ArgumentList -like '*--take-over*'
        if ($missing) { Assert-True (-not (Test-Path -LiteralPath $env:SUBZERODEV_WM_HOST_EXE)) 'missing host really absent' }
        else { Assert-True $script:Held 'Shift is held while Guardian enters' }
        $p = [pscustomobject]@{ ExitCode=$(if ($missing) { if ($script:Case -eq 'wrong-missing-exit') { 0 } else { 4 } } else { 0 }); ThrowOnWait=($script:Case -eq 'shift-error' -and -not $missing) }
        $p | Add-Member ScriptMethod WaitForExit { param($Ms) if ($this.ThrowOnWait) { throw 'shift wait failed' }; return $true }
        return $p
    }
    try {
        foreach ($case in @('normal','settings-covered','dialog-covered','missing-dialog','no-shell','wrong-missing-exit','shift-error')) {
            $script:Case=$case; $script:Registered=$true; $script:Held=$false; $script:Shell=$false
            $script:RecoveryForeground=0
            $script:RecoveryVerdicts=@{}
            [IO.File]::WriteAllBytes($path,$bytes)
            $env:SUBZERODEV_WM_HOST_EXE='original-host-override'
            $errorText=$null
            try { Invoke-ProbeRecovery } catch { $errorText=$_.Exception.Message }
            if ($case -eq 'normal') {
                Assert-True (-not $errorText) "normal recovery entry point: $errorText"
                Assert-Equal $script:RecoveryVerdicts.Count 5 'all five real paths observed'
                Assert-True (-not @($script:RecoveryVerdicts.Values | Where-Object { $_ -ne 'Pass' }).Count) 'all five checks pass only on matching native boundaries'
            } else { Assert-True $errorText "recovery rejects $case" }
            Assert-Equal ([Convert]::ToBase64String([IO.File]::ReadAllBytes($path))) ([Convert]::ToBase64String($bytes)) 'settings restored byte for byte after every outcome'
            Assert-Equal $env:SUBZERODEV_WM_HOST_EXE 'original-host-override' 'host override restored after every outcome'
            Assert-True (-not $script:Held) 'Shift released even when waiting throws'
        }
    } finally {
        $env:SUBZERODEV_WM_HOST_EXE=$before
        Remove-Item -LiteralPath $directory -Recurse -Force
    }
}
Pass 'Recovery entry point rejects failed ownership, missing dialogs and wrong exits, and restores settings, environment and held keys.'

& {
    $chord = $asts[(Join-Path $modules 'Common.ps1')].Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Send-Chord' }, $true)
    Invoke-Expression $chord.Extent.Text
    function Start-Sleep { param($Milliseconds) }
    function Send-KeyDown { param($Name) $script:Keys += "down:$Name"; if ($script:Failure -eq 'second-down' -and $Name -eq 'ALT') { throw 'native key-down error' } }
    function Send-KeyTap { param($Name) $script:Keys += "tap:$Name"; if ($script:Failure -eq 'tap') { throw 'native tap error' } }
    function Send-KeyUp { param($Name) $script:Keys += "up:$Name"; if ($script:Failure -eq 'release' -and $Name -eq 'ALT') { throw 'native release error' } }
    foreach ($failure in @('tap','second-down','release','none')) {
        $script:Failure=$failure; $script:Keys=@(); $message=$null
        try { Send-Chord @('CTRL','ALT') 'R' } catch { $message=$_.Exception.Message }
        Assert-Equal (($script:Keys | Select-Object -Last 2) -join ',') 'up:ALT,up:CTRL' 'all attempted modifiers released despite input errors'
        if ($failure -eq 'none') { Assert-True (-not $message) 'successful chord returns normally' }
        else { Assert-True ($message -like 'native * error') 'original input error reported' }
    }
}
Pass 'Actual Send-Chord releases all attempted modifiers after key-down, tap and release errors.'

& {
    $selector = $asts[(Join-Path $modules 'Common.ps1')].Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Find-OverviewWindowButton' }, $true)
    Invoke-Expression $selector.Extent.Text
    function Get-UiaItems {
        @(
            [pscustomobject]@{ Type='Text'; Name='WM-ACC-OTHER-DESKTOP'; AutomationId=''; Left=500; Top=370; Right=670; Bottom=390 },
            [pscustomobject]@{ Type='Button'; Name='Go to window'; AutomationId='go'; Left=200; Top=440; Right=440; Bottom=470 },
            [pscustomobject]@{ Type='Button'; Name='Go to window'; AutomationId='go'; Left=470; Top=440; Right=710; Bottom=470 },
            [pscustomobject]@{ Type='Text'; Name='WM-ACC-OTHER-DESKTOP'; AutomationId='Label'; Left=490; Top=445; Right=690; Bottom=465 }
        )
    }
    $button = Find-OverviewWindowButton 1 'WM-ACC-OTHER-DESKTOP'
    Assert-Equal $button.Left 470 'desktop activation selects the containing button, not thumbnail text or another window button'
    Assert-True (-not (Find-OverviewWindowButton 1 'missing')) 'missing activation target stays missing'
}
Pass 'Other-desktop selector targets the actual Go to window button.'

& {
    . (Join-Path $modules 'Lifetimes.ps1')
    function Test-Path { param($LiteralPath) $true }
    function Read-SharedLines { $script:LifetimeLines }
    $good = @{ ObserverPid=77; Revision=4; Stale=$false; Windows=@(
        @{ Hwnd=100; ProcessId=88; WindowKey='first' }, @{ Hwnd=200; ProcessId=88; WindowKey='second' }
    ) }
    $line = $good | ConvertTo-Json -Depth 6 -Compress
    $script:LifetimeLines=@($line)
    Assert-Equal (Read-LifetimeSnapshot 'feed' 100 200 88 77).FirstKey 'first' 'actual snapshot matches native HWNDs and producer PID'
    Assert-True (-not (Read-LifetimeSnapshot 'feed' 100 200 99)) 'another process cannot qualify'
    Assert-True (-not (Read-LifetimeSnapshot 'feed' 100 200 88 99)) 'another observer cannot qualify'
    foreach ($case in @('stale','removed','duplicate-keys','duplicate-window')) {
        $changed = $line | ConvertFrom-Json
        switch ($case) {
            stale { $changed.Stale=$true }
            removed { $changed.Windows=@($changed.Windows[0]) }
            duplicate-keys { $changed.Windows[1].WindowKey='first' }
            duplicate-window { $changed.Windows=@($changed.Windows[0],$changed.Windows[0]) }
        }
        $script:LifetimeLines=@($line,($changed | ConvertTo-Json -Depth 6 -Compress))
        Assert-True (-not (Read-LifetimeSnapshot 'feed' 100 200 88)) "latest $case cannot fall back to an old good snapshot"
    }
}
Pass 'Window-lifetime snapshots reject stale, missing, duplicate and foreign native identities.'

& {
    . (Join-Path $modules 'Lifetimes.ps1')
    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('wm-lifetimes-' + [guid]::NewGuid().ToString('N'))
    $script:Acc = @{ Install=$scratch; DataRoot=(Join-Path $scratch 'data'); Results=(Join-Path $scratch 'results'); Fixtures=(New-Object Collections.ArrayList) }
    $script:AccUtf8 = New-Object Text.UTF8Encoding($false)
    $source = Join-Path $scratch 'notification-fixture\probe\window-lifetimes'
    $layout = Join-Path $script:Acc.DataRoot 'layouts\subzerodev.default.json'
    foreach ($directory in @($source,(Split-Path $layout -Parent),$script:Acc.Results)) { [IO.Directory]::CreateDirectory($directory) | Out-Null }
    [IO.File]::WriteAllText((Join-Path $source 'WindowLifetimeProbe.exe'),'mock')
    $bytes = [Text.Encoding]::UTF8.GetBytes('{"panels":[{"zones":{"end":[]}}]}')
    function Stop-WindowManager {
        param([switch]$PreserveShellRuntime)
        Assert-True ([bool]$PreserveShellRuntime) 'window-lifetime fixture cleanup retains the shell runtime for restart'
    }
    function Restart-AcceptanceShell { $script:Restarts++ }
    function Get-HostProcessIds { if ($script:LifetimeCase -eq 'host-changed' -and $script:ObserverRestarted) { 2 } else { 1 } }
    function Start-Process {
        param($FilePath,$WorkingDirectory,$ArgumentList,[switch]$PassThru)
        $state = @{ phase='initial'; first=100; second=200; original=100; pid=88 }
        [IO.File]::WriteAllText((Join-Path $script:Acc.Results 'window-lifetimes-state.json'), ($state | ConvertTo-Json))
        $process=[pscustomobject]@{ Id=88 }
        $process | Add-Member ScriptMethod WaitForExit { param($Milliseconds) $true }
        return $process
    }
    function Stop-Process { param($Id,[switch]$Force) Assert-Equal $Id 77 'only observer worker is killed'; $script:ObserverRestarted=$true }
    function Start-Sleep { param($Milliseconds) }
    function Read-SharedLines {
        $first='first'
        if ($script:Reused -and $script:LifetimeCase -ne 'same-key') { $first='new-first' }
        if ($script:ObserverRestarted -and $script:LifetimeCase -eq 'restart-key-changed') { $first='wrong-restart-key' }
        $observer=77; if ($script:ObserverRestarted) { $observer=78 }
        $record=@{ ObserverPid=$observer; Revision=4; Stale=$false; Windows=@(
            @{ Hwnd=100; ProcessId=88; WindowKey=$first }, @{ Hwnd=200; ProcessId=88; WindowKey='second' }
        ) }
        $record | ConvertTo-Json -Depth 6 -Compress
    }
    function Wait-Until {
        param($TimeoutMs,$PollMs,$Condition)
        if ($TimeoutMs -eq 195000) {
            $script:Reused=$true
            $phase='reused'; if ($script:LifetimeCase -eq 'exhausted') { $phase='exhausted' }
            $state=@{ phase=$phase; first=100; second=200; original=100; pid=88 }
            [IO.File]::WriteAllText((Join-Path $script:Acc.Results 'window-lifetimes-state.json'),($state | ConvertTo-Json))
        }
        & $Condition
    }
    function Add-Observation { param($Gate,$Check,$Verdict,$Detail,$Evidence) $script:LifetimeVerdicts[$Check]=$Verdict }
    try {
        foreach ($case in @('normal','restart-key-changed','host-changed','same-key','exhausted')) {
            $script:LifetimeCase=$case; $script:ObserverRestarted=$false; $script:Reused=$false; $script:Restarts=0; $script:LifetimeVerdicts=@{}
            [IO.File]::WriteAllBytes($layout,$bytes)
            $settings = Join-Path $script:Acc.DataRoot 'settings.json'
            $settingsBytes = [Text.Encoding]::UTF8.GetBytes("{`r`n  `"schemaVersion`": 1, `"plugins`": {`"unrelated`": {`"enabled`": true}}`r`n}")
            if ($case -eq 'normal') { Remove-Item -LiteralPath $settings -Force -ErrorAction SilentlyContinue }
            else { [IO.File]::WriteAllBytes($settings,$settingsBytes) }
            $data=Join-Path $script:Acc.DataRoot 'plugin-data\acceptance.window-lifetimes'
            # The observer creates its own data directory during plugin startup.
            function Restart-AcceptanceShell {
                $script:Restarts++
                if ($script:Restarts -eq 1) {
                    $enabled = Get-Content (Join-Path $script:Acc.DataRoot 'settings.json') -Raw | ConvertFrom-Json
                    Assert-True $enabled.plugins.'acceptance.window-lifetimes'.enabled 'user observer is explicitly enabled before host restart'
                    [IO.Directory]::CreateDirectory((Join-Path $script:Acc.DataRoot 'plugin-data\acceptance.window-lifetimes')) | Out-Null
                    [IO.File]::WriteAllText((Join-Path $script:Acc.DataRoot 'plugin-data\acceptance.window-lifetimes\windows.jsonl'),'mock feed')
                }
            }
            $errorText=$null
            try { Invoke-ProbeWindowLifetimes } catch { $errorText=$_.Exception.Message }
            if ($case -eq 'normal') {
                Assert-True (-not $errorText) "normal lifetime entry point: $errorText"
                Assert-Equal $script:LifetimeVerdicts['native-hwnd-reuse-new-key'] Pass 'actual reused handle with new key qualifies'
            } elseif ($case -eq 'exhausted') {
                Assert-True (-not $errorText) 'allocation exhaustion is recorded explicitly'
                Assert-Equal $script:LifetimeVerdicts['native-hwnd-reuse-new-key'] Inconclusive 'no actual reuse cannot pass'
            } elseif ($case -eq 'same-key') {
                Assert-Equal $script:LifetimeVerdicts['native-hwnd-reuse-new-key'] Fail 'same key after handle reuse fails'
            } else { Assert-True $errorText "entry point rejects $case" }
            Assert-Equal ([Convert]::ToBase64String([IO.File]::ReadAllBytes($layout))) ([Convert]::ToBase64String($bytes)) 'layout restored byte for byte'
            if ($case -eq 'normal') { Assert-True (-not (Test-Path -LiteralPath $settings)) 'absent settings restored' }
            else { Assert-Equal ([Convert]::ToBase64String([IO.File]::ReadAllBytes($settings))) ([Convert]::ToBase64String($settingsBytes)) 'settings restored byte for byte' }
            Assert-True (-not (Test-Path -LiteralPath (Join-Path $script:Acc.DataRoot 'plugins\acceptance.window-lifetimes'))) 'fixture plugin removed'
            Assert-True (-not (Test-Path -LiteralPath $data)) 'fixture data removed after copying evidence'
            Assert-Equal $script:Restarts 2 'normal shell restored after every result'
            Assert-Equal ([IO.File]::ReadAllText((Join-Path $script:Acc.Results 'window-lifetimes-control.txt'))) stop 'native windows told to stop'
        }
    } finally { Remove-Item -LiteralPath $scratch -Recurse -Force }
}
Pass 'Window-lifetime entry point checks native reuse and worker continuity and restores the shell after success, failure and exhaustion.'

# Exercise the real switch-probe entry point with only OS/input boundaries mocked.
& {
    . (Join-Path $modules 'Notifications.ps1')
    function Get-ItemPropertyValue {
        param($Path,$Name,$ErrorAction)
        if ($null -eq $script:SwitchValue) { throw 'Property ToastEnabled does not exist at path.' }
        return $script:SwitchValue
    }
    function Get-Item {
        param($LiteralPath,$ErrorAction)
        $key = [pscustomobject]@{}
        $key | Add-Member ScriptMethod GetValue { param($Name,$Default) return $script:SwitchValue }
        return $key
    }
    function Set-ItemProperty { param($Path,$Name,$Value,$Type) $script:SwitchValue=$Value }
    function Remove-ItemProperty { param($Path,$Name,$ErrorAction) $script:SwitchValue=$null }
    function Restart-AcceptanceShell { $script:SwitchRestarts++ }
    function Send-Chord { param($Modifier,$Key) }
    function Wait-PopupOpen { param($TimeoutMs) return [pscustomobject]@{ Handle=9 } }
    function Wait-Until {
        param($TimeoutMs,$Condition)
        for ($poll=0; $poll -lt 3; $poll++) {
            $value = & $Condition
            if ($value) { return $value }
        }
    }
    function Find-UiaItem {
        param($Handle,$NameLike)
        if ($NameLike -eq 'Notifications are switched off for your account.') { return $script:SwitchReportsOff }
        if ($NameLike -eq 'Clear all notifications') {
            $script:CentreReads++
            # Opening the popup precedes the asynchronous history response.
            return $script:CentreReads -gt 1 -and ($null -eq $script:SwitchValue -or $script:SwitchValue -eq 1)
        }
        throw "Unexpected switch UI query: $NameLike"
    }
    function Save-Screen { param($Name) return "$Name.png" }
    function Save-UiaDump { param($Handle,$Name) return "$Name.json" }
    function Close-OpenPopups { }
    function Add-Observation { param($Gate,$Check,$Verdict,$Detail,$Evidence) $script:SwitchVerdicts[$Check]=$Verdict }
    foreach ($original in @($null,1)) {
        foreach ($reportsOff in @($true,$false)) {
            $script:SwitchValue=$original; $script:SwitchReportsOff=$reportsOff; $script:SwitchRestarts=0; $script:SwitchVerdicts=@{}; $script:CentreReads=0
            $failure=$null
            try { Invoke-ProbeNotificationSwitch } catch { $failure=$_.Exception.Message }
            Assert-Equal $script:SwitchValue $original 'account switch is restored, including its absent default'
            Assert-Equal $script:SwitchRestarts 2 'normal notification worker restored even after failure'
            if ($reportsOff) {
                Assert-True (-not $failure) "switch entry point succeeds: $failure"
                Assert-Equal $script:SwitchVerdicts['account-switch-off-is-observed'] Pass 'actual switched-off UI required'
                Assert-Equal $script:SwitchVerdicts['account-switch-restored'] Pass 'enabled centre required after restore'
            } else {
                Assert-True $failure 'missing switched-off UI fails'
                Assert-Equal $script:SwitchVerdicts['account-switch-off-is-observed'] Fail 'wrong UI cannot qualify switch'
            }
        }
    }
}
Pass 'Notification switch entry point checks production UI and restores explicit and default settings after success or failure.'

& {
    . (Join-Path $modules 'Extended.ps1')
    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('wm-shell-role-' + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($scratch) | Out-Null
    $script:Acc = @{ Install=$scratch; Results=$scratch }
    function Test-Path { param($LiteralPath) $true }
    function Start-FixtureWindow { [pscustomobject]@{ Handle=123; ProcessId=88 } }
    function Stop-WindowManager {
        param([switch]$PreserveShellRuntime)
        Assert-True ([bool]$PreserveShellRuntime) 'native cloaking fixture retains the registered shell runtime'
    }
    function Get-Process { param($Name,$ErrorAction) }
    function Stop-Fixtures { $script:CloakCleaned++ }
    function Restart-AcceptanceShell { $script:CloakRestarted++ }
    function Add-Observation { param($Gate,$Check,$Status,$Detail,$Evidence) $script:CloakStatus=$Status }
    function Start-Process {
        param($FilePath,$WorkingDirectory,$ArgumentList,$WindowStyle,[switch]$PassThru)
        Assert-True ($ArgumentList -like '123 88 *') 'real target identity is passed to the native fixture'
        $result = @{ passed=$true; restored=$true; supported=$true; probePid=77; hookPid=77; shellPid=77; shellRuntime=$false; targetPid=88; expectedPid=88; before=0; during=1; after=0; setResult=0; restoreResult=0 }
        switch ($script:CloakCase) {
            broker { $result.shellPid=66; $result.shellRuntime=$true }
            foreign { $result.shellPid=66 }
            hook { $result.hookPid=66 }
            probe { $result.probePid=66 }
            denied { $result.supported=$false; $result.setResult=-2147024891; $result.during=-1 }
            identity { $result.targetPid=99 }
            restore { $result.after=1 }
            unreadable { $result.restored=$false }
            hresult { $result.supported=$false; $result.setResult=-2147024809 }
        }
        [IO.File]::WriteAllText((Join-Path $scratch 'shell-role-cloaking.json'), ($result | ConvertTo-Json))
        $process=[pscustomobject]@{ Id=77; HasExited=$true; ExitCode=0 }
        $process | Add-Member ScriptMethod WaitForExit { param($Timeout) $true }
        $process
    }
    try {
        foreach ($case in 'supported','denied','broker','foreign','hook','probe','identity','restore','unreadable','hresult') {
            $script:CloakCase=$case; $script:CloakCleaned=0; $script:CloakRestarted=0
            Invoke-ProbeShellRoleCloaking
            Assert-Equal $script:CloakStatus $(if ($case -in 'supported','denied','broker') { 'Pass' } else { 'Fail' }) "native shell-role $case verdict"
            Assert-Equal $script:CloakCleaned 1 'fixture cleanup always runs'
            Assert-Equal $script:CloakRestarted 1 'normal shell always returns'
        }
    } finally { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $scratch -Recurse -Force }
}
Pass 'Shell-role entry point requires matching native identities, a supported transition or access denial, and verified restoration.'

& {
    . (Join-Path $modules 'Extended.ps1')
    foreach ($name in 'Test-AcceptanceShellRuntime','Release-AcceptanceShellRuntime') {
        $definition = $asts[(Join-Path $modules 'Common.ps1')].Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true)
        if (-not $definition) { throw "Missing runtime helper: $name" }
        Invoke-Expression $definition.Extent.Text
    }
    function Get-HostProcessIds { 77 }
    function Get-Process {
        param($Name,$Id,$ErrorAction)
        if ($Id -eq 66) {
            $runtime = [pscustomobject]@{ Id=66; MainModule=[pscustomobject]@{ FileName=$script:RuntimeImage }; SessionId=$script:RuntimeSession }
            $runtime | Add-Member ScriptMethod WaitForExit { param($Timeout) $script:RuntimeWaited=$Timeout; return $true }
            return $runtime
        }
        if ($script:FolderStarted) { [pscustomobject]@{ Id=88; ProcessName='explorer' } }
    }
    function Get-TopWindows {
        param($ClassName)
        if ($script:FolderStarted) { [pscustomobject]@{ Handle=99; ProcessId=88 } }
    }
    function Send-Chord {
        param($Modifiers,$Key)
        Assert-Equal ($Modifiers -join ',') WIN 'real Windows modifier'
        Assert-Equal $Key E 'real Explorer shortcut'
        $script:FolderStarted=$true
        if ($script:FolderCase -in 'takeover','runtime-takeover') { [WmAcc]::ShellOwner=88 }
    }
    function Wait-Until { param($TimeoutMs,$Condition) & $Condition }
    function Stop-Process {
        param($Id,$InputObject,[switch]$Force,$ErrorAction)
        if ($InputObject) { $script:RuntimeReleased=$InputObject.Id } else { $script:FolderStopped=$Id }
    }
    function Save-Screen { param($Name) "$Name.png" }
    function Save-UiaDump { param($Handle,$Name) "$Name.json" }
    function Add-Observation { param($Gate,$Check,$Verdict,$Detail,$Evidence) $script:FolderVerdict=$Verdict }
    foreach ($case in 'normal','takeover','runtime','runtime-takeover','untrusted','other-session') {
        $script:FolderCase=$case; $script:FolderStarted=$false; $script:FolderStopped=0; $script:FolderVerdict=''
        $script:RuntimeImage=Join-Path ([Environment]::GetFolderPath('Windows')) 'System32/ShellAppRuntime.exe'
        $script:RuntimeSession=[Diagnostics.Process]::GetCurrentProcess().SessionId
        if ($case -eq 'untrusted') { $script:RuntimeImage='C:\Temp\ShellAppRuntime.exe' }
        if ($case -eq 'other-session') { $script:RuntimeSession++ }
        [WmAcc]::ShellOwner=$(if ($case -in 'normal','takeover') { 77 } else { 66 }); [WmAcc]::Closed=0
        $failure=$null
        try { Invoke-ProbeFolderWindow } catch { $failure=$_.Exception.Message }
        if ($case -in 'untrusted','other-session') {
            Assert-True ([bool]$failure) "untrusted runtime $case cannot qualify"
            Assert-True (-not $script:FolderStarted) 'foreign shell is rejected before sending input'
            continue
        }
        Assert-Equal $script:FolderVerdict $(if ($case -in 'normal','runtime') { 'Pass' } else { 'Fail' }) "folder $case verdict"
        Assert-Equal ([WmAcc]::Closed) 99 'only introduced folder closes'
        Assert-Equal $script:FolderStopped 88 'only introduced Explorer process stops'
        Assert-Equal ([bool]$failure) ($case -in 'takeover','runtime-takeover') 'a second shell cannot pass'
    }
    foreach ($case in 'runtime','untrusted','other-session','legacy','absent') {
        $script:RuntimeImage=Join-Path ([Environment]::GetFolderPath('Windows')) 'System32/ShellAppRuntime.exe'
        $script:RuntimeSession=[Diagnostics.Process]::GetCurrentProcess().SessionId
        if ($case -eq 'untrusted') { $script:RuntimeImage='C:\Temp\ShellAppRuntime.exe' }
        if ($case -eq 'other-session') { $script:RuntimeSession++ }
        [WmAcc]::ShellOwner=$(if ($case -eq 'absent') { 0 } elseif ($case -eq 'legacy') { 77 } else { 66 })
        $script:RuntimeReleased=0; $script:RuntimeWaited=0
        Release-AcceptanceShellRuntime
        Assert-Equal $script:RuntimeReleased $(if ($case -eq 'runtime') { 66 } else { 0 }) "only the trusted owning runtime is released: $case"
        Assert-Equal $script:RuntimeWaited $(if ($case -eq 'runtime') { 10000 } else { 0 }) "runtime exit is awaited: $case"
    }
}
Pass 'Folder entry point requires actual Explorer identity and unchanged shell ownership, with cleanup after success or failure.'
. (Join-Path $PSScriptRoot 'Test-InitialViewsReadiness.ps1')
. (Join-Path $PSScriptRoot 'Test-FreshSignIn.ps1')
. (Join-Path $PSScriptRoot 'Test-NativeNotificationAcceptance.ps1')
# A fresh runspace prevents earlier probes' imports from hiding a relocated
# hook's missing dependencies.
$powerCheck = [PowerShell]::Create()
try {
    $null = $powerCheck.AddScript({
        param($tools, $modules)
        . (Join-Path $tools 'tests/Test-PowerAcceptance.ps1')
    }).AddArgument($tools).AddArgument($modules)
    $powerCheck.Invoke() | Write-Output
    if ($powerCheck.HadErrors) { throw ($powerCheck.Streams.Error | Out-String) }
} finally { $powerCheck.Dispose() }
