# Execute the relocated hook and the generated worker against isolated files and
# mocked desktop/task APIs. Never registers a task or sends input on this machine.
& {
    $ErrorActionPreference='Stop'
    $powerScratch=Join-Path ([IO.Path]::GetTempPath()) ('wm-power-test-' + [guid]::NewGuid().ToString('N'))
    $originalLocal=$env:LOCALAPPDATA
    $env:LOCALAPPDATA=$powerScratch
    $install=Join-Path $powerScratch 'WindowManager-acceptance'
    [IO.Directory]::CreateDirectory((Join-Path $install 'acceptance')) | Out-Null
    [IO.Directory]::CreateDirectory((Join-Path $install 'scenario-suite')) | Out-Null
    $hook=Join-Path $powerScratch 'relocated.hook.ps1'
    Copy-Item -LiteralPath (Join-Path $tools 'automation/power.ps1') -Destination $hook
    Copy-Item -LiteralPath (Join-Path $modules 'Power.ps1') -Destination (Join-Path $install 'acceptance/Power.ps1')
    Copy-Item -LiteralPath (Join-Path $modules 'Extended.ps1') -Destination (Join-Path $install 'acceptance/Extended.ps1')
    'function Get-AcceptanceSessionFlag { $global:wmPowerTest.FlagReads++; if ($global:wmPowerTest.FlagReads -eq 1 -or $global:wmPowerTest.NeverLocks) {return 1}; return 0 }' |
        Add-Content -LiteralPath (Join-Path $install 'acceptance/Power.ps1')
    foreach ($name in 'Probes','Recovery','FreshSignIn') { '# Mock APIs are in Common.' | Set-Content (Join-Path $install "acceptance/$name.ps1") }
    @'
$script:AccUtf8=New-Object Text.UTF8Encoding($false)
function Assert-DisposableVm { param([switch]$Acknowledged) if (-not $Acknowledged) {throw 'Missing VM acknowledgement.'} }
function Test-ExplorerShell { return $true }
function Get-HostProcessIds {}
function Get-ShellRegistration { return $null }
function Invoke-SignInRegistration { param($Mode) $global:wmPowerTest.Events.Add("registration:$Mode") }
function Start-RecoveryGuardian { $global:wmPowerTest.Events.Add('guardian') }
function Close-OpenPopups {}
function Get-HostWindows { [pscustomobject]@{Title='SubZeroDev.WindowManager panel';Handle=50} }
function Find-UiaItem {
    param($Handle,$NameLike)
    if ($global:wmPowerTest.FocusLost -and $Handle -eq 51) {return}
    if ($global:wmPowerTest.NoConfirmation -and $NameLike -like '*now?*') {return}
    if ($Handle -eq 51) {
        $clicks=@($global:wmPowerTest.Events | Where-Object { $_ -eq 'click' }).Count
        if ($clicks -eq 1 -and $global:wmPowerTest.DelayMenu) {
            $global:wmPowerTest.MenuReads++
            if ($global:wmPowerTest.MenuReads -lt 3) { return }
        }
        if ($clicks -ge 2 -and $global:wmPowerTest.DelayConfirm) {
            if ($NameLike -like '*now?*') { $global:wmPowerTest.ConfirmReads++; if ($global:wmPowerTest.ConfirmReads -lt 3) { return } }
            if ($NameLike -eq 'Cancel' -and $global:wmPowerTest.ConfirmReads -lt 4) { return }
        }
    }
    [pscustomobject]@{Name=$NameLike}
}
function Get-Center { param($Item) [pscustomobject]@{X=100;Y=200} }
function Click-At { param($X,$Y) $global:wmPowerTest.Events.Add('click') }
function Wait-PopupOpen { param($TimeoutMs) [pscustomobject]@{Handle=51} }
function Wait-Until { param($TimeoutMs,$Condition) foreach ($poll in 1..5) { $result=& $Condition; if ($result) { return $result } } }
function Save-Screen { param($Name) return $Name }
function Save-UiaDump { param($Handle,$Name) return $Name }
function Get-AcceptanceSignInIdentity { [pscustomobject]@{sid='SID';logon='1234';boot='old'} }
function Add-Observation { param($Gate,$Check,$Verdict,$Detail,$Evidence) $global:wmPowerTest.Events.Add("observation:$Check`:$Verdict") }
'@ | Set-Content -LiteralPath (Join-Path $install 'acceptance/Common.ps1') -Encoding UTF8
    @'
function Write-AcceptanceSummary { param($Results,$OutputPath,$Step,[switch]$RequireSuccess) $global:wmPowerTest.Final=[bool]$RequireSuccess }
'@ | Set-Content -LiteralPath (Join-Path $install 'scenario-suite/summary.ps1') -Encoding UTF8
    function New-ScheduledTaskPrincipal { param($UserId,$LogonType,$RunLevel) if ($LogonType -ne 'Interactive' -or $RunLevel -ne 'Limited') {throw 'Unsafe task principal.'}; return 'principal' }
    function New-ScheduledTaskSettingsSet { param($ExecutionTimeLimit,[switch]$AllowStartIfOnBatteries,[switch]$DontStopIfGoingOnBatteries) return 'settings' }
    function New-ScheduledTaskAction { param($Execute,$Argument) [pscustomobject]@{Execute=$Execute;Argument=$Argument} }
    function Register-ScheduledTask { param($TaskName,$Action,$Principal,$Settings) $global:wmPowerTest.Task=$Action; $global:wmPowerTest.Events.Add('register') }
    function Start-ScheduledTask {
        param($TaskName)
        # A newly started interactive process can dismiss an already open popup.
        $global:wmPowerTest.FocusLost=@($global:wmPowerTest.Events | Where-Object { $_ -eq 'click' }).Count -gt 0
        $global:wmPowerTest.Events.Add('start')
        if (-not $global:wmPowerTest.NoWorker) { [IO.File]::WriteAllText((Join-Path $output 'power-worker-ready'),'ready') }
    }
    function Unregister-ScheduledTask {
        param($TaskName,[switch]$Confirm)
        if ($TaskName -eq 'mock' -and -not (Test-Path -LiteralPath (Join-Path $output 'transition-go'))) { $global:wmPowerTest.EarlyUnregister=$true }
        $global:wmPowerTest.Events.Add('unregister')
    }
    function Start-Sleep {
        param($Milliseconds)
        # Release only after the actual generated worker has entered its wait.
        [IO.File]::WriteAllText((Join-Path $output 'transition-go'),'go')
    }
    try {
        foreach ($case in 'signout','restart','shutdown','delayed-menu','delayed-confirmation','missing-confirmation','missing-worker','lock','never-locks','final') {
            $global:wmPowerTest=[pscustomobject]@{Events=(New-Object 'Collections.Generic.List[string]');Task=$null;FocusLost=$false;NoWorker=($case -eq 'missing-worker');NoConfirmation=($case -eq 'missing-confirmation');Final=$false;FlagReads=0;NeverLocks=($case -eq 'never-locks');DelayMenu=($case -eq 'delayed-menu');DelayConfirm=($case -eq 'delayed-confirmation');MenuReads=0;ConfirmReads=0;EarlyUnregister=$false}
            $id=if($case -in 'missing-confirmation','missing-worker','delayed-menu','delayed-confirmation') {'power-signout'} elseif($case -eq 'never-locks') {'power-lock'} else {'power-' + $case}
            $output=Join-Path $powerScratch $case
            [IO.Directory]::CreateDirectory($output) | Out-Null
            $failure=$null
            try { & $hook -Context ([pscustomobject]@{Step=[pscustomobject]@{Id=$id};OutputPath=$output}) }
            catch { $failure=$_.Exception.Message }
            if ($case -eq 'missing-worker') {
                if ($failure -ne 'The independent power worker did not become ready.' -or -not (Test-Path (Join-Path $output 'transition-cancel')) -or $global:wmPowerTest.Events.Contains('click')) {throw 'An unready worker must cancel before opening the menu.'}
                continue
            }
            if ($case -eq 'missing-confirmation') {
                if ($failure -ne 'The real confirmation menu did not appear.' -or -not (Test-Path (Join-Path $output 'transition-cancel')) -or (Test-Path (Join-Path $output 'transition-ready.json'))) {throw 'A missing confirmation must cancel the worker without releasing a power action.'}
                continue
            }
            if ($case -eq 'never-locks') {
                if ($failure -ne 'Windows did not report this session locked after the real menu action.') {throw 'A Lock click without the WTS transition must fail.'}
                continue
            }
            if ($failure) {throw "Power $case hook failed: $failure"}
            if ($case -eq 'lock') {
                $proof=Get-Content (Join-Path $output 'session-lock.json') -Raw | ConvertFrom-Json
                if (-not $proof.locked -or $proof.before -ne 1 -or $proof.after -ne 0 -or $global:wmPowerTest.Task) {throw 'Lock must prove the session flag transition without scheduling a task.'}
                continue
            }
            if ($case -eq 'final') {
                if (-not $global:wmPowerTest.Final -or $global:wmPowerTest.Task) {throw 'Only the final hook must require aggregate success, without scheduling a task.'}
                continue
            }
            $intent=Get-Content (Join-Path $output 'transition-ready.json') -Raw | ConvertFrom-Json
            $expected=switch($case) {'restart' {'Restart'} 'shutdown' {'Shutdown'} default {'SignOut'}}
            if ($case -eq 'delayed-menu' -and $global:wmPowerTest.MenuReads -lt 3) {throw 'Did not wait for the real menu contents.'}
            if ($case -eq 'delayed-confirmation' -and $global:wmPowerTest.ConfirmReads -lt 4) {throw 'Did not wait for every confirmation control.'}
            if ($intent.Action -cne $expected -or $intent.Identity.sid -ne 'SID' -or $global:wmPowerTest.Final) {throw 'Wrong identity/action or premature aggregate failure.'}
            if (($global:wmPowerTest.Events -join ',') -notlike 'registration:off,guardian,register,start,click,click,observation:*:Pass') {throw 'Start the ready worker before opening the real confirmation and defer its final click.'}
            if ($global:wmPowerTest.Task.Execute -ne 'powershell.exe' -or $global:wmPowerTest.Task.Argument -notlike '*-WindowStyle Hidden*' -or $global:wmPowerTest.Task.Argument -notlike '*-File*invoke-power.ps1*') {throw 'Independent worker must be staged without stealing confirmation focus.'}
            # Run the exact generated worker before host release, with APIs still
            # mocked. Start-Sleep releases it; task removal must follow release.
            $label=switch($expected) {'SignOut' {'Sign out'} 'Restart' {'Restart'} 'Shutdown' {'Shut down'}}
            & (Join-Path $output 'invoke-power.ps1') -Install $install -OutputPath $output -TaskName 'mock'
            if ($global:wmPowerTest.EarlyUnregister) {throw 'The power worker removed its task while the host was still polling scheduled tasks.'}
            $receipt=Get-Content (Join-Path $output 'transition-click.json') -Raw | ConvertFrom-Json
            if ($receipt.Action -cne $expected -or ($global:wmPowerTest.Events | Select-Object -Last 2) -join ',' -ne 'unregister,click') {throw 'Worker did not unregister and invoke the prepared control.'}
        }
        # Exercise the real recovery startup and its actual helper dependency.
        # Mock only the process/desktop observations; a missing module must fail
        # here just as it does in the relocated native hook.
        Copy-Item -LiteralPath (Join-Path $modules 'Recovery.ps1') -Destination (Join-Path $install 'acceptance/Recovery.ps1') -Force
        'function Test-ExplorerShell { return (-not $global:wmPowerTest.Started) }' |
            Add-Content -LiteralPath (Join-Path $install 'acceptance/Recovery.ps1')
        @'
function Test-ExplorerShell { return (-not $global:wmPowerTest.Started) }
function Get-HostProcessIds { if ($global:wmPowerTest.Started) { return 42 } }
function Get-HostLogLines { [pscustomobject]@{Message=('InitialViewsReady pid=42 count=14 utcMs={0}.' -f [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())} }
function Get-Process { param($Id) [pscustomobject]@{Id=$Id;StartTime=[DateTime]::Now.AddSeconds(-1)} }
function Wait-Until { param($TimeoutMs,$Condition,$PollMs) & $Condition }
function Start-Process {
    param($FilePath,$WorkingDirectory,$ArgumentList,[switch]$PassThru,$WindowStyle)
    $global:wmPowerTest.Started=$true
    $process=[pscustomobject]@{}
    $process | Add-Member ScriptMethod WaitForExit { param($Timeout) return $false }
    return $process
}
'@ | Add-Content -LiteralPath (Join-Path $install 'acceptance/Common.ps1')
        $global:wmPowerTest=[pscustomobject]@{Events=(New-Object 'Collections.Generic.List[string]');Started=$false;FocusLost=$false;FlagReads=0;NeverLocks=$false;NoConfirmation=$false;Final=$false;DelayMenu=$false;DelayConfirm=$false}
        $output=Join-Path $powerScratch 'startup-dependencies'
        [IO.Directory]::CreateDirectory($output) | Out-Null
        & $hook -Context ([pscustomobject]@{Step=[pscustomobject]@{Id='power-lock'};OutputPath=$output})
        if (-not $global:wmPowerTest.Started -or -not (Test-Path -LiteralPath (Join-Path $output 'session-lock.json'))) {throw 'Real power recovery startup was not exercised.'}
        Write-Host 'PASS: relocated power hook, real recovery startup dependencies, generated worker entry point, safe principal, deferred action, confirmation refusal and final adjudication.'
    } finally {
        $env:LOCALAPPDATA=$originalLocal
        Remove-Variable wmPowerTest -Scope Global -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $powerScratch -Recurse -Force
    }
}
