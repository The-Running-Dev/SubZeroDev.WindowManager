$ErrorActionPreference='Stop'
& {
    . (Join-Path $PSScriptRoot '../acceptance/Tray.ps1')
    function Get-HostWindows { [pscustomobject]@{Title='SubZeroDev.WindowManager panel';Handle=50} }
    $script:items=@(
        [pscustomobject]@{Name='WM-ACC-TRAY';Type='ToolTip';AutomationId='';Enabled=$true;Left=516;Top=696;Right=672;Bottom=728},
        [pscustomobject]@{Name='WM-ACC-TRAY';Type='Text';AutomationId='';Enabled=$true;Left=526;Top=703;Right=662;Bottom=719},
        [pscustomobject]@{Name='WM-ACC-TRAY';Type='Button';AutomationId='icon';Enabled=$true;Left=580;Top=737;Right=606;Bottom=761}
    )
    function Get-UiaItems { param($Handle) $script:items }
    function Find-UiaItem { param($Handle,$NameLike) $script:items | Where-Object Name -like $NameLike | Select-Object -First 1 }
    $found=Find-NativeTrayIcon -Name 'WM-ACC-TRAY'
    if (-not $found -or $found.Type -ne 'Button' -or $found.Top -ne 737) {throw 'The tray target must be the actual icon button, not its same-name tooltip.'}
    $button=$script:items[-1]
    foreach ($change in @(@{Enabled=$false},@{AutomationId='other'},@{Name='WM-ACC-TRAY other'},@{Right=580},@{Bottom=737})) {
        $script:items[-1]=$button.PSObject.Copy()
        foreach($key in $change.Keys){$script:items[-1].$key=$change[$key]}
        if (Find-NativeTrayIcon -Name 'WM-ACC-TRAY') {throw 'Invalid tray target accepted.'}
    }
    $script:items=$script:items[0..1]
    if (Find-NativeTrayIcon -Name 'WM-ACC-TRAY') {throw 'A tooltip alone cannot stand in for the missing icon.'}
}
Write-Host 'PASS: Native tray clicks target the exact enabled icon button even when its tooltip appears first.'
