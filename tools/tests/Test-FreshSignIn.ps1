# Called by Test-AcceptanceAuto. All native boundaries are mocked; file changes
# stay in a unique temporary directory, including the actual host-file hold.
& {
    . (Join-Path $modules 'FreshSignIn.ps1')
    # Read-only native identity works at the caller's ordinary integrity level.
    $actual = Get-AcceptanceSignInIdentity
    $again = Get-AcceptanceSignInIdentity
    Assert-Equal $actual.sid ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value) 'native token belongs to this user'
    Assert-Equal $actual.logon ([WmSignInToken]::AuthenticationId()) 'native logon is the actual token authentication id'
    Assert-Equal $actual.logon $again.logon 'the same Windows logon remains stable'
    Assert-True (([DateTimeOffset]$actual.started) -le [DateTimeOffset]::UtcNow) 'native logon start is readable'
    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('wm-signin-' + [guid]::NewGuid().ToString('N'))
    $script:AccUtf8 = New-Object Text.UTF8Encoding($false)
    function Get-AcceptanceSignInIdentity { $script:SignIdentity }
    function Test-ExplorerShell { $script:SignExplorer }
    function Get-HostProcessIds { if ($script:SignHost) { 42 } }
    function Get-ShellRegistration { $script:SignRegistration }
    function Invoke-SignInRegistration([string]$Mode) { $script:SignRegistration = if ($Mode -eq 'on') { 'SubZeroDev.WindowManager.exe' } else { 'explorer.exe' } }
    function Wait-AcceptanceInitialViews { param($TimeoutMs) $true }
    function Wait-Until { param($TimeoutMs,$Condition) & $Condition }
    function Get-TopWindows { param($ProcessId,$TitleLike) [pscustomobject]@{ Handle=123 } }
    function Find-UiaItem { param($Handle,$NameLike) [pscustomobject]@{ Name=$NameLike } }
    function Get-Center($Item) { $script:SignPoint=$Item.Name; [pscustomobject]@{ X=1; Y=2 } }
    function Click-At {
        param($X,$Y)
        if ($script:SignPoint -eq 'Use as my shell') { $script:SignRegistration='explorer.exe' }
        if ($script:SignPoint -eq 'OK') { Assert-True $script:SignDialogFocused 'recovery dialog owns foreground before its button is clicked' }
    }
    function Send-Chord {
        param($Modifiers,$Key)
        if ($Key -eq 'R') { $script:SignExplorer=$true; $script:SignHost=$false; $script:SignGuardian=$false }
    }
    function Save-Screen { param($Name) 'mock-screen.png' }
    function Add-Observation {
        param($Gate,$Check,$Verdict,$Detail,$Evidence)
        [void]$script:SignObservations.Add([pscustomobject]@{ Check=$Check; Verdict=$Verdict })
    }
    function Get-Process {
        param($Name,$ErrorAction)
        if (-not $script:SignGuardian) { return }
        $process=[pscustomobject]@{ Id=43; Handle=1; ExitCode=3 }
        $process | Add-Member ScriptMethod WaitForExit { param($Timeout) $script:SignGuardian=$false; $true }
        $process
    }
    function Stop-Process { param($Id,[switch]$Force) Assert-Equal $Id 42 'only the fixture host is killed'; $script:SignHost=$false; $script:SignExplorer=$true }
    function Get-RecoveryDialog { param($GuardianId) [pscustomobject]@{ Handle=124 } }
    function Set-ForegroundByClick { param($Window) $script:SignDialogFocused=$true; $true }
    function Save-UiaDump { param($Handle,$Name) 'mock-dialog.json' }
    function Read-SharedLines($Path) { Get-Content -LiteralPath $Path }
    function Reset-SignInTest([string]$Name,[bool]$Existing) {
        $root=Join-Path $scratch $Name
        foreach ($folder in 'install\host','data\logs','results') { [void][IO.Directory]::CreateDirectory((Join-Path $root $folder)) }
        $script:Acc=[pscustomobject]@{ Install=(Join-Path $root 'install'); DataRoot=(Join-Path $root 'data'); Results=(Join-Path $root 'results') }
        $script:SignOriginal="{`"schemaVersion`":1,`"label`":`"original`"}`r`n"
        if ($Existing) { [IO.File]::WriteAllText((Join-Path $script:Acc.DataRoot 'settings.json'),$script:SignOriginal,$script:AccUtf8) }
        [IO.File]::WriteAllText((Join-Path $script:Acc.Install 'host\SubZeroDev.WindowManager.Host.exe'),'fixture-only')
        $script:SignIdentity=[pscustomobject]@{ boot='2026-12-19T00:00:00Z'; logon='auth-0'; started='2026-12-19T00:01:00Z'; sid='fixture-sid' }
        $script:SignExplorer=$true; $script:SignHost=$false; $script:SignGuardian=$false; $script:SignRegistration='explorer.exe'
        $script:SignObservations=New-Object Collections.ArrayList
        $script:SignDialogFocused=$false
    }
    function Advance-SignInTest([int]$Number) {
        $script:SignIdentity=[pscustomobject]@{ boot=('2026-12-19T{0:00}:00:00Z' -f $Number); logon=('auth-' + $Number); started=('2026-12-19T{0:00}:01:00Z' -f $Number); sid='fixture-sid' }
    }
    try {
        foreach ($existing in $true,$false) {
            Reset-SignInTest "chain-$existing" $existing
            Invoke-ProbeFreshSignIn 'signin-prepare'
            $settings=Get-Content (Join-Path $script:Acc.DataRoot 'settings.json') -Raw | ConvertFrom-Json
            Assert-Equal $settings.restartPolicy.maxRestarts 0 'zero restart budget is configured'
            $number=0
            foreach ($id in 'signin-settings','signin-settings-restored','signin-command','signin-budget','signin-missing','signin-shift','signin-final') {
                $number++; Advance-SignInTest $number
                $script:SignHost=$id -in 'signin-settings','signin-command','signin-budget'
                $script:SignExplorer=-not $script:SignHost
                $script:SignGuardian=$script:SignHost
                if ($id -in 'signin-missing','signin-shift') {
                    $message=if ($id -eq 'signin-missing') { 'The host executable was not found.' } else { 'Shift is held; starting Explorer instead.' }
                    [IO.File]::WriteAllText((Join-Path $script:Acc.DataRoot 'logs\guardian-test.log'), ($script:SignIdentity.started + ' [guardian] ' + $message))
                }
                Invoke-ProbeFreshSignIn $id
            }
            Assert-Equal @($script:SignObservations | Where-Object Verdict -eq 'Fail').Count 0 'all cross-reboot cases pass with their own evidence'
            Assert-True (-not (Test-Path (Join-Path $script:Acc.Results 'fresh-signin-state.json'))) 'completed fixture state is removed'
            Assert-Equal ([IO.File]::ReadAllText((Join-Path $script:Acc.Install 'host\SubZeroDev.WindowManager.Host.exe'))) 'fixture-only' 'held host is restored'
            $settingsPath=Join-Path $script:Acc.DataRoot 'settings.json'
            if ($existing) { Assert-Equal ([IO.File]::ReadAllText($settingsPath)) $script:SignOriginal 'settings bytes survive the entire drill' }
            else { Assert-True (-not (Test-Path $settingsPath)) 'original settings absence is restored' }
        }
        foreach ($case in 'same-boot','same-logon','other-sid','stale-shift','missing-log','wrong-step') {
            Reset-SignInTest $case $true
            Invoke-ProbeFreshSignIn 'signin-prepare'
            $state=Get-Content (Join-Path $script:Acc.Results 'fresh-signin-state.json') -Raw | ConvertFrom-Json
            $step=if ($case -eq 'missing-log') { 'signin-missing' } else { 'signin-shift' }
            Save-AcceptanceSignInState $state $step
            $previous=$script:SignIdentity; Advance-SignInTest 1
            if ($case -eq 'same-boot') { $script:SignIdentity.boot=$previous.boot }
            if ($case -eq 'same-logon') { $script:SignIdentity.logon=$previous.logon }
            if ($case -eq 'other-sid') { $script:SignIdentity.sid='other-sid' }
            [IO.File]::WriteAllText((Join-Path $script:Acc.DataRoot 'logs\guardian-test.log'), ($previous.started + ' [guardian] Shift is held; starting Explorer instead.'))
            if ($case -eq 'wrong-step') { $step='signin-final' }
            $fault=$null
            try { Invoke-ProbeFreshSignIn $step } catch { $fault=$_.Exception.Message }
            Assert-True $fault "$case cannot pass"
            Assert-True (@($script:SignObservations | Where-Object Verdict -eq 'Fail').Count -gt 0) "$case records its failure"
            Assert-Equal $script:SignRegistration 'explorer.exe' "$case unregisters on failure"
            Assert-Equal ([IO.File]::ReadAllText((Join-Path $script:Acc.DataRoot 'settings.json'))) $script:SignOriginal "$case restores original settings"
        }
    } finally { Microsoft.PowerShell.Management\Remove-Item -LiteralPath $scratch -Recurse -Force }
}
Pass 'Fresh sign-in entry points require new boot/logon/account identity and current native fallback evidence, with exact fixture restoration.'
