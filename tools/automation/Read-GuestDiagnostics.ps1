<# Read-only diagnosis of the existing disposable fixture; no restore, restart or desktop input. #>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$VMName,
    [Parameter(Mandatory)][pscredential]$Credential,
    [Parameter(Mandatory)][string]$OutputPath
)
$ErrorActionPreference = 'Stop'
if ((Get-VM -Name $VMName).State -ne 'Running') { throw 'The diagnostic VM must already be running.' }
$session = New-PSSession -VMName $VMName -Credential $Credential
try {
    $diagnostic = Invoke-Command -Session $session -ScriptBlock {
        [pscustomobject]@{
            utc = [DateTime]::UtcNow.ToString('o')
            boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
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
