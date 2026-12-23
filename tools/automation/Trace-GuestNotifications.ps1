<# Profile the installed production worker in the disposable VM, without restoring its checkpoint. #>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$VMName,
    [Parameter(Mandatory)][pscredential]$Credential,
    [Parameter(Mandatory)][string]$StandardUser,
    [Parameter(Mandatory)][string]$TraceToolDirectory,
    [Parameter(Mandatory)][string]$OutputDirectory,
    [switch]$KernelCpu
)
$ErrorActionPreference = 'Stop'
if ((Get-VM -Name $VMName).State -ne 'Running') { throw 'The diagnostic VM must already be running.' }
# The guest is deliberately offline. Download the profiler runtime on the host,
# then transfer it over PowerShell Direct with the trace tool.
$hostRuntime = Join-Path $TraceToolDirectory 'runtime'
if (-not $KernelCpu -and -not (Test-Path -LiteralPath (Join-Path $hostRuntime 'dotnet.exe'))) {
    $installer = Join-Path $TraceToolDirectory 'dotnet-install.ps1'
    Invoke-WebRequest -Uri 'https://dot.net/v1/dotnet-install.ps1' -OutFile $installer
    & $installer -Runtime dotnet -Channel 8.0 -Architecture x64 -InstallDir $hostRuntime -NoPath
    if (-not (Test-Path -LiteralPath (Join-Path $hostRuntime 'dotnet.exe'))) { throw 'Profiler runtime installation failed on the host.' }
}
if ($KernelCpu) {
    [IO.Directory]::CreateDirectory($TraceToolDirectory) | Out-Null
    $perfView = Join-Path $TraceToolDirectory 'PerfView.exe'
    Invoke-WebRequest -Uri 'https://github.com/microsoft/perfview/releases/download/v4.0.2/PerfView.exe' -OutFile $perfView
}
$session = New-PSSession -VMName $VMName -Credential $Credential
$collector = $null
$folder = $null
try {
    $folder = Invoke-Command -Session $session -ArgumentList $StandardUser -ScriptBlock {
        param($user)
        $sid = ([Security.Principal.NTAccount]$user).Translate([Security.Principal.SecurityIdentifier]).Value
        $path = [IO.Directory]::CreateDirectory((Join-Path $env:ProgramData ('WM-CPU-' + [guid]::NewGuid().ToString('N')))).FullName
        $acl = Get-Acl -LiteralPath $path
        $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new([Security.Principal.SecurityIdentifier]::new($sid),'Modify','ContainerInherit,ObjectInherit','None','Allow'))
        Set-Acl -LiteralPath $path -AclObject $acl
        $path
    }
    Copy-Item -LiteralPath $TraceToolDirectory -Destination "$folder/trace-tool" -ToSession $session -Recurse
    if ($KernelCpu) {
        $collector = Invoke-Command -Session $session -ArgumentList $folder -ScriptBlock {
            param($folder)
            $ErrorActionPreference='Stop'
            New-Item -ItemType File -Path (Join-Path $folder 'kernel-cpu') | Out-Null
            $name=(Split-Path $folder -Leaf)+'-kernel'
            $exe=Join-Path $folder 'trace-tool/PerfView.exe'
            $etl=Join-Path $folder 'notifications.etl'
            $arguments='/AcceptEula /NoGui /CircularMB:128 /BufferSizeMB:64 /MaxCollectSec:210 /LogFile:"'+(Join-Path $folder 'kernel-collect.log')+'" collect "'+$etl+'"'
            $action=New-ScheduledTaskAction -Execute $exe -Argument $arguments
            $principal=New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
            Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Settings (New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 5)) | Out-Null
            Start-ScheduledTask -TaskName $name
            $name
        }
    }
    $source = @'
param([string]$Folder)
$ErrorActionPreference = 'Stop'
Start-Transcript -Path (Join-Path $Folder 'profile-transcript.txt') -Force | Out-Null
$install = Join-Path $env:LOCALAPPDATA 'WindowManager-acceptance'
foreach ($module in 'Common','Probes','Extended','Recovery','FreshSignIn') { . (Join-Path $install ('acceptance/' + $module + '.ps1')) }
$null = Assert-DisposableVm -Acknowledged
$script:Acc = [pscustomobject]@{Install=$install;Exe=(Join-Path $install 'SubZeroDev.WindowManager.exe');DataRoot=(Join-Path $env:LOCALAPPDATA 'SubZeroDev/WindowManager');Results=(Join-Path $install 'acceptance-results')}
$kernel = Test-Path -LiteralPath (Join-Path $Folder 'kernel-cpu')
$runtime = Join-Path $Folder 'trace-tool/runtime'
if (-not $kernel) {
    if (-not (Test-Path -LiteralPath (Join-Path $runtime 'dotnet.exe'))) { throw 'Profiler runtime transfer failed.' }
    $trace = @(Get-ChildItem -LiteralPath (Join-Path $Folder 'trace-tool/.store') -Filter 'dotnet-trace.dll' -Recurse)
    if ($trace.Count -ne 1) { throw 'Expected exactly one installed profiler assembly.' }
    $trace = $trace[0].FullName
    $dotnet = Join-Path $runtime 'dotnet.exe'
}
$samples = @()
try {
    Stop-WindowManager
    # Invoke the profiler assembly through its private runtime. Never export
    # DOTNET_ROOT: the shell's framework-dependent plugins use their own runtime.
    $guardian = Start-RecoveryGuardian
    $worker = @(Get-Process 'SubZeroDev.WindowManager.Plugins.Notifications' -ErrorAction Stop)
    if ($worker.Count -ne 1) { throw 'Expected one production notification worker.' }
    if (Get-Process explorer -ErrorAction SilentlyContinue) { throw 'The diagnostic must run without Explorer.' }
    if (-not $kernel) {
        $p = Start-Process -FilePath $dotnet -ArgumentList ('"{0}" collect --process-id {1} --profile dotnet-sampled-thread-time --duration 00:00:02:15 --output "{2}"' -f $trace,$worker[0].Id,(Join-Path $Folder 'notifications.nettrace')) -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $Folder 'trace.stdout.txt') -RedirectStandardError (Join-Path $Folder 'trace.stderr.txt')
        $null = $p.Handle
    }
    for ($i=0; $i -lt 14; $i++) {
        $worker[0].Refresh(); $cpu=$worker[0].TotalProcessorTime.TotalSeconds; $timer=[Diagnostics.Stopwatch]::StartNew()
        Start-Sleep -Seconds 10
        if (-not $kernel -and $p.HasExited -and $p.ExitCode -ne 0) { throw "Profiler exited with $($p.ExitCode)." }
        $worker[0].Refresh()
        $samples += [pscustomobject]@{utc=[DateTime]::UtcNow.ToString('o');pid=$worker[0].Id;cpuSeconds=($worker[0].TotalProcessorTime.TotalSeconds-$cpu);seconds=$timer.Elapsed.TotalSeconds}
        $samples | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $Folder 'cpu.json') -Encoding UTF8
    }
    if (-not $kernel) {
        if (-not $p.WaitForExit(30000)) { throw 'Profiler did not finish its bounded collection.' }
        if ($p.ExitCode -ne 0) { throw "Profiler exited with $($p.ExitCode)." }
        & $dotnet $trace report (Join-Path $Folder 'notifications.nettrace') topN -n 40 --inclusive > (Join-Path $Folder 'top-inclusive.txt')
        if ($LASTEXITCODE -ne 0) { throw 'Inclusive profiler report failed.' }
        & $dotnet $trace report (Join-Path $Folder 'notifications.nettrace') topN -n 40 > (Join-Path $Folder 'top-exclusive.txt')
        if ($LASTEXITCODE -ne 0) { throw 'Exclusive profiler report failed.' }
    }
} finally {
    $logs = Join-Path $script:Acc.DataRoot 'logs'
    @(Get-ChildItem -LiteralPath $logs -Filter '*.log' -ErrorAction SilentlyContinue | ForEach-Object {
        [pscustomobject]@{name=$_.Name;lines=@(Get-Content -LiteralPath $_.FullName -Tail 160)}
    }) | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $Folder 'shell-logs.json') -Encoding UTF8
    Stop-WindowManager
    if (-not (Test-ExplorerShell)) { Start-Process -FilePath (Join-Path $env:WINDIR 'explorer.exe') -WindowStyle Hidden | Out-Null }
}
'@
    Invoke-Command -Session $session -ArgumentList $folder,$source,$StandardUser -ScriptBlock {
        param($folder,$source,$user)
        $ErrorActionPreference='Stop'
        $script = Join-Path $folder 'profile.ps1'
        [IO.File]::WriteAllText($script,$source)
        $command = 'try { & "' + $script + '" -Folder "' + $folder + '" } catch { $_ | Format-List * -Force | Out-String | Set-Content -LiteralPath "' + (Join-Path $folder 'error.txt') + '"; exit 1 }'
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand $encoded"
        $name = Split-Path $folder -Leaf
        $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
        Register-ScheduledTask -TaskName $name -Action $action -Principal $principal -Settings (New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 8)) | Out-Null
        try {
            Start-ScheduledTask -TaskName $name
            $timer=[Diagnostics.Stopwatch]::StartNew()
            do { Start-Sleep -Seconds 2; $task=Get-ScheduledTask -TaskName $name; $info=Get-ScheduledTaskInfo -TaskName $name } while (($task.State -in 'Running','Queued' -or $info.LastTaskResult -eq 267011) -and $timer.Elapsed.TotalMinutes -lt 8)
            if ($task.State -in 'Running','Queued' -or $info.LastTaskResult -ne 0) { throw ('Production notification profiling failed. Task result: '+$info.LastTaskResult) }
        } finally { Stop-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue; Unregister-ScheduledTask -TaskName $name -Confirm:$false }
    }
    if ($collector) {
        Invoke-Command -Session $session -ArgumentList $collector -ScriptBlock {
            param($name)
            $ErrorActionPreference='Stop'
            $timer=[Diagnostics.Stopwatch]::StartNew()
            do { Start-Sleep -Seconds 2; $task=Get-ScheduledTask -TaskName $name; $info=Get-ScheduledTaskInfo -TaskName $name } while (($task.State -in 'Running','Queued' -or $info.LastTaskResult -eq 267011) -and $timer.Elapsed.TotalMinutes -lt 5)
            if ($task.State -in 'Running','Queued' -or $info.LastTaskResult -ne 0) { throw ('Kernel CPU collection failed: '+$info.LastTaskResult) }
        }
    }
} finally {
    if ($collector) {
        Invoke-Command -Session $session -ArgumentList $collector -ScriptBlock {
            param($name)
            Stop-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
            Unregister-ScheduledTask -TaskName $name -Confirm:$false -ErrorAction SilentlyContinue
        }
    }

    if ($folder) {
        [IO.Directory]::CreateDirectory($OutputDirectory) | Out-Null
        foreach ($file in 'notifications.nettrace','notifications.etl.zip','notifications.etl','kernel-collect.log','cpu.json','trace.stdout.txt','trace.stderr.txt','top-inclusive.txt','top-exclusive.txt','profile-transcript.txt','error.txt','shell-logs.json') {
            try { Copy-Item -LiteralPath "$folder/$file" -FromSession $session -Destination $OutputDirectory -ErrorAction Stop }
            catch { Write-Warning "Could not collect ${file}: $($_.Exception.Message)" }
        }
    }
    Remove-PSSession -Session $session
}
if ($KernelCpu) {
    $etl=Join-Path $OutputDirectory 'notifications.etl.zip'
    if (-not (Test-Path -LiteralPath $etl)) { $etl=Join-Path $OutputDirectory 'notifications.etl' }
    if (-not (Test-Path -LiteralPath $etl)) { throw 'Kernel CPU collector produced no trace.' }
    $report = Start-Process -FilePath $perfView -ArgumentList ('/AcceptEula /NoGui /LogFile:"{0}" UserCommand SaveCPUStacksAsCsv "{1}" SubZeroDev.WindowManager.Plugins.Notifications 10 GreatestMSec' -f (Join-Path $OutputDirectory 'kernel-report.log'),$etl) -PassThru -WindowStyle Hidden
    if (-not $report.WaitForExit(180000)) { $report.Kill(); throw 'Kernel CPU report timed out.' }
    if ($report.ExitCode -ne 0) { throw ('Kernel CPU report failed: '+$report.ExitCode) }
}
