# VM-only real menu actions. The shared runner observes session end and VM power
# independently after releasing the separate interactive task prepared here.
function Get-AcceptanceSessionFlag {
    if (-not ('WmAcceptanceSession' -as [type])) {
        # WTSINFOEXW / WTSINFOEX_LEVEL1_W from the Windows SDK wtsapi32.h.
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class WmAcceptanceSession {
    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)] struct Level1 {
        public uint SessionId; public int State, Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=33)] public string Station;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=21)] public string User;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=18)] public string Domain;
        public long Logon, Connect, Disconnect, LastInput, Current;
        public uint InBytes, OutBytes, InFrames, OutFrames, InCompressed, OutCompressed;
    }
    [StructLayout(LayoutKind.Sequential)] struct Info { public uint Level; public Level1 Data; }
    [DllImport("wtsapi32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool WTSQuerySessionInformation(IntPtr server, int session, int kind, out IntPtr data, out int bytes);
    [DllImport("wtsapi32.dll")] static extern void WTSFreeMemory(IntPtr data);
    public static int Flags() {
        int session=Process.GetCurrentProcess().SessionId, bytes; IntPtr data;
        if (!WTSQuerySessionInformation(IntPtr.Zero,session,25,out data,out bytes)) throw new Win32Exception(Marshal.GetLastWin32Error());
        try {
            if (bytes < Marshal.SizeOf(typeof(Info))) throw new InvalidOperationException("Truncated WTS session information.");
            Info info=(Info)Marshal.PtrToStructure(data,typeof(Info));
            if (info.Level != 1 || info.Data.SessionId != session) throw new InvalidOperationException("Unexpected WTS session identity.");
            return info.Data.Flags;
        } finally { WTSFreeMemory(data); }
    }
}
'@
    }
    return [WmAcceptanceSession]::Flags()
}

function Invoke-ProbePowerLock($Context) {
    if (-not (Test-ExplorerShell) -or @(Get-HostProcessIds).Count) { throw 'Lock must start from a clean Explorer sign-in.' }
    Invoke-SignInRegistration off
    $null=Start-RecoveryGuardian
    $before=Get-AcceptanceSessionFlag
    if ($before -ne 1) {throw 'WTS did not report this session unlocked before the Lock action.'}
    $popup=Open-AcceptancePowerMenu
    $button=Wait-Until -TimeoutMs 5000 -Condition { Find-UiaItem -Handle $popup.Handle -NameLike 'Lock' }
    if (-not $button) {throw 'The Power menu omitted Lock.'}
    $shot=Save-Screen 'power-lock-before'
    $point=Get-Center $button; Click-At -X $point.X -Y $point.Y
    $locked=[bool](Wait-Until -TimeoutMs 15000 -Condition { (Get-AcceptanceSessionFlag) -eq 0 })
    @{before=$before;after=(Get-AcceptanceSessionFlag);locked=$locked;identity=(Get-AcceptanceSignInIdentity)} |
        ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $Context.OutputPath 'session-lock.json') -Encoding UTF8
    Add-Observation 'S21.6' 'power-lock-wts-state' $(if($locked){'Pass'}else{'Fail'}) "Real Power > Lock changed this Windows session's WTS flag from unlocked (1) to locked (0)=$locked. The next fresh sign-in restores the desktop." @($shot,(Join-Path $Context.OutputPath 'session-lock.json'))
    if (-not $locked) {throw 'Windows did not report this session locked after the real menu action.'}
}

function Open-AcceptancePowerMenu {
    Close-OpenPopups
    foreach ($panel in @(Get-HostWindows | Where-Object Title -like 'SubZeroDev.WindowManager panel*')) {
        $button=Find-UiaItem -Handle $panel.Handle -NameLike 'Power'
        if ($button) {
            $point=Get-Center $button; Click-At -X $point.X -Y $point.Y
            $popup=Wait-PopupOpen 5000
            if ($popup) { return $popup }
        }
    }
    throw 'The real Power panel button did not open its menu.'
}

function Invoke-ProbePower($Context) {
    $action = switch ($Context.Step.Id) { 'power-signout' {'SignOut'} 'power-restart' {'Restart'} 'power-shutdown' {'Shutdown'} default {throw 'Unknown power action.'} }
    $label = switch ($action) { 'SignOut' {'Sign out'} 'Restart' {'Restart'} 'Shutdown' {'Shut down'} }
    if (-not (Test-ExplorerShell) -or @(Get-HostProcessIds).Count) { throw 'Power action must start from a clean Explorer sign-in.' }
    # Keep the next boot safe even if a later probe fails.
    Invoke-SignInRegistration off
    $null=Start-RecoveryGuardian
    $taskName='WM-ACC-power-' + [guid]::NewGuid().ToString('N')
    $workerPath=Join-Path $Context.OutputPath 'invoke-power.ps1'
    # Start and settle the independent worker before opening a light-dismiss popup.
    # Starting an interactive process after confirmation can take its focus.
    $worker=@'
param([string]$Install,[string]$OutputPath,[string]$TaskName)
$ErrorActionPreference='Stop'
try {
    . (Join-Path $Install 'acceptance/Common.ps1')
    $null=Assert-DisposableVm -Acknowledged
    [IO.File]::WriteAllText((Join-Path $OutputPath 'power-worker-ready'),'ready')
    $timer=[Diagnostics.Stopwatch]::StartNew()
    while (-not (Test-Path -LiteralPath (Join-Path $OutputPath 'transition-go'))) {
        if (Test-Path -LiteralPath (Join-Path $OutputPath 'transition-cancel')) { return }
        if ($timer.Elapsed.TotalSeconds -gt 180) {throw 'Host never released the power action.'}
        Start-Sleep -Milliseconds 100
    }
    if (Test-Path -LiteralPath (Join-Path $OutputPath 'transition-cancel')) { return }
    $intent=Get-Content -LiteralPath (Join-Path $OutputPath 'transition-ready.json') -Raw | ConvertFrom-Json
    $Popup=[long]$intent.Popup; $Label=[string]$intent.Label; $Action=[string]$intent.Action
    $button=Find-UiaItem -Handle $Popup -NameLike $Label
    $question=Find-UiaItem -Handle $Popup -NameLike ($Label + ' now?*')
    if (-not $button -or -not $question) {throw 'Power confirmation changed before release.'}
    $point=Get-Center $button
    # The host has finished polling its step task before releasing transition-go.
    # Avoid removing a task during ScheduledTasks provider enumeration, while
    # still removing this one-shot worker before the session/power transition.
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    [IO.File]::WriteAllText((Join-Path $OutputPath 'transition-click.json'), (@{Action=$Action;TriggeredUtc=[datetimeoffset]::UtcNow.ToString('o');pid=$PID;popup=$Popup;label=$Label;x=$point.X;y=$point.Y}|ConvertTo-Json))
    Click-At -X $point.X -Y $point.Y
} catch { $_.Exception.ToString() | Set-Content -LiteralPath (Join-Path $OutputPath 'transition-error.txt'); exit 1 }
'@
    [IO.File]::WriteAllText($workerPath,$worker,$script:AccUtf8)
    $arguments='-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -Install "{1}" -OutputPath "{2}" -TaskName "{3}"' -f $workerPath,$script:Acc.Install,$Context.OutputPath,$taskName
    $principal=New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
    $settings=New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 5) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask -TaskName $taskName -Action (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arguments) -Principal $principal -Settings $settings | Out-Null
    try {
        Start-ScheduledTask -TaskName $taskName
        if (-not (Wait-Until -TimeoutMs 15000 -Condition { Test-Path -LiteralPath (Join-Path $Context.OutputPath 'power-worker-ready') })) {
            throw 'The independent power worker did not become ready.'
        }
        $popup=Open-AcceptancePowerMenu
        $button=Wait-Until -TimeoutMs 5000 -Condition { Find-UiaItem -Handle $popup.Handle -NameLike $label }
        if (-not $button) {
            $null=Save-Screen ($Context.Step.Id+'-missing-item')
            $null=Save-UiaDump $popup.Handle ($Context.Step.Id+'-missing-item')
            throw "Missing $label menu item."
        }
        $point=Get-Center $button; Click-At -X $point.X -Y $point.Y
        # The original menu also contains $label. Wait for the complete confirmation,
        # rather than accepting that old control before the view update arrives.
        $confirmation=Wait-Until -TimeoutMs 5000 -Condition {
            $question=Find-UiaItem -Handle $popup.Handle -NameLike ($label + ' now?*')
            $confirm=Find-UiaItem -Handle $popup.Handle -NameLike $label
            $cancel=Find-UiaItem -Handle $popup.Handle -NameLike 'Cancel'
            if ($question -and $confirm -and $cancel) { return $true }
        }
        if (-not $confirmation) {
            $null=Save-Screen ($Context.Step.Id+'-missing-confirmation')
            $null=Save-UiaDump $popup.Handle ($Context.Step.Id+'-missing-confirmation')
            throw 'The real confirmation menu did not appear.'
        }
        $shot=Save-Screen $Context.Step.Id
        $dump=Save-UiaDump $popup.Handle $Context.Step.Id
        @{Action=$action;Popup=$popup.Handle;Label=$label;Identity=(Get-AcceptanceSignInIdentity);Prepared=[datetimeoffset]::UtcNow.ToString('o')} |
            ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $Context.OutputPath 'transition-ready.json') -Encoding UTF8
        Add-Observation 'S21.6' ($Context.Step.Id + '-confirmation') Pass 'Real Power menu and confirmation are visible; shared runner must separately prove the requested session/power transition.' @($shot,$dump)
    } catch {
        [IO.File]::WriteAllText((Join-Path $Context.OutputPath 'transition-cancel'),'cancel')
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
        throw
    }
}
