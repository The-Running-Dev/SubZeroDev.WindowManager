<# Read-only diagnosis of the existing disposable fixture; no restore, restart or desktop input. #>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$VMName,
    [Parameter(Mandatory)][pscredential]$Credential,
    [Parameter(Mandatory)][string]$OutputPath,
    [string]$StandardUser
)
$ErrorActionPreference = 'Stop'
if ((Get-VM -Name $VMName).State -ne 'Running') { throw 'The diagnostic VM must already be running.' }
$session = New-PSSession -VMName $VMName -Credential $Credential
try {
    $diagnostic = Invoke-Command -Session $session -ArgumentList $StandardUser -ScriptBlock {
        param($standardUser)
        $profile = $null
        if ($standardUser) {
            $sid = ([Security.Principal.NTAccount]$standardUser).Translate([Security.Principal.SecurityIdentifier]).Value
            $profile = Get-CimInstance Win32_UserProfile | Where-Object SID -eq $sid
            if (-not $profile) { throw 'The requested diagnostic account has no profile.' }
        }
        [pscustomobject]@{
            utc = [DateTime]::UtcNow.ToString('o')
            boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
            terminalSessions = @(& "$env:WINDIR/System32/quser.exe" 2>&1 | ForEach-Object { "$_" })
            interactiveLogons = @(Get-CimInstance Win32_LogonSession |
                Where-Object LogonType -in 2,10,11 | Select-Object LogonId,LogonType,StartTime)
            sessionProcesses = @(Get-Process | Where-Object SessionId -gt 0 |
                Select-Object ProcessName,Id,SessionId,StartTime)
            sessionEvents = @(Get-WinEvent -FilterHashtable @{
                LogName='Microsoft-Windows-TerminalServices-LocalSessionManager/Operational'
                StartTime=(Get-Date).AddHours(-6); Id=21,22,23,24,25
            } -MaxEvents 100 -ErrorAction SilentlyContinue |
                Select-Object TimeCreated,Id,Message)
            sleepCapabilities = @(& "$env:WINDIR/System32/powercfg.exe" /a 2>&1 | ForEach-Object { "$_" })
            processes = @(Get-Process explorer,SubZeroDev.WindowManager,SubZeroDev.WindowManager.Host -ErrorAction SilentlyContinue | Select-Object ProcessName,Id,SessionId,StartTime)
            guardianLogs = @(if ($profile) {
                $logs = Join-Path $profile.LocalPath 'AppData\Local\SubZeroDev\WindowManager\logs'
                Get-ChildItem -LiteralPath $logs -Filter '*guardian*' -File -ErrorAction SilentlyContinue |
                    Sort-Object LastWriteTime -Descending | Select-Object -First 4 |
                    ForEach-Object { [pscustomobject]@{ name=$_.Name; modified=$_.LastWriteTimeUtc; lines=@(Get-Content -LiteralPath $_.FullName -Tail 160) } }
            })
            services = @(Get-CimInstance Win32_Service -Filter "Name LIKE 'Wpn%'" |
                Select-Object Name, State, StartMode, ProcessId, ExitCode)
            faults = @(foreach ($log in 'Application','System') {
                Get-WinEvent -FilterHashtable @{ LogName=$log; StartTime=(Get-Date).AddHours(-6); Level=1,2 } -MaxEvents 150 -ErrorAction SilentlyContinue |
                    Where-Object { $_.ProviderName -in 'Application Error','Windows Error Reporting','Service Control Manager' } |
                    Select-Object TimeCreated, ProviderName, Id, Message
            })
        }
    }
    $diagnostic | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputPath -Encoding utf8
} finally { Remove-PSSession -Session $session }
