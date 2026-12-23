$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
# Exercise the real probe with duplicate ApplicationFrameWindow entries, as seen
# on the replacement-shell desktop. All desktop access is mocked; cleanup throws
# before the probe can send Alt+F4 to this machine.
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'acceptance/Tray.ps1')
$actual = [pscustomobject]@{ Handle=11; Title='Settings' }
function Get-Process { param($Name,$ErrorAction) }
function Close-OpenPopups {}
function Get-HostWindows { [pscustomobject]@{Handle=1;Title='SubZeroDev.WindowManager panel'} }
function Get-UiaItems { param($Handle) [pscustomobject]@{Type='Button';Name='Network'} }
function Get-Center { param($Item) [pscustomobject]@{X=1;Y=1} }
function Click-At { param($X,$Y) }
function Get-PopupWindows { [pscustomobject]@{Handle=2} }
function Find-UiaItem { param($Handle,$NameLike) [pscustomobject]@{Name=$NameLike} }
function Wait-Until { param($Condition,$TimeoutMs) & $Condition }
function Get-TopWindows { [pscustomobject]@{Handle=10;Title='Settings'}; $actual }
function Get-ForegroundInfo { $actual }
function Save-Screen { param($Name) 'mock-screen.png' }
function Save-UiaDump { param($Handle,$Name) 'mock-uia.json' }
function Add-Observation { param($Gate,$Check,$Verdict,$Detail,$Evidence) }
function Set-ForegroundByClick {
    param($Window)
    if ($Window.Handle -eq $actual.Handle) { throw 'Reached actual foreground Settings frame.' }
    throw 'Selected stale Settings frame.'
}
try { Invoke-ProbeNativeIndicatorSettings; throw 'Probe unexpectedly reached real keyboard input.' }
catch { if ($_.Exception.Message -cne 'Reached actual foreground Settings frame.') { throw } }
'PASS: Settings acceptance selects the actual foreground page rather than a stale duplicate frame.'
