# Cross-reboot qualification. These entry points run only through the guarded
# disposable-VM hook; the shared runner owns reboot, credentials and held Shift.
if (-not ('WmSignInToken' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Security.Principal;
public static class WmSignInToken {
    [StructLayout(LayoutKind.Sequential)] struct Statistics {
        public ulong TokenId, AuthenticationId;
        public long ExpirationTime;
        public int TokenType, ImpersonationLevel;
        public uint DynamicCharged, DynamicAvailable, GroupCount, PrivilegeCount;
        public ulong ModifiedId;
    }
    [DllImport("advapi32.dll", SetLastError=true)]
    static extern bool GetTokenInformation(IntPtr token, int informationClass, out Statistics statistics, int size, out int returned);
    public static string AuthenticationId() {
        using (WindowsIdentity identity = WindowsIdentity.GetCurrent()) {
            Statistics statistics; int returned;
            if (!GetTokenInformation(identity.Token, 10, out statistics, Marshal.SizeOf(typeof(Statistics)), out returned))
                throw new Win32Exception(Marshal.GetLastWin32Error());
            return statistics.AuthenticationId.ToString(CultureInfo.InvariantCulture);
        }
    }
}
'@
}
function Get-AcceptanceSignInIdentity {
    $authentication = [WmSignInToken]::AuthenticationId()
    $logon = Get-CimInstance Win32_LogonSession -Filter "LogonId='$authentication'" -ErrorAction Stop
    if (-not $logon -or -not $logon.StartTime) { throw 'The acceptance account has no readable current logon session.' }
    [pscustomobject]@{
        boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().ToString('o')
        logon = $authentication
        started = $logon.StartTime.ToUniversalTime().ToString('o')
        sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        terminalSession = (Get-Process -Id $PID).SessionId
    }
}

function Save-AcceptanceSignInState($State, [string]$Next) {
    $State.previous = Get-AcceptanceSignInIdentity
    $State.next = $Next
    [IO.File]::WriteAllText((Join-Path $script:Acc.Results 'fresh-signin-state.json'), ($State | ConvertTo-Json -Depth 10), $script:AccUtf8)
}

function Invoke-SignInRegistration([string]$Mode) {
    $process = Start-Process -FilePath $script:Acc.Exe -WorkingDirectory $script:Acc.Install -ArgumentList "--shell $Mode" -WindowStyle Hidden -PassThru
    try {
        if (-not $process.WaitForExit(30000) -or $process.ExitCode -ne 0) { throw "Sign-in fixture could not set shell $Mode." }
    } finally {
        if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
        $process.Dispose()
    }
}

function Restore-SignInFixture($State) {
    # Each absolute file path was created under this installation; never follow a
    # state file outside it or replace an unrelated file on a failed run.
    if ($State.hostPath) {
        $allowed = @((Join-Path $script:Acc.Install 'host\SubZeroDev.WindowManager.Host.exe'), (Join-Path $script:Acc.Install 'SubZeroDev.WindowManager.Host.exe'))
        if ($allowed -notcontains $State.hostPath) { throw 'Invalid held host path in sign-in fixture state.' }
        $held = $State.hostPath + '.acceptance-held'
        if (Test-Path -LiteralPath $held) {
            if (Test-Path -LiteralPath $State.hostPath) { throw 'Refusing to overwrite the host during sign-in fixture restoration.' }
            Move-Item -LiteralPath $held -Destination $State.hostPath
        }
    }
    $path = Join-Path $script:Acc.DataRoot 'settings.json'
    if ($State.settingsExisted) { [IO.File]::WriteAllBytes($path, [Convert]::FromBase64String($State.settingsBytes)) }
    else { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
}

function Invoke-ProbeFreshSignIn([string]$Id) {
    $path = Join-Path $script:Acc.Results 'fresh-signin-state.json'
    $state = $null
    try {
        if ($Id -eq 'signin-prepare') {
            if (Test-Path -LiteralPath $path) { throw 'A previous fresh sign-in fixture is still present.' }
            if (-not (Test-ExplorerShell)) { throw 'Sign-in preparation requires the restored Explorer shell.' }
            $settingsPath = Join-Path $script:Acc.DataRoot 'settings.json'
            $exists = Test-Path -LiteralPath $settingsPath
            $bytes = [byte[]]@()
            if ($exists) { $bytes = [IO.File]::ReadAllBytes($settingsPath) }
            $state = [pscustomobject]@{ settingsExisted=$exists; settingsBytes=[Convert]::ToBase64String([byte[]]$bytes); hostPath=$null; next=''; previous=$null }
            Save-AcceptanceSignInState $state 'signin-settings'
            $settings = if ($exists) { [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json } else { [pscustomobject]@{ schemaVersion=1 } }
            if (-not $settings.PSObject.Properties['hotkeys']) { $settings | Add-Member hotkeys ([pscustomobject]@{}) }
            $settings.hotkeys | Add-Member -NotePropertyName 'host.settings.open' -NotePropertyValue 'Ctrl+Alt+S' -Force
            $settings.hotkeys | Add-Member -NotePropertyName 'host.shell.restoreExplorer' -NotePropertyValue 'Ctrl+Alt+R' -Force
            $settings | Add-Member -NotePropertyName restartPolicy -NotePropertyValue ([pscustomobject]@{ maxRestarts=0; windowSeconds=300 }) -Force
            [IO.File]::WriteAllText($settingsPath, ($settings | ConvertTo-Json -Depth 30), $script:AccUtf8)
            Invoke-SignInRegistration on
            return
        }
        if (-not (Test-Path -LiteralPath $path)) { throw 'Fresh sign-in baseline is missing.' }
        $state = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        if ($state.next -ne $Id) { throw "Expected fresh sign-in step '$($state.next)', got '$Id'." }
        $current = Get-AcceptanceSignInIdentity
        $new = ([DateTimeOffset]$current.boot).UtcTicks -ne ([DateTimeOffset]$state.previous.boot).UtcTicks -and [string]$current.logon -ne [string]$state.previous.logon -and $current.sid -eq $state.previous.sid
        Add-Observation 'S23.3' ($Id + '-fresh-identity') $(if ($new) { 'Pass' } else { 'Fail' }) "Previous=$($state.previous | ConvertTo-Json -Compress); current=$($current | ConvertTo-Json -Compress). Boot and desktop logon must both change for the same account."
        if (-not $new) { throw 'This is not a new reboot and sign-in of the acceptance account.' }
        if ($Id -in 'signin-settings','signin-command','signin-budget') {
            if ((Test-ExplorerShell) -or @(Get-HostProcessIds).Count -ne 1 -or -not (Wait-AcceptanceInitialViews -TimeoutMs 120000)) { throw 'Fresh replacement sign-in did not produce one live host.' }
        }
        switch ($Id) {
            'signin-settings' {
                Send-Chord @('CTRL','ALT') 'S'
                $window = Wait-Until -TimeoutMs 15000 -Condition { Get-TopWindows -ProcessId @(Get-HostProcessIds) -TitleLike 'SubZeroDev.WindowManager settings' | Select-Object -First 1 }
                if (-not $window) { throw 'Fresh sign-in Settings command did not open its window.' }
                $page = Find-UiaItem -Handle $window.Handle -NameLike 'Appearance page'
                if (-not $page) { throw 'Appearance page is missing.' }
                $point = Get-Center $page; Click-At -X $point.X -Y $point.Y
                $toggle = Wait-Until -TimeoutMs 5000 -Condition { Find-UiaItem -Handle $window.Handle -NameLike 'Use as my shell' }
                if (-not $toggle) { throw 'Shell registration toggle is missing.' }
                $point = Get-Center $toggle; Click-At -X $point.X -Y $point.Y
                $off = Wait-Until -TimeoutMs 10000 -Condition { [string](Get-ShellRegistration) -notlike '*SubZeroDev.WindowManager*' }
                if (-not $off -or @(Get-HostProcessIds).Count -ne 1) { throw 'Settings did not unregister while preserving the current host.' }
                Add-Observation 'S23.3' 'fresh-settings-unregisters' Pass 'The actual Settings switch removed shell registration after a real replacement sign-in.' @((Save-Screen 'fresh-settings-off'))
                Save-AcceptanceSignInState $state 'signin-settings-restored'
            }
            'signin-settings-restored' {
                if (-not (Test-ExplorerShell) -or @(Get-HostProcessIds).Count -or [string](Get-ShellRegistration) -like '*SubZeroDev.WindowManager*') { throw 'Settings-off did not survive reboot into the actual Explorer shell.' }
                Add-Observation 'S23.3' 'fresh-settings-explorer' Pass 'The next Windows sign-in honored Settings-off: Explorer owns the desktop and no host runs.'
                Invoke-SignInRegistration on
                Save-AcceptanceSignInState $state 'signin-command'
            }
            'signin-command' {
                Send-Chord @('CTRL','ALT') 'R'
                $restored = Wait-Until -TimeoutMs 60000 -Condition { (Test-ExplorerShell) -and -not @(Get-HostProcessIds).Count -and -not @(Get-Process 'SubZeroDev.WindowManager' -ErrorAction SilentlyContinue).Count }
                if (-not $restored -or [string](Get-ShellRegistration) -notlike '*SubZeroDev.WindowManager*') { throw 'Restore Explorer did not restore this session while preserving registration.' }
                Add-Observation 'S23.3' 'fresh-command-explorer' Pass 'After a real replacement sign-in the actual Restore Explorer command returned ownership to Explorer; default command preserved registration.'
                Save-AcceptanceSignInState $state 'signin-budget'
            }
            'signin-budget' {
                $guardians = @(Get-Process 'SubZeroDev.WindowManager' -ErrorAction Stop)
                if ($guardians.Count -ne 1) { throw 'Expected one sign-in Guardian.' }
                $null = $guardians[0].Handle
                $hosts = @(Get-HostProcessIds)
                Stop-Process -Id $hosts[0] -Force
                $dialog = Wait-Until -TimeoutMs 60000 -Condition { if (Test-ExplorerShell) { Get-RecoveryDialog $guardians[0].Id } }
                if (-not $dialog) { throw 'Fresh sign-in crash did not restore Explorer before showing the budget dialog.' }
                $dialogEvidence = @((Save-Screen 'fresh-budget-dialog'), (Save-UiaDump $dialog.Handle 'fresh-budget-dialog'))
                if (-not (Set-ForegroundByClick $dialog)) { throw 'The fresh sign-in recovery dialog could not take foreground above the restored desktop.' }
                $ok = Find-UiaItem -Handle $dialog.Handle -NameLike 'OK'
                if (-not $ok) { throw 'Budget dialog has no accessible OK button.' }
                $point = Get-Center $ok; Click-At -X $point.X -Y $point.Y
                $exited = $guardians[0].WaitForExit(10000)
                $remainingHosts = @(Get-HostProcessIds).Count
                if (-not $exited -or $guardians[0].ExitCode -ne 3 -or $remainingHosts) {
                    $null = Save-Screen 'fresh-budget-dismissal-failed'
                    throw "Fresh sign-in exhausted-budget Guardian did not exit 3 without a host: exited=$exited; exitCode=$($guardians[0].ExitCode); remainingHosts=$remainingHosts."
                }
                Add-Observation 'S23.3' 'fresh-crash-budget-explorer' Pass 'A host started by real Windows sign-in was killed; actual Explorer returned before the visible failure dialog was physically dismissed, and Guardian exited 3.' $dialogEvidence
                $candidates = @((Join-Path $script:Acc.Install 'host\SubZeroDev.WindowManager.Host.exe'), (Join-Path $script:Acc.Install 'SubZeroDev.WindowManager.Host.exe'))
                $found = @($candidates | Where-Object { Test-Path -LiteralPath $_ })
                if ($found.Count -ne 1) { throw 'Cannot isolate the one installed host executable for the missing-host sign-in.' }
                $state.hostPath = $found[0]
                if (Test-Path -LiteralPath ($state.hostPath + '.acceptance-held')) { throw 'A held host executable already exists.' }
                Save-AcceptanceSignInState $state 'signin-missing'
                Move-Item -LiteralPath $state.hostPath -Destination ($state.hostPath + '.acceptance-held')
            }
            'signin-missing' {
                $guardianLogs = @(Get-ChildItem (Join-Path $script:Acc.DataRoot 'logs') -Filter 'guardian-*.log' | ForEach-Object { Read-SharedLines $_.FullName })
                $native = @($guardianLogs | Where-Object {
                    $_ -match '^(.+?) \[guardian\] (.*)$' -and [DateTimeOffset]::Parse($Matches[1]).UtcDateTime -ge ([DateTimeOffset]$current.started).UtcDateTime -and $Matches[2] -eq 'The host executable was not found.'
                })
                # Check the precise current Guardian diagnostic, never just Explorer presence.
                if (-not (Test-ExplorerShell) -or @(Get-HostProcessIds).Count -or -not $native.Count) { throw 'Missing-host fresh sign-in lacks actual fallback evidence.' }
                Add-Observation 'S23.3' 'fresh-missing-host-explorer' Pass 'The installed host was unavailable at actual Windows sign-in; current Guardian diagnosed it and Explorer owns the desktop.'
                Restore-SignInFixture $state
                Save-AcceptanceSignInState $state 'signin-shift'
            }
            'signin-shift' {
                $lines = @(Get-ChildItem (Join-Path $script:Acc.DataRoot 'logs') -Filter 'guardian-*.log' | ForEach-Object { Read-SharedLines $_.FullName })
                $shift = @($lines | Where-Object {
                    $_ -match '^(.+?) \[guardian\] (.*)$' -and [DateTimeOffset]::Parse($Matches[1]).UtcDateTime -ge ([DateTimeOffset]$current.started).UtcDateTime -and $Matches[2] -eq 'Shift is held; starting Explorer instead.'
                })
                if (-not (Test-ExplorerShell) -or @(Get-HostProcessIds).Count -or -not $shift.Count -or [string](Get-ShellRegistration) -notlike '*SubZeroDev.WindowManager*') { throw 'Fresh sign-in lacks the actual Shift bypass and Explorer ownership evidence.' }
                Add-Observation 'S23.3' 'fresh-shift-explorer' Pass 'Hyper-V held Shift during actual Windows sign-in; current Guardian logged the bypass, no host runs, Explorer owns the desktop and replacement registration remains intact.'
                Invoke-SignInRegistration off
                Restore-SignInFixture $state
                Save-AcceptanceSignInState $state 'signin-final'
            }
            'signin-final' {
                if (-not (Test-ExplorerShell) -or @(Get-HostProcessIds).Count -or [string](Get-ShellRegistration) -like '*SubZeroDev.WindowManager*') { throw 'Final fresh Explorer sign-in did not restore the registration baseline.' }
                Restore-SignInFixture $state
                Add-Observation 'S23.3' 'fresh-final-explorer' Pass 'Final reboot and sign-in returned the disposable account to Explorer with original settings restored.'
                Remove-Item -LiteralPath $path -Force
            }
            default { throw "Unknown fresh sign-in step '$Id'." }
        }
    } catch {
        $failure = $_
        Add-Observation 'S23.3' $Id Fail $failure.Exception.ToString()
        try { if ($state) { Restore-SignInFixture $state } }
        catch { Add-Observation 'S23.3' ($Id + '-cleanup') Fail $_.Exception.ToString() }
        try { Invoke-SignInRegistration off }
        catch { Add-Observation 'S23.3' ($Id + '-unregister') Fail $_.Exception.ToString() }
        throw $failure
    }
}
