<# Runs the synthetic notification fixture in the standard-user Explorer session. Recovery is explicitly opt-in. #>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$VMName,
    [Parameter(Mandatory)][pscredential]$Credential,
    [Parameter(Mandatory)][string]$StandardUser,
    [Parameter(Mandatory)][string]$OutputPath,
    [switch]$RestoreExplorer
)
$ErrorActionPreference = 'Stop'
if ((Get-VM -Name $VMName).State -ne 'Running') { throw 'The diagnostic VM must already be running.' }
$session = New-PSSession -VMName $VMName -Credential $Credential
try {
    $diagnostic = Invoke-Command -Session $session -ArgumentList $StandardUser,([bool]$RestoreExplorer) -ScriptBlock {
        param($standardUser,$restoreExplorer)
        $ErrorActionPreference = 'Stop'
        $sid = ([Security.Principal.NTAccount]$standardUser).Translate([Security.Principal.SecurityIdentifier]).Value
        $profile = Get-CimInstance Win32_UserProfile | Where-Object SID -eq $sid
        if (-not $profile) { throw 'The standard-user profile is missing.' }
        $probe = Join-Path $profile.LocalPath 'AppData\Local\WindowManager-acceptance\notification-fixture\probe'
        $exe = Join-Path $probe 'SubZeroDev.WindowManager.NotificationProbe.exe'
        if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'The installed synthetic notification probe is missing.' }
        $name = 'WindowManager-notification-baseline-' + [guid]::NewGuid().ToString('N')
        $folder = [IO.Directory]::CreateDirectory((Join-Path $env:ProgramData $name)).FullName
        $acl = Get-Acl -LiteralPath $folder
        $identity = [Security.Principal.SecurityIdentifier]::new($sid)
        $rule = [Security.AccessControl.FileSystemAccessRule]::new($identity,'Modify','ContainerInherit,ObjectInherit','None','Allow')
        $acl.AddAccessRule($rule)
        Set-Acl -LiteralPath $folder -AclObject $acl
        $guest = Join-Path $folder 'baseline.ps1'
        $result = Join-Path $folder 'result.json'
        $source = @'
param([string]$Probe,[string]$Result,[switch]$RestoreExplorer)
$ErrorActionPreference = 'Stop'
$session = (Get-Process -Id $PID).SessionId
$before = [DateTime]::UtcNow
$recovery = [pscustomobject]@{requested=[bool]$RestoreExplorer;completed=$false;processesBefore=@(Get-Process explorer,SubZeroDev.WindowManager,SubZeroDev.WindowManager.Host -ErrorAction SilentlyContinue | Select-Object ProcessName,Id,SessionId)}
# Keep the original desktop state even if recovery itself fails.
[pscustomobject]@{utc=$before.ToString('o');recovery=$recovery;records=@()} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $Result -Encoding UTF8
if ($RestoreExplorer) {
    $install = Split-Path (Split-Path $Probe -Parent) -Parent
    foreach ($module in 'Common','Recovery','FreshSignIn') { . (Join-Path $install ('acceptance\'+$module+'.ps1')) }
    $null = Assert-DisposableVm -Acknowledged
    $script:Acc = [pscustomobject]@{Install=$install;Exe=(Join-Path $install 'SubZeroDev.WindowManager.exe');DataRoot=(Join-Path $env:LOCALAPPDATA 'SubZeroDev\WindowManager');Results=(Join-Path $install 'acceptance-results')}
    Invoke-SignInRegistration off
    Stop-WindowManager
    $statePath = Join-Path $script:Acc.Results 'fresh-signin-state.json'
    if (Test-Path -LiteralPath $statePath) { Restore-SignInFixture (Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json) }
    if (-not (Test-ExplorerShell)) { Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') | Out-Null }
    if (-not (Wait-Until -TimeoutMs 60000 -Condition { Test-ExplorerShell })) { throw 'Explorer did not take ownership during diagnostic recovery.' }
    $recovery.completed = $true
}
if (Get-Process SubZeroDev.WindowManager -ErrorAction SilentlyContinue | Where-Object SessionId -eq $session) { throw 'WindowManager must be stopped for the independent Explorer baseline.' }
if (-not (Get-Process explorer -ErrorAction SilentlyContinue | Where-Object SessionId -eq $session)) { throw 'Explorer must already be running in this standard-user session.' }
$log = Join-Path $Probe 'probe-output.txt'
$running = Join-Path $Probe 'acceptance-running.txt'
$oldLog = if(Test-Path -LiteralPath $log){[IO.File]::ReadAllBytes($log)}else{$null}
$oldRunning = if(Test-Path -LiteralPath $running){[IO.File]::ReadAllBytes($running)}else{$null}
$records = @()
try {
    # Read history without subscribing to NotificationChanged first. The existing
    # acceptance producer waits four minutes, then reads back its native toast.
    # Keep the event-subscribing diagnostic last so a broker fault cannot taint
    # this independent comparison.
    foreach($mode in 'access-only','history-without-events','producer-only','history-and-producer') {
        Remove-Item -LiteralPath $running,$log -Force -ErrorAction SilentlyContinue
        $options = @{FilePath=(Join-Path $Probe 'SubZeroDev.WindowManager.NotificationProbe.exe');WorkingDirectory=$Probe;PassThru=$true}
        if($mode -eq 'history-without-events'){$options.ArgumentList='--acceptance-hold'}
        elseif($mode -ne 'history-and-producer'){$options.ArgumentList='--'+$mode}
        $process = Start-Process @options
        try {
            $clock = [Diagnostics.Stopwatch]::StartNew()
            $limit = if($mode -eq 'history-without-events'){270}else{30}
            do {
                Start-Sleep -Milliseconds 250
                $text = if(Test-Path -LiteralPath $log){[IO.File]::ReadAllText($log)}else{''}
            } while(-not $process.HasExited -and $clock.Elapsed.TotalSeconds -lt $limit -and
                ($mode -eq 'history-without-events' -or $text -notmatch 'acceptanceMarker:|ownError:'))
            $supported = $mode -ne 'producer-only' -or $text -match '(?m)^mode: producer-only\r?$'
            $records += [pscustomobject]@{mode=$mode;supported=$supported;utc=[DateTime]::UtcNow.ToString('o');exited=$process.HasExited;log=$text}
        } finally {
            if(-not $process.HasExited){$process.Kill();$process.WaitForExit()}
            $process.Dispose()
        }
    }
} finally {
    if($null -eq $oldLog){Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue}else{[IO.File]::WriteAllBytes($log,$oldLog)}
    if($null -eq $oldRunning){Remove-Item -LiteralPath $running -Force -ErrorAction SilentlyContinue}else{[IO.File]::WriteAllBytes($running,$oldRunning)}
    [pscustomobject]@{utc=$before.ToString('o');session=$session;explorerRunning=$true;windowManagerRunning=$false;recovery=$recovery;records=$records} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $Result -Encoding UTF8
}
'@
        [IO.File]::WriteAllText($guest,$source)
        $launcher = Join-Path $folder 'launch.ps1'
        [IO.File]::WriteAllText($launcher,@'
param([string]$Script,[string]$Probe,[string]$Result,[switch]$RestoreExplorer)
try { & $Script -Probe $Probe -Result $Result -RestoreExplorer:$RestoreExplorer }
catch {
    $prior = if(Test-Path -LiteralPath $Result){Get-Content -LiteralPath $Result -Raw | ConvertFrom-Json}else{$null}
    [pscustomobject]@{
        utc=[DateTime]::UtcNow.ToString('o'); error=$_.ToString(); stack=$_.ScriptStackTrace
        previous=$prior
        processes=@(Get-Process explorer,SubZeroDev.WindowManager,powershell -ErrorAction SilentlyContinue | Select-Object ProcessName,Id,SessionId)
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $Result -Encoding UTF8
    exit 1
}
'@)
        $restoreArgument = if($restoreExplorer){' -RestoreExplorer'}else{''}
        $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$launcher+'" -Script "'+$guest+'" -Probe "'+$probe+'" -Result "'+$result+'"'+$restoreArgument)
        $principal = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Limited
        $started = Get-Date
        try {
            Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Force | Out-Null
            Start-ScheduledTask -TaskName $name
            $clock = [Diagnostics.Stopwatch]::StartNew()
            do {
                Start-Sleep -Seconds 1
                $task = Get-ScheduledTask -TaskName $name
            } while (($task.State -eq 'Running' -or -not (Test-Path -LiteralPath $result)) -and $clock.Elapsed.TotalSeconds -lt 480)
            if ($task.State -eq 'Running' -or -not (Test-Path -LiteralPath $result)) { throw ('Independent notification baseline did not finish. Task result: '+(Get-ScheduledTaskInfo -TaskName $name).LastTaskResult) }
            $baseline = Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
            $baseline | Add-Member NoteProperty faults @(Get-WinEvent -FilterHashtable @{LogName='Application';StartTime=$started;Id=1000} -ErrorAction SilentlyContinue | Select-Object TimeCreated,ProviderName,Id,Message)
            $baseline | Add-Member NoteProperty reports @(foreach($root in 'ReportArchive','ReportQueue') {
                Get-ChildItem -LiteralPath (Join-Path $env:ProgramData ('Microsoft\Windows\WER\'+$root)) -Directory -ErrorAction SilentlyContinue |
                    Where-Object {$_.Name -like '*svchost*' -and $_.LastWriteTime -ge $started.AddHours(-2)} |
                    ForEach-Object {$report=Join-Path $_.FullName 'Report.wer';if(Test-Path -LiteralPath $report){[pscustomobject]@{path=$report;report=[IO.File]::ReadAllText($report)}}}
            })
            $baseline
        } finally {
            Stop-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
            Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue
        }
    }
    $diagnostic | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $OutputPath -Encoding utf8
} finally { Remove-PSSession -Session $session }
