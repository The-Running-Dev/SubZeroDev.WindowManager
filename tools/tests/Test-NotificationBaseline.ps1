# Execute the generated standard-user recovery script with desktop operations mocked.
$ErrorActionPreference = 'Stop'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$tokens=$null; $errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'tools\automation\Test-GuestNotificationBaseline.ps1'),[ref]$tokens,[ref]$errors)
if($errors.Count){throw ($errors | Out-String)}
$source=$ast.Find({param($node) $node -is [Management.Automation.Language.StringConstantExpressionAst] -and $node.Value.Contains('$recovery = [pscustomobject]')},$true).Value
if(-not $source){throw 'Generated guest entry point was not found.'}
$root=Join-Path $env:TEMP ('wm-baseline-test-'+[guid]::NewGuid().ToString('N'))
$probe=Join-Path $root 'notification-fixture\probe'
$modules=Join-Path $root 'acceptance'
[IO.Directory]::CreateDirectory($probe) | Out-Null
[IO.Directory]::CreateDirectory($modules) | Out-Null
[IO.Directory]::CreateDirectory((Join-Path $root 'acceptance-results')) | Out-Null
[IO.File]::WriteAllText((Join-Path $root 'acceptance-results\fresh-signin-state.json'),'{}')
$mocks=@'
function Assert-DisposableVm { param([switch]$Acknowledged) if(-not $Acknowledged){throw 'Missing VM acknowledgement'}; $script:events.Add('guard') }
function Invoke-SignInRegistration { param($Mode) $script:events.Add('registration-'+$Mode) }
function Stop-WindowManager { $script:events.Add('stop'); $script:wm=$false }
function Restore-SignInFixture { param($State) $script:events.Add('restore-fixture') }
function Test-ExplorerShell { return $script:explorer }
function Wait-Until { param($TimeoutMs,$Condition) & $Condition }
function Get-Process {
    param($Name,$Id,$ErrorAction)
    if($Id){return [pscustomobject]@{SessionId=1}}
    foreach($item in @($Name)) {
        if($item -eq 'explorer' -and $script:explorer){[pscustomobject]@{SessionId=1;ProcessName='explorer';Id=99}}
        if($item -eq 'SubZeroDev.WindowManager' -and $script:wm){[pscustomobject]@{SessionId=1;ProcessName=$item;Id=100}}
    }
}
function Start-Process {
    param($FilePath,$WorkingDirectory,[switch]$PassThru)
    if($FilePath -like '*explorer.exe'){$script:events.Add('start-explorer');if(-not $script:failExplorer){$script:explorer=$true};return}
    throw 'test stopped before native producer'
}
'@
[IO.File]::WriteAllText((Join-Path $modules 'Common.ps1'),$mocks)
foreach($name in 'Recovery','FreshSignIn'){[IO.File]::WriteAllText((Join-Path $modules ($name+'.ps1')),'')}
foreach($case in 'recover','explorer-fails','strict') {
    & {
        $script:events=New-Object 'Collections.Generic.List[string]'
        $script:wm=$true; $script:explorer=$false; $script:failExplorer=$case -eq 'explorer-fails'
        . (Join-Path $modules 'Common.ps1')
        $result=Join-Path $root ($case+'.json')
        $fault=try { & ([scriptblock]::Create($source)) -Probe $probe -Result $result -RestoreExplorer:($case -ne 'strict'); $null } catch {$_.Exception.Message}
        $record=Get-Content -LiteralPath $result -Raw | ConvertFrom-Json
        if($case -eq 'strict') {
            if($fault -ne 'WindowManager must be stopped for the independent Explorer baseline.' -or $script:events.Count){throw 'Strict baseline changed the desktop.'}
        } elseif($case -eq 'explorer-fails') {
            if($fault -ne 'Explorer did not take ownership during diagnostic recovery.' -or $record.recovery.completed){throw 'Failed recovery was reported as successful.'}
        } else {
            if($fault -ne 'test stopped before native producer' -or -not $record.recovery.completed){throw ('Recovery entry point failed: '+$fault)}
            if(($script:events -join ',') -ne 'guard,registration-off,stop,restore-fixture,start-explorer'){throw 'Recovery order changed.'}
            if(-not @($record.recovery.processesBefore | Where-Object ProcessName -eq 'SubZeroDev.WindowManager').Count){throw 'Original failed desktop evidence was lost.'}
        }
        "PASS: baseline $case through generated guest entry point."
    }
}
"Evidence retained: $root"
