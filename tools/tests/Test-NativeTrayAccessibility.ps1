$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'acceptance/Tray.ps1')
# Compile the real COM helper in both supported shells without querying a window
# or sending any input to the development desktop.
if (@(Get-NativeAccessibleMenuItems -Handle 0).Count) { throw 'A null menu handle must not produce an item.' }
$script:legacyCalls=0
$script:item=[pscustomobject]@{Name='WM-ACC-TRAY action';Type='MenuItem';Enabled=$true;Left=101;Top=102;Right=190;Bottom=120}
function Get-TopWindows { param($ProcessId) [pscustomobject]@{Handle=77;Left=100;Top=100;Right=200;Bottom=130} }
function Find-UiaItem { param($Handle,$NameLike) }
function Get-NativeAccessibleMenuItems { param($Handle) $script:legacyCalls++; $script:item }
$found=Find-NativeTrayMenuEntry -ProcessId 5
if (-not $found -or $found.Name -ne 'WM-ACC-TRAY action' -or $script:legacyCalls -ne 1) { throw 'A real MSAA menu entry must remain selectable when UIA reports no children.' }
foreach ($change in @(@{Name='Other action'},@{Enabled=$false},@{Type='Pane'},@{Left=99},@{Bottom=131},@{Right=101})) {
    $saved=$script:item.PSObject.Copy()
    foreach($key in $change.Keys){$script:item.$key=$change[$key]}
    if (Find-NativeTrayMenuEntry -ProcessId 5) { throw ('Invalid legacy entry was accepted: '+($change|ConvertTo-Json -Compress)) }
    $script:item=$saved
}
Write-Host 'PASS: Tray menu fallback requires the exact enabled menu item inside its app-owned visible window.'
