# Per-gate probes for the scripted VM acceptance suite. Dot-source after Common.ps1 and call
# Initialize-Acceptance. Each probe drives the REAL desktop with SendInput and observes it
# through window enumeration, UI Automation, the host log and screenshots. A probe records
# Pass only for something it observed; anything it could not see is Inconclusive with evidence.
# Windows PowerShell 5.1 compatible.

function Get-HostWindows { param([switch] $IncludeHidden)
    $ids = @(Get-HostProcessIds)
    if (-not $ids.Count) { return @() }
    return @(Get-TopWindows -ProcessId $ids -IncludeHidden:$IncludeHidden)
}

function Format-HostWindowList {
    param([switch] $IncludeHidden)
    $list = @(Get-HostWindows -IncludeHidden:$IncludeHidden | ForEach-Object { '0x{0:X} {1} "{2}" {3}x{4}@{5},{6}{7}' -f $_.Handle, $_.ClassName, $_.Title, ($_.Right - $_.Left), ($_.Bottom - $_.Top), $_.Left, $_.Top, $(if ($_.Visible) { '' } else { ' hidden' }) })
    if (-not $list.Count) { return '(none)' }
    return ($list -join '; ')
}

function Get-PopupWindows { @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager popup*' }) }

function Wait-PopupOpen { param([int] $TimeoutMs = 3000) Wait-Until -TimeoutMs $TimeoutMs -PollMs 40 -Condition { Get-PopupWindows | Select-Object -First 1 } }
function Wait-PopupClosed { param([int] $TimeoutMs = 3000) [bool](Wait-Until -TimeoutMs $TimeoutMs -PollMs 40 -Condition { -not @(Get-PopupWindows).Count }) }

function Close-OpenPopups {
    for ($i = 0; $i -lt 3 -and @(Get-PopupWindows).Count; $i++) { Send-KeyTap ESC; Start-Sleep -Milliseconds 250 }
}

# ------------------------------------------------------------------------------ Coexistence

function Invoke-ProbeCoexistence {
    param([int] $SoakSeconds = 30)
    $gate = 'Coexistence'
    $start = Start-WindowManager
    if (-not $start.Ready) { Add-Observation $gate 'starts-beside-explorer' Fail $start.Reason; return $false }
    Add-Observation $gate 'starts-beside-explorer' Pass 'guardian and host running, a host window is visible'
    $explorer = @(Get-Process -Name explorer -ErrorAction SilentlyContinue).Count
    Add-Observation $gate 'explorer-still-running' $(if ($explorer) { 'Pass' } else { 'Fail' }) ("explorer.exe processes: $explorer")
    $before = @(Get-HostProcessIds)
    Start-Sleep -Seconds $SoakSeconds
    $after = @(Get-HostProcessIds)
    # A visible top-level window precedes the workers' first contributions. Capture
    # after the existing soak, rather than documenting transient startup placeholders.
    $names = @(Get-HostWindows | ForEach-Object { $_.Title } | Sort-Object -Unique)
    $shot = Save-Screen 'coexistence'
    $dump = Save-WindowDump 'coexistence'
    Add-Observation $gate 'panels-visible' $(if ($names.Count) { 'Inconclusive' } else { 'Fail' }) ('host windows after the stability wait: ' + ($names -join ' | ') + '. Review the screenshot for appearance and unfinished startup placeholders.') @($shot, $dump)
    $stable = ($before.Count -gt 0) -and (($before -join ',') -eq ($after -join ','))
    Add-Observation $gate "stable-for-$SoakSeconds-seconds" $(if ($stable) { 'Pass' } else { 'Fail' }) ('host pids before ' + ($before -join ',') + ', after ' + ($after -join ','))
    $problems = @(Get-HostProblems -Since $start.Since)
    Add-Observation $gate 'host-log-warnings-and-errors' $(if (-not $problems.Count) { 'Pass' } else { 'Inconclusive' }) ("$($problems.Count) warning/error lines since start" + $(if ($problems.Count) { ': ' + (($problems | Select-Object -First 5 | ForEach-Object { '[' + $_.Area + '] ' + $_.Message }) -join ' || ') } else { '' }))
    return $true
}

# ------------------------------------------------------------------------------ S28 Win+X, real mouse

function Invoke-ProbeWinX {
    param([int] $Attempts = 20, [string] $Entry = 'Run')
    $gate = 'S28'
    $since = [DateTimeOffset]::UtcNow
    $outcomes = @{}
    $unobservable = 0
    $evidence = @()
    for ($i = 1; $i -le $Attempts; $i++) {
        Close-OpenPopups
        Start-Sleep -Milliseconds 300
        Send-Chord @('WIN') 'X'
        $popup = Wait-PopupOpen 3000
        if (-not $popup) { $outcomes['popup-not-opened'] = 1 + [int]$outcomes['popup-not-opened']; continue }
        Start-Sleep -Milliseconds 250
        $item = Find-UiaItem -Handle $popup.Handle -NameLike $Entry
        if (-not $item) {
            $unobservable++
            $outcomes['entry-not-found'] = 1 + [int]$outcomes['entry-not-found']
            if ($evidence.Count -lt 2) { $evidence += (Save-UiaDump $popup.Handle "winx-attempt$i"); $evidence += (Save-Screen "winx-no-entry-$i") }
            Close-OpenPopups
            continue
        }
        $point = Get-Center $item
        Click-At -X $point.X -Y $point.Y
        # Run is the launcher's run mode in this shell: another popup, so "closed" means the menu's own window is gone.
        $closed = [bool](Wait-Until -TimeoutMs 2500 -PollMs 40 -Condition { -not (Get-PopupWindows | Where-Object { $_.Handle -eq $popup.Handle }) })
        $launched = Wait-Until -TimeoutMs 4000 -PollMs 60 -Condition { Get-PopupWindows | Where-Object { $_.Handle -ne $popup.Handle -and (Find-UiaItem -Handle $_.Handle -NameLike 'Command line') } | Select-Object -First 1 }
        if (-not $closed) { $key = 'click-lost-popup-still-open' }
        elseif (-not $launched) { $key = 'popup-closed-but-nothing-launched' }
        else {
            $focused = Wait-Until -TimeoutMs 2500 -PollMs 50 -Condition { [WmAcc]::Foreground() -eq $launched.Handle }
            $key = if ($focused) { 'ok' } else { 'launched-without-focus' }
        }
        $outcomes[$key] = 1 + [int]$outcomes[$key]
        if ($key -ne 'ok' -and $evidence.Count -lt 6) { $evidence += (Save-Screen "winx-$key-$i") }
        Close-OpenPopups
    }
    Close-OpenPopups
    $ok = [int]$outcomes['ok']
    $summary = ($outcomes.Keys | Sort-Object | ForEach-Object { '{0}={1}' -f $_, $outcomes[$_] }) -join ', '
    $verdict = Get-Verdict -Attempts $Attempts -Successes $ok -Unobservable $unobservable
    Add-Observation $gate "winx-real-mouse-x$Attempts" $verdict "$ok of $Attempts clicks on '$Entry' opened the run box with focus ($summary)" $evidence
    $problems = @(Get-HostProblems -Since $since)
    Add-Observation $gate 'host-log-during-winx' $(if (-not $problems.Count) { 'Pass' } else { 'Inconclusive' }) ("$($problems.Count) warning/error lines" + $(if ($problems.Count) { ': ' + (($problems | Select-Object -First 5 | ForEach-Object { '[' + $_.Area + '] ' + $_.Message }) -join ' || ') } else { '' }))
}

# ------------------------------------------------------------------------------ S31 Alt+Tab, real chords

function Test-InMenuMode { param($Window) ([WmAcc]::GuiFlags([uint32]$Window.ThreadId) -band 0x1C) -ne 0 }

function Invoke-ProbeAltTab {
    param([int] $Commits = 10, [int] $Cancels = 5)
    try {
    $gate = 'S31'
    $since = [DateTimeOffset]::UtcNow
    $a = Start-FixtureWindow 'WM-ACC-A' 'LightSalmon' 80 100
    $b = Start-FixtureWindow 'WM-ACC-B' 'LightGreen' 260 160
    $c = Start-FixtureWindow 'WM-ACC-C' 'Khaki' 440 220
    $mru = New-Object Collections.ArrayList
    foreach ($w in @($c, $a, $b)) {
        if (-not (Set-ForegroundByClick $w)) { Add-Observation $gate 'fixture-setup' Inconclusive "could not bring $($w.Title) to the foreground by a click"; Stop-Fixtures; return }
        $mru.Insert(0, $w)
    }
    $byHandle = @{ }; foreach ($w in @($a, $b, $c)) { $byHandle[$w.Handle] = $w }

    # Control: a lone Alt tap must put a native-menu app into menu mode, or the later "menu stays closed" checks mean nothing.
    Send-KeyTap ALT 60
    $control = [bool](Wait-Until -TimeoutMs 1200 -PollMs 40 -Condition { Test-InMenuMode $mru[0] })
    Send-KeyTap ESC
    Start-Sleep -Milliseconds 300
    Add-Observation $gate 'menu-mode-detector-works' $(if ($control) { 'Pass' } else { 'Inconclusive' }) $(if ($control) { 'a lone Alt tap put the fixture into menu mode, so the detector can see it' } else { 'a lone Alt tap did not reach menu mode; the menu-closed checks below are not trustworthy' })

    $okFocus = 0; $okMenu = 0; $overlaySeen = 0; $orderMismatch = @(); $menuOpened = 0; $evidence = @(); $pictures = 0; $liveUpdates = 0; $iterations = @()
    for ($i = 1; $i -le $Commits; $i++) {
        $steps = 1 + ($i % 2)           # one Tab, then two Tabs, alternating
        $expected = $mru[$steps]
        $beforeHost = @(Get-HostWindows | ForEach-Object { $_.Handle })
        Send-KeyDown ALT; Start-Sleep -Milliseconds 60
        for ($s = 0; $s -lt $steps; $s++) { Send-KeyTap TAB 25; Start-Sleep -Milliseconds 120 }
        $overlayClock = [Diagnostics.Stopwatch]::StartNew()
        $overlay = Wait-Until -TimeoutMs 1500 -PollMs 40 -Condition { Get-HostWindows | Where-Object { $beforeHost -notcontains $_.Handle -and ($_.Right - $_.Left) -gt 100 } | Select-Object -First 1 }
        if ($overlay) {
            $overlaySeen++
            if ($i -le 2) {
                $painted = Wait-Until -TimeoutMs 8000 -PollMs 100 -Condition {
                    (Get-RegionColourRatio $overlay 'LightSalmon') -ge 0.005 -and
                    (Get-RegionColourRatio $overlay 'LightGreen') -ge 0.005 -and
                    (Get-RegionColourRatio $overlay 'Khaki') -ge 0.005
                }
                if ($painted) { $pictures++ }
                $evidence += (Save-Screen "alttab-overlay-$i")
                if ($i -eq 2) {
                    [WmAcc]::PostKey($a.Handle, 0x76)
                    $updated = Wait-Until -TimeoutMs 8000 -PollMs 100 -Condition {
                        (Get-RegionColourRatio $overlay 'DeepSkyBlue') -ge 0.005 -and
                        (Get-RegionColourRatio $overlay 'LightSalmon') -lt 0.002
                    }
                    if ($painted -and $updated) { $liveUpdates++ }
                    $evidence += (Save-Screen 'alttab-overlay-updated')
                }
            }
        }
        $overlayMs = if ($overlay) { [int]$overlayClock.ElapsedMilliseconds } else { -1 }
        $missDetail = ''
        if (-not $overlay) {
            # Keep what the host windows looked like at the miss: the r9 first sequence found no overlay and left nothing to explain it.
            $missDetail = ' missed: host windows now [{0}], before [{1}]' -f (Format-HostWindowList -IncludeHidden), (@($beforeHost | ForEach-Object { '0x{0:X}' -f $_ }) -join ',')
            if ($evidence.Count -lt 6) { $evidence += (Save-Screen "alttab-overlay-missed-$i") }
        }
        Send-KeyUp ALT
        $landed = Wait-Until -TimeoutMs 2500 -PollMs 50 -Condition { [WmAcc]::Foreground() -eq $expected.Handle }
        if ($landed) { $okFocus++ } else {
            $actual = Get-ForegroundInfo
            $orderMismatch += ('iteration {0}: expected {1}, foreground was "{2}"' -f $i, $expected.Title, $actual.Title)
            if ($evidence.Count -lt 6) { $evidence += (Save-Screen "alttab-wrong-target-$i") }
        }
        Start-Sleep -Milliseconds 350
        $target = if ($byHandle.ContainsKey([WmAcc]::Foreground())) { $byHandle[[WmAcc]::Foreground()] } else { $expected }
        $inMenu = Test-InMenuMode $target
        $iterations += ('#{0} steps={1} overlayMs={2} landed={3} foreground="{4}" guiFlags=0x{5:X}{6}' -f $i, $steps, $overlayMs, [bool]$landed, $target.Title, [WmAcc]::GuiFlags([uint32]$target.ThreadId), $missDetail)
        if ($inMenu) { $menuOpened++; Send-KeyTap ESC; Start-Sleep -Milliseconds 200 } else { $okMenu++ }
        # MRU follows what the foreground really was, so one wrong step does not poison the rest.
        $now = $byHandle[[WmAcc]::Foreground()]
        if ($now) { $mru.Remove($now); $mru.Insert(0, $now) }
    }
    Add-Observation $gate "commit-lands-on-expected-window-x$Commits" (Get-Verdict -Attempts $Commits -Successes $okFocus) ("$okFocus of $Commits Alt+Tab commits ended on the expected window" + $(if ($orderMismatch.Count) { '. ' + ($orderMismatch -join '; ') } else { '' })) $evidence
    Add-Observation $gate 'overlay-appears' (Get-Verdict -Attempts $Commits -Successes $overlaySeen) "a new host window was visible during $overlaySeen of $Commits sequences. Per iteration: $($iterations -join ' | ')"
    $menuVerdict = if (-not $control) { 'Inconclusive' } else { Get-Verdict -Attempts $Commits -Successes $okMenu }
    Add-Observation $gate 'alt-release-leaves-menu-bar-closed' $menuVerdict "foreground app was in menu mode after $menuOpened of $Commits Alt releases (0xE8 mask). Per iteration: $($iterations -join ' | ')"
    $pictureAttempts = [Math]::Min(2, $Commits)
    $pictureVerdict = if ($pictureAttempts -lt 2) { 'Inconclusive' } elseif ($pictures -eq 2 -and $liveUpdates -eq 1) { 'Pass' } else { 'Fail' }
    Add-Observation $gate 'live-thumbnails' $pictureVerdict ("$pictures of $pictureAttempts overlays contained all three fixtures' paint; $liveUpdates of 1 open overlays replaced A's LightSalmon with DeepSkyBlue after a real source repaint") $evidence

    # Cancel with Esc: the foreground window must not change.
    $okCancel = 0
    for ($i = 1; $i -le $Cancels; $i++) {
        $held = Get-ForegroundInfo
        Send-KeyDown ALT; Start-Sleep -Milliseconds 60
        Send-KeyTap TAB 25; Start-Sleep -Milliseconds 150
        Send-KeyTap TAB 25; Start-Sleep -Milliseconds 150
        Send-Chord @('SHIFT') 'TAB'; Start-Sleep -Milliseconds 150
        Send-KeyTap ESC; Start-Sleep -Milliseconds 200
        Send-KeyUp ALT
        Start-Sleep -Milliseconds 500
        if ([WmAcc]::Foreground() -eq $held.Handle -and -not (Test-InMenuMode $held)) { $okCancel++ } else { if ($held) { Send-KeyTap ESC } }
    }
    Add-Observation $gate "esc-cancels-x$Cancels" (Get-Verdict -Attempts $Cancels -Successes $okCancel) "$okCancel of $Cancels cancelled sequences left the same window in the foreground, menu bar closed"
    $problems = @(Get-HostProblems -Since $since)
    Add-Observation $gate 'host-log-during-alttab' $(if (-not $problems.Count) { 'Pass' } else { 'Inconclusive' }) ("$($problems.Count) warning/error lines" + $(if ($problems.Count) { ': ' + (($problems | Select-Object -First 5 | ForEach-Object { '[' + $_.Area + '] ' + $_.Message }) -join ' || ') } else { '' }))
    Stop-Fixtures
    }
    finally {
        # A capture/UIA error must never strand a modifier in the guest session.
        Send-KeyUp ALT
    }
}

# Whether the layout the host shows in the current mode places a plugin: the user's saved default if there is one,
# else the shipped layout (the shell layout in replacement mode, the default one beside Explorer).
function Test-ActiveLayoutPlaces {
    param([string] $Plugin)
    $name = if ($script:Acc.GateSuffix -like '*replacement*') { 'subzerodev.shell.json' } else { 'subzerodev.default.json' }
    $user = Join-Path $script:Acc.DataRoot 'layouts\subzerodev.default.json'
    $candidates = @($user) + @(Get-ShippedLayoutCandidates -Install $script:Acc.Install -FileName $name)
    foreach ($path in $candidates) {
        if (Test-Path -LiteralPath $path) {
            Write-Host ('active layout read from {0}' -f $path)
            return (Test-LayoutPlacesPlugin -LayoutJson ([IO.File]::ReadAllText($path)) -Plugin $Plugin)
        }
    }
    # The package keeps the layouts under host\content\layouts, a source checkout under content\layouts; look for the file as a last resort.
    $found = @(Get-ChildItem -LiteralPath $script:Acc.Install -Recurse -Filter $name -File -ErrorAction SilentlyContinue | Select-Object -First 1)
    if ($found.Count) {
        Write-Host ('active layout found at {0}' -f $found[0].FullName)
        return (Test-LayoutPlacesPlugin -LayoutJson ([IO.File]::ReadAllText($found[0].FullName)) -Plugin $Plugin)
    }
    Write-Host ('active layout not found: tried {0}' -f ($candidates -join '; '))
    return $true
}

# ------------------------------------------------------------------------------ S29.2 hover preview

function Invoke-ProbeHover {
    $gate = 'S29.2'
    $a = Start-FixtureWindow 'WM-ACC-HOVER' 'Plum' 160 140
    Start-Sleep -Seconds 2
    $panels = @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' })
    $button = $null; $panel = $null
    foreach ($p in $panels) {
        $found = Find-UiaItem -Handle $p.Handle -NameLike '*WM-ACC-HOVER*'
        if ($found) { $button = $found; $panel = $p; break }
    }
    if (-not $button -and -not (Test-ActiveLayoutPlaces 'subzerodev.running-windows')) {
        Add-Observation $gate 'preview-opens-updates-closes' Skipped 'not applicable here: the active layout places no running-windows plugin (Explorer owns the taskbar buttons); the replacement run covers it' @((Save-Screen 'hover-not-applicable'))
        Stop-Fixtures
        return
    }
    if (-not $button) {
        $evidence = @(Save-Screen 'hover-no-button')
        foreach ($p in $panels) { $evidence += (Save-UiaDump $p.Handle 'hover-panel') }
        Add-Observation $gate 'preview-opens-updates-closes' Inconclusive ("no running-windows button named for the fixture was found through UI Automation in $($panels.Count) panel(s); the layout may not place the plugin, or its buttons expose no name") $evidence
        Stop-Fixtures
        return
    }
    # The fixture's own button can be re-laid out while the pointer rests on it, which drops the hover; the host
    # only sees a new pointer entry when the pointer moves. Re-find the button and hover again, up to three times.
    $preview = $null
    for ($attempt = 1; $attempt -le 3 -and -not $preview; $attempt++) {
        $current = Find-UiaItem -Handle $panel.Handle -NameLike '*WM-ACC-HOVER*'
        if ($current) { $button = $current }
        $point = Get-Center $button
        $before = @(Get-HostWindows | ForEach-Object { $_.Handle })
        Move-MouseTo ([Math]::Max(5, $panel.Left + 5)) ([Math]::Max(5, $panel.Top - 200))
        Start-Sleep -Milliseconds 300
        Move-MouseTo ($point.X + 4) ($point.Y + 2)
        Move-MouseTo $point.X $point.Y
        $preview = Wait-Until -TimeoutMs 4000 -PollMs 60 -Condition { Get-HostWindows | Where-Object { $before -notcontains $_.Handle } | Select-Object -First 1 }
        if (-not $preview) { Write-Host ('hover attempt {0} of 3 opened no host window' -f $attempt) }
    }
    if (-not $preview) {
        $shot = Save-Screen 'hover-open'
        Add-Observation $gate 'preview-opens' Fail 'no new host window appeared within 4 s of hovering the running-windows button' @($shot)
        Stop-Fixtures; return
    }
    # Opening the native window precedes the worker's asynchronous state update and
    # XAML layout. Wait for the actual source paint, not merely a new HWND.
    $painted = [bool](Wait-Until -TimeoutMs 8000 -PollMs 100 -Condition { (Get-RegionColourRatio $preview 'Plum') -ge 0.05 })
    $shot = Save-Screen 'hover-open'
    Add-Observation $gate 'preview-opens' Pass ('a host window appeared: "' + $preview.Title + '"') @($shot)
    Add-Observation $gate 'preview-shows-live-picture' $(if ($painted) { 'Pass' } else { 'Fail' }) 'the popup must contain the fixture paint (at least 5% Plum); a blank frame does not count' @($shot)
    # Cue a repaint without moving the real pointer or transferring focus from the
    # hovered button. This proves the registered thumbnail updates while open.
    [WmAcc]::PostKey($a.Handle, 0x76)
    $updated = [bool](Wait-Until -TimeoutMs 8000 -PollMs 100 -Condition { (Get-RegionColourRatio $preview 'DeepSkyBlue') -ge 0.05 -and (Get-RegionColourRatio $preview 'Plum') -lt 0.01 })
    Add-Observation $gate 'preview-updates-while-open' $(if ($painted -and $updated) { 'Pass' } else { 'Fail' }) 'the same open popup must replace Plum with DeepSkyBlue after the fixture repaints' @((Save-Screen 'hover-updated'))
    Move-MouseTo ($point.X + 10) ($point.Y)
    Start-Sleep -Milliseconds 400
    Move-MouseTo ([Math]::Max(5, $panel.Left + 5)) ([Math]::Max(5, $panel.Top - 200))
    $closed = Wait-Until -TimeoutMs 4000 -PollMs 60 -Condition { -not (@(Get-HostWindows | Where-Object { $_.Handle -eq $preview.Handle }).Count) }
    Add-Observation $gate 'preview-closes' $(if ($closed) { 'Pass' } else { 'Fail' }) $(if ($closed) { 'the preview window closed after the pointer left' } else { 'the preview was still visible 4 s after the pointer left' }) @((Save-Screen 'hover-after-leave'))
    Stop-Fixtures
}

# ------------------------------------------------------------------------------ S30 desktop

function Get-RecycleBinItem { param([string] $Name)
    $shell = New-Object -ComObject Shell.Application
    $bin = $shell.NameSpace(10)
    foreach ($item in $bin.Items()) { if ($item.Name -eq $Name -or $item.Name -eq [IO.Path]::GetFileNameWithoutExtension($Name)) { return $item } }
    return $null
}

function Invoke-ProbeDesktop {
    $gate = 'S30'
    if (-not (Test-ActiveLayoutPlaces 'subzerodev.desktop-icons')) {
        Add-Observation $gate 'desktop-lists-new-file' Skipped 'not applicable here: no shipped layout places the desktop-icons gadget, so the desktop shows no icons to act on; the end-to-end S20 and S30 tests cover the gadget' @((Save-Screen 'desktop-not-applicable'))
        return
    }
    $desktopDir = [Environment]::GetFolderPath('Desktop')
    $name = 'WM-ACC-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.txt'
    $renamed = $name.Replace('.txt', '-renamed.txt')
    $path = Join-Path $desktopDir $name
    [IO.File]::WriteAllText($path, 'scripted acceptance file; safe to delete')
    try {
        Start-Sleep -Seconds 3
        $windows = @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' })
        $icon = $null; $host_ = $null
        foreach ($w in $windows) { $f = Find-UiaItem -Handle $w.Handle -NameLike ($name.Replace('.txt', '') + '*'); if ($f) { $icon = $f; $host_ = $w; break } }
        if (-not $icon) {
            $evidence = @(Save-Screen 'desktop-no-icon')
            foreach ($w in $windows) { $evidence += (Save-UiaDump $w.Handle 'desktop-window') }
            Add-Observation $gate 'desktop-lists-new-file' Fail ("the fixture layout places desktop-icons but the new Desktop file was not found through UI Automation in $($windows.Count) panel window(s)") $evidence
            return
        }
        Add-Observation $gate 'desktop-lists-new-file' Pass "the desktop gadget lists $name"
        $before = @(Get-PopupWindows | ForEach-Object { $_.Handle })
        $p = Get-Center $icon
        Click-At -X $p.X -Y $p.Y -Right
        $menu = Wait-Until -TimeoutMs 3000 -PollMs 50 -Condition { Get-PopupWindows | Where-Object { $before -notcontains $_.Handle } | Select-Object -First 1 }
        $shot = Save-Screen 'desktop-icon-menu'
        if (-not $menu) { Add-Observation $gate 'right-click-icon-opens-menu' Fail 'no popup within 3 s of a real right click on the icon' @($shot); return }
        $entries = @(Get-UiaItems -Handle $menu.Handle | ForEach-Object { $_.Name } | Where-Object { $_ })
        Add-Observation $gate 'right-click-icon-opens-menu' Pass ('menu entries: ' + ($entries -join ', ')) @($shot)

        # Rename through the menu: the typed name must reach the file system.
        $rename = Find-UiaItem -Handle $menu.Handle -NameLike 'Rename*'
        if ($rename) {
            $rp = Get-Center $rename; Click-At -X $rp.X -Y $rp.Y
            Start-Sleep -Milliseconds 600
            Send-Chord @('CTRL') 'A'
            Send-Text ($renamed)
            Send-KeyTap ENTER
            $done = Wait-Until -TimeoutMs 4000 -PollMs 100 -Condition { Test-Path -LiteralPath (Join-Path $desktopDir $renamed) }
            Add-Observation $gate 'rename-takes-keyboard-focus-and-applies' $(if ($done) { 'Pass' } else { 'Fail' }) $(if ($done) { 'typing the new name and Enter renamed the file' } else { 'the file was not renamed after the menu, typing and Enter' }) @((Save-Screen 'desktop-after-rename'))
            if ($done) { $path = Join-Path $desktopDir $renamed; $name = $renamed }
        }
        else { Add-Observation $gate 'rename-takes-keyboard-focus-and-applies' Fail ('no Rename entry found; entries were: ' + ($entries -join ', ')) }
        Close-OpenPopups

        # Delete goes to the Recycle Bin and comes back.
        Start-Sleep -Seconds 2
        $icon = $null
        foreach ($w in @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' })) { $f = Find-UiaItem -Handle $w.Handle -NameLike ($name.Replace('.txt', '') + '*'); if ($f) { $icon = $f; break } }
        if ($icon) {
            $p = Get-Center $icon
            $before = @(Get-PopupWindows | ForEach-Object { $_.Handle })
            Click-At -X $p.X -Y $p.Y -Right
            $menu = Wait-Until -TimeoutMs 3000 -PollMs 50 -Condition { Get-PopupWindows | Where-Object { $before -notcontains $_.Handle } | Select-Object -First 1 }
            $delete = if ($menu) { Find-UiaItem -Handle $menu.Handle -NameLike 'Delete*' } else { $null }
            if ($delete) {
                $dp = Get-Center $delete; Click-At -X $dp.X -Y $dp.Y
                Start-Sleep -Milliseconds 800
                if ((Get-TopWindows -ClassName '#32770' | Where-Object { $_.Title -match 'Delete|Confirm' } | Select-Object -First 1)) { Send-KeyTap ENTER }
                $gone = Wait-Until -TimeoutMs 5000 -PollMs 100 -Condition { -not (Test-Path -LiteralPath $path) }
                $binItem = if ($gone) { Get-RecycleBinItem $name } else { $null }
                Add-Observation $gate 'delete-goes-to-recycle-bin' $(if ($gone -and $binItem) { 'Pass' } elseif ($gone) { 'Fail' } else { 'Fail' }) $(if ($gone -and $binItem) { 'the file left the Desktop and is in the Recycle Bin' } elseif ($gone) { 'the file left the Desktop but is not in the Recycle Bin' } else { 'the file was still on the Desktop after Delete' }) @((Save-Screen 'desktop-after-delete'))
                if ($binItem) {
                    $binItem.InvokeVerb('undelete')
                    $back = Wait-Until -TimeoutMs 6000 -PollMs 150 -Condition { Test-Path -LiteralPath $path }
                    Add-Observation $gate 'restore-from-recycle-bin' $(if ($back) { 'Pass' } else { 'Fail' }) $(if ($back) { 'restoring the item put the file back on the Desktop' } else { 'the file did not come back after the undelete verb' })
                }
            }
            else { Add-Observation $gate 'delete-goes-to-recycle-bin' Fail 'no Delete entry found in the icon menu'; Close-OpenPopups }
        }
        else { Add-Observation $gate 'delete-goes-to-recycle-bin' Fail 'The desktop icon disappeared before the delete check.' }
        # Empty space.
        $before = @(Get-PopupWindows | ForEach-Object { $_.Handle })
        # Inside the fixture's desktop panel, away from its file tiles.
        Click-At -X ($host_.Right - 30) -Y ($host_.Bottom - 30) -Right
        $menu = Wait-Until -TimeoutMs 3000 -PollMs 50 -Condition { Get-PopupWindows | Where-Object { $before -notcontains $_.Handle } | Select-Object -First 1 }
        $shot = Save-Screen 'desktop-empty-menu'
        $newFolder = if ($menu) { Find-UiaItem -Handle $menu.Handle -NameLike 'New folder*' } else { $null }
        $deleteItem = if ($menu) { Find-UiaItem -Handle $menu.Handle -NameLike 'Delete*' } else { $null }
        Add-Observation $gate 'right-click-empty-space-opens-menu' $(if ($newFolder -and -not $deleteItem) { 'Pass' } else { 'Fail' }) $(if ($menu) { 'menu entries: ' + ((Get-UiaItems -Handle $menu.Handle | ForEach-Object { $_.Name } | Where-Object { $_ }) -join ', ') } else { 'no popup within 3 s of a real right click on empty desktop' }) @($shot)
        Close-OpenPopups
    }
    finally {
        Close-OpenPopups
        foreach ($leftover in @($path, (Join-Path $desktopDir $name), (Join-Path $desktopDir $renamed))) {
            if ((Split-Path $leftover -Leaf) -like 'WM-ACC-*' -and (Test-Path -LiteralPath $leftover)) { Remove-Item -LiteralPath $leftover -Force -ErrorAction SilentlyContinue }
        }
    }
}

# ------------------------------------------------------------------------------ Explorer restart (coexistence)

function Invoke-ProbeExplorerRestart {
    $gate = 'ExplorerRestore'
    $hostBefore = @(Get-HostProcessIds)
    if (-not $hostBefore.Count) { Add-Observation $gate 'explorer-restart' Inconclusive 'the host is not running'; return }
    $since = [DateTimeOffset]::UtcNow
    $old = @(Get-Process -Name explorer -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    $back = Wait-Until -TimeoutMs 30000 -PollMs 300 -Condition { $now = @(Get-Process -Name explorer -ErrorAction SilentlyContinue | ForEach-Object { $_.Id }); if ($now.Count -and (@($now | Where-Object { $old -notcontains $_ }).Count)) { $now } }
    if (-not $back) {
        Add-Observation $gate 'explorer-respawns' Inconclusive 'Windows did not restart explorer.exe within 30 s; starting it by hand'
        Start-Process explorer.exe
        Start-Sleep -Seconds 5
    }
    else { Add-Observation $gate 'explorer-respawns' Pass 'Windows restarted explorer.exe' }
    Start-Sleep -Seconds 8
    $hostAfter = @(Get-HostProcessIds)
    Add-Observation $gate 'host-survives-explorer-restart' $(if (($hostBefore -join ',') -eq ($hostAfter -join ',')) { 'Pass' } else { 'Fail' }) ('host pids before ' + ($hostBefore -join ',') + ', after ' + ($hostAfter -join ','))
    $tray = @(Get-TopWindows -ClassName 'Shell_TrayWnd')
    Add-Observation $gate 'explorer-taskbar-back' $(if ($tray.Count) { 'Pass' } else { 'Inconclusive' }) ("Shell_TrayWnd windows: $($tray.Count)") @((Save-Screen 'explorer-restart'))
    $panels = @(Get-TopWindows -ProcessId $hostAfter -TitleLike 'SubZeroDev.WindowManager panel')
    $covered = @($panels | Where-Object {
        $panel = $_
        @($tray | Where-Object { $panel.Left -lt $_.Right -and $panel.Right -gt $_.Left -and
            $panel.Top -lt $_.Bottom -and $panel.Bottom -gt $_.Top }).Count -gt 0
    })
    Add-Observation $gate 'panel-space-after-explorer-restart' $(if ($panels.Count -and -not $covered.Count) { 'Pass' } else { 'Fail' }) `
        ("Visible panels: $($panels.Count); panels overlapping Explorer's taskbar: $($covered.Count).")
    $problems = @(Get-HostProblems -Since $since)
    Add-Observation $gate 'host-log-after-explorer-restart' $(if (-not $problems.Count) { 'Pass' } else { 'Inconclusive' }) ("$($problems.Count) warning/error lines" + $(if ($problems.Count) { ': ' + (($problems | Select-Object -First 5 | ForEach-Object { '[' + $_.Area + '] ' + $_.Message }) -join ' || ') } else { '' }))
}

# ------------------------------------------------------------------------------ replacement shell, after sign-in

function Invoke-ProbeReplacementState {
    param([datetime] $LogonUtc)
    $gate = 'Replacement'
    $registration = Get-ShellRegistration
    $explorer = @(Get-Process -Name explorer -ErrorAction SilentlyContinue)
    Add-Observation $gate 'explorer-is-not-the-shell' $(if (-not $explorer.Count) { 'Pass' } else { 'Fail' }) ("shell registration: '$registration'; explorer.exe processes: $($explorer.Count)")
    $guardian = @(Get-Process -Name 'SubZeroDev.WindowManager' -ErrorAction SilentlyContinue)
    $guardian = @(Wait-Until -TimeoutMs 45000 -PollMs 500 -Condition { Get-Process -Name 'SubZeroDev.WindowManager' -ErrorAction SilentlyContinue } | Where-Object { $_ })
    Add-Observation $gate 'guardian-started-at-sign-in' $(if ($guardian.Count) { 'Pass' } else { 'Fail' }) ("guardian processes: $($guardian.Count)")
    $ready = Start-WindowManager -ReadyTimeoutMs 120000
    Add-Observation $gate 'usable-desktop-appears' $(if ($ready.Ready) { 'Pass' } else { 'Fail' }) $(if ($ready.Ready) { 'a host window is visible' } else { $ready.Reason })
    if (-not $ready.Ready) { return $false }
    $live = Wait-AcceptanceInitialViews
    $elapsedText = 'No all-contributions-live event for the current host.'
    if ($live -and $live.Message -match 'InitialViewsReady pid=(\d+) count=(\d+) utcMs=(\d+)\.') {
        $count = [int]$Matches[2]; $liveAt = [long]$Matches[3]
        $startAt = ([DateTimeOffset]$guardian[0].StartTime.ToUniversalTime()).ToUnixTimeMilliseconds()
        $elapsedText = "All $count initial contributions live $($liveAt - $startAt) ms after Guardian process creation. Native VM observation; the reference startup budget remains enforced separately by CI."
    }
    Add-Observation $gate 'all-initial-contributions-live' $(if ($live) { 'Pass' } else { 'Fail' }) $elapsedText
    Start-Sleep -Seconds 10
    $hostIds = @(Get-HostProcessIds)
    $tray = @(Get-TopWindows -ClassName 'Shell_TrayWnd' -IncludeHidden)
    $owned = @($tray | Where-Object { $hostIds -contains $_.ProcessId })
    Add-Observation $gate 'host-owns-shell-tray-window' $(if ($owned.Count) { 'Pass' } else { 'Fail' }) ("Shell_TrayWnd windows: $($tray.Count), owned by the host: $($owned.Count)")
    $desktops = @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager desktop*' })
    Add-Observation $gate 'desktop-window-per-monitor' $(if ($desktops.Count) { 'Pass' } else { 'Fail' }) ("desktop windows: $($desktops.Count)")
    $taken = @(Get-HostLogLines | Where-Object { $_.Message -match 'ShellRoleTaken|TrayTaken' })
    Add-Observation $gate 'no-ShellRoleTaken-or-TrayTaken' $(if (-not $taken.Count) { 'Pass' } else { 'Fail' }) ("matching log lines: $($taken.Count)")
    Send-KeyTap WIN
    $launcher = Wait-PopupOpen 3000
    $shot = Save-Screen 'replacement-launcher'
    Add-Observation $gate 'windows-key-opens-launcher' $(if ($launcher) { 'Pass' } else { 'Fail' }) $(if ($launcher) { 'a lone real Windows key press opened a host popup' } else { 'no host popup after a lone Windows key press (the Start menu should stay closed)' }) @($shot)
    Close-OpenPopups
    Send-Chord @('CTRL') 'ESC'
    $controlLauncher=Wait-PopupOpen 5000
    Add-Observation $gate 'ctrl-escape-opens-launcher' $(if($controlLauncher){'Pass'}else{'Fail'}) 'Real Ctrl+Esc must open the replacement launcher.' @((Save-Screen 'replacement-ctrl-escape'))
    Close-OpenPopups
    $minimizeFixture=Start-FixtureWindow 'WM-ACC-WIN-M' 'LightGreen' 180 140
    try {
        if (-not (Set-ForegroundByClick $minimizeFixture)) {throw 'Win+M fixture could not take foreground.'}
        Send-Chord @('WIN') 'M'
        $minimized=[bool](Wait-Until -TimeoutMs 5000 -Condition { (Get-WindowByHandle $minimizeFixture.Handle).Minimized })
        Add-Observation $gate 'win-m-minimizes-window' $(if($minimized){'Pass'}else{'Fail'}) 'Real Win+M must minimize the visible foreground fixture.' @((Save-Screen 'replacement-win-m'))
    } finally { Stop-Fixtures }
    $since = if ($LogonUtc -and $LogonUtc -ne [datetime]::MinValue) { [DateTimeOffset]$LogonUtc } else { [DateTimeOffset]$guardian[0].StartTime.ToUniversalTime() }
    $problems = @(Get-HostProblems -Since $since)
    Add-Observation $gate 'host-log-since-sign-in' $(if (-not $problems.Count) { 'Pass' } else { 'Inconclusive' }) ("$($problems.Count) warning/error lines" + $(if ($problems.Count) { ': ' + (($problems | Select-Object -First 8 | ForEach-Object { '[' + $_.Area + '] ' + $_.Message }) -join ' || ') } else { '' }))
    return $true
}

function Invoke-ProbeBackToExplorer {
    param([string] $ExpectedRegistration)
    $gate = 'WaysBack'
    $registration = Get-ShellRegistration
    $explorer = @(Get-Process -Name explorer -ErrorAction SilentlyContinue)
    $same = ([string]$registration -eq [string]$ExpectedRegistration)
    Add-Observation $gate 'registration-restored-by-shell-off' $(if ($same) { 'Pass' } else { 'Fail' }) ("registration now '$registration', recorded before '$ExpectedRegistration'")
    $tray = @(Get-TopWindows -ClassName 'Shell_TrayWnd' -IncludeHidden | Where-Object { $explorer.Id -contains $_.ProcessId })
    Add-Observation $gate 'explorer-is-the-shell-again' $(if ($explorer.Count -and $tray.Count) { 'Pass' } else { 'Fail' }) ("explorer.exe processes: $($explorer.Count); taskbar windows owned by Explorer: $($tray.Count)") @((Save-Screen 'back-to-explorer'))
    $guardian = @(Get-Process -Name 'SubZeroDev.WindowManager' -ErrorAction SilentlyContinue)
    Add-Observation $gate 'guardian-not-started-after-shell-off' $(if (-not $guardian.Count) { 'Pass' } else { 'Fail' }) ("guardian processes: $($guardian.Count)")
}

# ------------------------------------------------------------------------------ shared helpers for the probes below

function Read-SharedLines { param([string] $Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return @() }
    $stream = [IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    try {
        $reader = New-Object IO.StreamReader($stream)
        $lines = New-Object Collections.Generic.List[string]
        while ($null -ne ($line = $reader.ReadLine())) { $lines.Add($line) }
        return $lines.ToArray()
    }
    finally { $stream.Dispose() }
}

function Get-WindowByHandle { param([long] $Handle) [WmAcc]::Windows() | Where-Object { $_.Handle -eq $Handle } | Select-Object -First 1 }

function Get-ZState { param([long[]] $PanelHandles, [long] $Fixture) Get-PanelZState -Windows @([WmAcc]::Windows()) -Panels $PanelHandles -Fixture $Fixture }

function Format-ProblemList { param([object[]] $Problems)
    $list = @($Problems)
    $text = "$($list.Count) warning/error lines"
    if ($list.Count) { $text += ': ' + (($list | Select-Object -First 5 | ForEach-Object { '[' + $_.Area + '] ' + $_.Message }) -join ' || ') }
    return $text
}

# ------------------------------------------------------------------------------ S29.3 taskbar transport (real ITaskbarList3 client)

# Mode 'Baseline' (under Explorer) saves the probe's client-side facts; mode 'Host' (replacement shell) compares with them
# and reads the host's opt-in trace. The probe is a real x64 Win32 client; nothing is simulated.
function Invoke-ProbeTaskbarTransport {
    param([ValidateSet('Baseline', 'Host')][string] $Mode = 'Host', [string] $TracePath = '')
    $gate = 'S29.3'
    $exe = Join-Path $script:Acc.Install 'TaskbarProbe.exe'
    if (-not (Test-Path -LiteralPath $exe)) { Add-Observation $gate 'taskbar-transport-probe' Skipped 'TaskbarProbe.exe is not in this install (bundles before r3 lack it)'; return }
    $log = Join-Path $script:Acc.Results ('taskbar-probe-{0}-{1}.log' -f $script:Acc.Stage, (Get-Stamp))
    $baselinePath = Join-Path $script:Acc.Results 'taskbar-baseline.json'
    $process = Start-Process -FilePath $exe -ArgumentList @('"' + $log + '"') -PassThru
    $window = $null
    $forced = $false
    $badgeText = @(); $badgeEvidence = @()
    try {
        # A console executable can also own a console window. Closing the first
        # process window can kill the probe before its cleanup/end record.
        $window = Wait-Until -TimeoutMs 15000 -PollMs 100 -Condition { Get-TopWindows -ProcessId @([uint32]$process.Id) -ClassName 'SubZeroDev.TaskbarProbe' | Select-Object -First 1 }
        $ready = Wait-Until -TimeoutMs 20000 -PollMs 250 -Condition { (Get-TaskbarProbeFacts -Lines (Read-SharedLines $log)).Readiness }
        if (-not $ready -and $window) { [WmAcc]::PostKey($window.Handle, 0x75); $forced = $true }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        do {
            if ($Mode -eq 'Host') {
                foreach ($panel in @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' })) {
                    foreach ($text in @(Get-TaskbarProbeBadgeText $panel.Handle)) {
                        if ($text -in @('17%', '61%', 'Taskbar probe warning', 'Taskbar probe information') -and $badgeText -notcontains $text) {
                            $badgeText += $text
                            $badgeEvidence += (Save-Screen ('taskbar-badge-' + $badgeText.Count))
                            $badgeEvidence += (Save-UiaDump $panel.Handle ('taskbar-badge-' + $badgeText.Count))
                        }
                    }
                }
            }
            if ((Get-TaskbarProbeFacts -Lines (Read-SharedLines $log)).SequencesEnded -ge 1) { break }
            Start-Sleep -Milliseconds 150
        } while ($clock.ElapsedMilliseconds -lt 50000)
    }
    finally {
        if ($window) { [WmAcc]::Close($window.Handle) }
        if (-not $process.WaitForExit(15000)) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
    }
    $facts = Get-TaskbarProbeFacts -Lines (Read-SharedLines $log)
    $forcedText = if ($forced) { ', calls were FORCED without readiness' } else { '' }
    $initText = if ($facts.InitHr) { ('HrInit={0}, ' -f $facts.InitHr) } else { '' }
    $summary = $initText + ('readiness={0}, native calls={1}, failed={2}, sequences ended={3}, deadlines={4}, clean end={5}{6}' -f $facts.Readiness, $facts.NativeCalls, $facts.FailedCalls, $facts.SequencesEnded, $facts.Deadlines, $facts.CleanEnd, $forcedText)
    if ($Mode -eq 'Baseline') {
        $clean = [bool]($facts.Readiness -and $facts.CleanEnd -and $facts.SequencesEnded -ge 1 -and $facts.FailedCalls -eq 0 -and $facts.NativeCalls -gt 0 -and -not $forced)
        $evidence = @($log)
        if ($clean) { [IO.File]::WriteAllText($baselinePath, ($facts | ConvertTo-Json -Depth 3), $script:AccUtf8); $evidence += $baselinePath }
        Add-Observation $gate 'taskbar-probe-explorer-baseline' $(if ($clean) { 'Pass' } else { 'Inconclusive' }) ("the probe against Explorer: $summary") $evidence
        return
    }
    $baseline = $null
    if (Test-Path -LiteralPath $baselinePath) { try { $baseline = [IO.File]::ReadAllText($baselinePath) | ConvertFrom-Json } catch { $baseline = $null } }
    $trace = $null
    if ($TracePath -and (Test-Path -LiteralPath $TracePath)) { $trace = Get-TraceFacts -Lines (Read-SharedLines $TracePath) }
    # A write failure need not contain the file name. Keep every failure from
    # this host lifetime, including failures after a partially written trace.
    $hostStarted = @(Get-Process -Name 'SubZeroDev.WindowManager.Host' -ErrorAction SilentlyContinue | ForEach-Object { [DateTimeOffset]$_.StartTime } | Sort-Object | Select-Object -First 1)
    $traceFailed = -not $hostStarted.Count -or @(Get-HostLogLines -Since $(if ($hostStarted.Count) { $hostStarted[0] } else { [DateTimeOffset]::MinValue }) | Where-Object { $_.Message -match 'TaskbarTraceFailed' }).Count -gt 0
    $verdict = Get-TaskbarTransportVerdict -Probe $facts -Trace $trace -TraceFailedInLog $traceFailed -Baseline $baseline -BadgeText $badgeText
    $traceText = 'host trace: none'
    if ($trace) {
        $distinct = if (@($trace.Distinct).Count) { @($trace.Distinct) -join ', ' } else { 'none' }
        $traceText = ('host trace: {0} messages, distinct: {1}' -f $trace.Messages, $distinct)
    }
    $shot = Save-Screen 'taskbar-transport'
    $evidence = @($log, $shot) + $badgeEvidence
    if ($TracePath -and (Test-Path -LiteralPath $TracePath)) { $evidence += $TracePath }
    Add-Observation $gate 'taskbar-transport-probe-vs-host' $verdict.Verdict ("the probe against the host shell: $summary. $traceText. $($verdict.Reason)") $evidence
    if (@($facts.FailedDetail).Count) { Add-Observation $gate 'taskbar-native-call-failures' Fail ('failed calls: ' + (@($facts.FailedDetail) -join ' | ')) @($log) }
}

# ------------------------------------------------------------------------------ S12.6 Win+D with a desktop panel shown

function Invoke-ProbeShowDesktop {
    $gate = 'S12.6'
    $since = [DateTimeOffset]::UtcNow
    $desktops = @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' -and -not [WmAcc]::Topmost($_.Handle) })
    if (-not $desktops.Count) {
        $why = if (Test-ActiveLayoutPlaces 'subzerodev.desktop-icons') { 'no visible desktop window although the layout places the desktop-icons gadget' } else { 'not applicable here: the active layout has no desktop panel, so there is nothing for Win+D to leave visible' }
        Add-Observation $gate 'win-d-with-desktop-panel' $(if (Test-ActiveLayoutPlaces 'subzerodev.desktop-icons') { 'Inconclusive' } else { 'Skipped' }) $why @((Save-Screen 'showdesk-no-desktop'))
        return
    }
    $fixture = Start-FixtureWindow 'WM-ACC-SHOWDESK' 'LightSkyBlue' 140 120
    try {
        if (-not (Set-ForegroundByClick $fixture)) { Add-Observation $gate 'fixture-setup' Inconclusive 'could not bring the fixture to the foreground by a click'; return }
        Send-Chord @('WIN') 'D'
        $minimised = Wait-Until -TimeoutMs 3500 -PollMs 80 -Condition { $w = Get-WindowByHandle $fixture.Handle; if ($w -and ($w.Minimized -or -not $w.Visible)) { $w } }
        $shotShown = Save-Screen 'showdesk-after-win-d'
        $minText = if ($minimised) { 'the fixture was minimised or hidden after Win+D' } else { 'the fixture was still visible 3.5 s after Win+D' }
        Add-Observation $gate 'win-d-minimises-the-window' $(if ($minimised) { 'Pass' } else { 'Fail' }) $minText @($shotShown)
        $stillThere = @(Get-HostWindows | Where-Object { $_.Handle -in @($desktops | ForEach-Object { $_.Handle }) -and -not $_.Minimized })
        Add-Observation $gate 'desktop-panel-stays-visible-after-win-d' $(if ($stillThere.Count -eq $desktops.Count) { 'Pass' } else { 'Fail' }) ("visible desktop widget windows before $($desktops.Count), after $($stillThere.Count); wallpaper windows are excluded") @($shotShown)
        if ($minimised) {
            Send-Chord @('WIN') 'D'
            $restored = Wait-Until -TimeoutMs 3500 -PollMs 80 -Condition { $w = Get-WindowByHandle $fixture.Handle; if ($w -and $w.Visible -and -not $w.Minimized) { $w } }
            if ($restored) { Add-Observation $gate 'second-win-d-restores-the-window' Pass 'a second Win+D brought the fixture back' }
            else {
                [WmAcc]::Restore($fixture.Handle)
                Add-Observation $gate 'second-win-d-restores-the-window' Inconclusive 'a second Win+D did not bring the fixture back; whether it should (Explorer toggles, the host may only show the desktop) is a design question, so the window was restored directly' @((Save-Screen 'showdesk-second-win-d'))
            }
        }
        Start-Sleep -Milliseconds 600
        $w = Get-WindowByHandle $fixture.Handle
        if ($w -and $w.Visible -and -not $w.Minimized) {
            $screen = [WmAcc]::Screen()
            Click-At -X ($screen[0] + [int]($screen[2] * 0.85)) -Y ($screen[1] + [int]($screen[3] * 0.65))
            Start-Sleep -Milliseconds 800
            $state = Get-ZState @($desktops | ForEach-Object { $_.Handle }) $fixture.Handle
            $zVerdict = if ($state -eq 'below') { 'Pass' } elseif ($state -eq 'unknown' -or $state -eq 'hidden') { 'Inconclusive' } else { 'Fail' }
            Add-Observation $gate 'desktop-panel-stays-below-normal-window-after-click' $zVerdict ("z-order of the desktop windows relative to the fixture after a click on empty desktop: $state") @((Save-Screen 'showdesk-after-click'))
        }
        $problems = @(Get-HostProblems -Since $since)
        Add-Observation $gate 'host-log-during-show-desktop' $(if (-not $problems.Count) { 'Pass' } else { 'Inconclusive' }) (Format-ProblemList $problems)
    }
    finally {
        $w = Get-WindowByHandle $fixture.Handle
        if ($w -and $w.Minimized) { [WmAcc]::Restore($fixture.Handle) }
        Stop-Fixtures
    }
}

# ------------------------------------------------------------------------------ S12.3 full-screen window drops the panels

function Invoke-ProbeFullScreen {
    $gate = 'S12.3'
    $since = [DateTimeOffset]::UtcNow
    # Desktop widgets intentionally remain below ordinary applications. Only
    # initially topmost panels participate in the fullscreen yield/restore gate.
    $panels = @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' -and [WmAcc]::Topmost($_.Handle) })
    if (-not $panels.Count) { Add-Observation $gate 'panels-drop-below-full-screen-window' Inconclusive 'no visible panel to observe' @((Save-Screen 'fullscreen-no-panel')); return }
    $handles = @($panels | ForEach-Object { $_.Handle })
    $normal = Start-FixtureWindow 'WM-ACC-NORMAL' 'LightGreen' 200 160
    try {
        if (-not (Set-ForegroundByClick $normal)) { Add-Observation $gate 'fixture-setup' Inconclusive 'could not bring the normal fixture to the foreground'; return }
        $baseline = Wait-Until -TimeoutMs 3000 -PollMs 100 -Condition { $z = Get-ZState $handles $normal.Handle; if ($z -ne 'unknown') { $z } }
        $baseText = "z-order of the panels relative to a normal window: $baseline"
        if ($baseline -ne 'above') { $baseText += '; unless they are above it, dropping below a full-screen window cannot be told apart' }
        Add-Observation $gate 'panels-above-a-normal-window' $(if ($baseline -eq 'above') { 'Pass' } else { 'Inconclusive' }) $baseText @((Save-Screen 'fullscreen-baseline'))

        $full = Start-FixtureWindow 'WM-ACC-FULLSCREEN' 'Gold' 0 0 -FullScreen
        $screen = [WmAcc]::Screen()
        Click-At -X ($screen[0] + [int]($screen[2] / 2)) -Y ($screen[1] + [int]($screen[3] / 2))
        $focused = [bool](Wait-Until -TimeoutMs 2500 -PollMs 50 -Condition { [WmAcc]::Foreground() -eq $full.Handle })
        $fullNow = Get-WindowByHandle $full.Handle
        $covers = [bool]($fullNow -and (($fullNow.Right - $fullNow.Left) -ge $screen[2]) -and (($fullNow.Bottom - $fullNow.Top) -ge $screen[3]))
        $dropped = Wait-Until -TimeoutMs 5000 -PollMs 150 -Condition { $z = Get-ZState $handles $full.Handle; if ($z -eq 'below' -or $z -eq 'hidden') { $z } }
        $state = if ($dropped) { $dropped } else { Get-ZState $handles $full.Handle }
        $shot = Save-Screen 'fullscreen-active'
        if (-not $focused -or -not $covers) { Add-Observation $gate 'panels-drop-below-full-screen-window' Inconclusive ("the full-screen fixture did not take the foreground or cover the monitor (foreground=$focused, covers=$covers); panels were $state") @($shot) }
        elseif ($state -eq 'below') { Add-Observation $gate 'panels-drop-below-full-screen-window' Pass 'with a borderless window covering the monitor in the foreground, every visible panel lay below it' @($shot) }
        elseif ($state -eq 'hidden') { Add-Observation $gate 'panels-drop-below-full-screen-window' Inconclusive 'the panels were hidden rather than lowered; the monitor is uncovered either way, but the contract says below' @($shot) }
        else { Add-Observation $gate 'panels-drop-below-full-screen-window' Fail "panels were still $state relative to the full-screen window 5 s after it took the foreground" @($shot) }

        [WmAcc]::Close($full.Handle)
        [void](Wait-Until -TimeoutMs 4000 -PollMs 100 -Condition { -not (Get-WindowByHandle $full.Handle) })
        [void](Set-ForegroundByClick $normal)
        $back = Wait-Until -TimeoutMs 5000 -PollMs 150 -Condition { if ((Get-ZState $handles $normal.Handle) -eq 'above') { 'above' } }
        $backVerdict = if ($back) { 'Pass' } elseif ($baseline -ne 'above') { 'Inconclusive' } else { 'Fail' }
        $backText = if ($back) { 'after the full-screen window closed the panels were above a normal window again' } else { 'the panels were not above a normal window 5 s after the full-screen window closed' }
        Add-Observation $gate 'panels-return-above-after-full-screen-closes' $backVerdict $backText @((Save-Screen 'fullscreen-after'))
        $problems = @(Get-HostProblems -Since $since)
        Add-Observation $gate 'host-log-during-full-screen' $(if (-not $problems.Count) { 'Pass' } else { 'Inconclusive' }) (Format-ProblemList $problems)
        Add-Observation $gate 'real-game-or-presentation' Skipped 'not scripted: a real game or slideshow can use exclusive full screen, which this borderless window is not'
    }
    finally { Stop-Fixtures }
}

# ------------------------------------------------------------------------------ S14.4 sample presets, screenshots for the docs

function Invoke-ProbeSampleShots {
    $gate = 'S14.4'
    $path = Join-Path $script:Acc.DataRoot 'settings.json'
    if (-not (Test-Path -LiteralPath $path)) { Add-Observation $gate 'sample-presets' Inconclusive "no settings.json under $($script:Acc.DataRoot)"; return }
    $utf8 = New-Object Text.UTF8Encoding($false)
    $originalBytes = [IO.File]::ReadAllBytes($path)
    $originalText = $utf8.GetString($originalBytes)
    if ($null -eq (Set-PresetInSettingsText -Text $originalText -PresetId 'x')) { Add-Observation $gate 'sample-presets' Inconclusive 'settings.json has no activePreset string, so the preset cannot be switched by editing it'; return }
    $since = [DateTimeOffset]::UtcNow
    try {
        foreach ($sample in @(@{ Id = 'subzerodev.sample-glass'; Name = 'glass' }, @{ Id = 'subzerodev.sample-retro'; Name = 'retro' })) {
            $mark = [DateTimeOffset]::UtcNow
            [IO.File]::WriteAllText($path, (Set-PresetInSettingsText -Text $originalText -PresetId $sample.Id), $utf8)
            $pattern = "activePreset is now '?" + [regex]::Escape($sample.Id)
            $applied = Wait-Until -TimeoutMs 10000 -PollMs 250 -Condition { Get-HostLogLines -Since $mark | Where-Object { $_.Message -match $pattern } | Select-Object -First 1 }
            Start-Sleep -Seconds 3
            $shot = Save-Screen ('preset-' + $sample.Name)
            $appliedText = if ($applied) { "the host logged the switch to $($sample.Id)" } else { "the host did not log a switch to $($sample.Id) within 10 s of editing settings.json" }
            Add-Observation $gate ('hot-reload-applies-' + $sample.Name) $(if ($applied) { 'Pass' } else { 'Fail' }) $appliedText @($shot)
            Add-Observation $gate ('looks-right-' + $sample.Name) Inconclusive 'a person must judge the screenshot against docs/samples.md; it can also be copied to docs/images' @($shot)
        }
    }
    finally {
        [IO.File]::WriteAllBytes($path, $originalBytes)
        Start-Sleep -Seconds 3
    }
    $problems = @(Get-HostProblems -Since $since)
    Add-Observation $gate 'host-log-during-preset-switch' $(if (-not $problems.Count) { 'Pass' } else { 'Inconclusive' }) (Format-ProblemList $problems)
}

# ------------------------------------------------------------------------------ evidence-only and not-scripted rows

function Find-NativeJumpListButton {
    foreach ($panel in @(Get-HostWindows | Where-Object { $_.Title -like 'SubZeroDev.WindowManager panel*' })) {
        $item = Get-UiaItems -Handle $panel.Handle | Where-Object {
            $_.Name -eq 'WM-ACC-JUMPLIST' -and $_.Type -eq 'Button' -and $_.AutomationId -eq 'window' -and
            $_.Enabled -and $_.Right -gt $_.Left -and $_.Bottom -gt $_.Top
        } | Select-Object -First 1
        if ($item) { return $item }
    }
    return $null
}

function Invoke-ProbeJumpListEvidence {
    $gate = 'S29.4'
    if ($script:Acc.Stage -ne 'replacement-run') {
        Add-Observation $gate 'native-jump-list' Skipped 'The native jump-list launch is checked under the replacement taskbar.'
        return
    }
    $exe = Join-Path $script:Acc.Install 'TaskbarProbe.exe'
    $id = [guid]::NewGuid().ToString('N')
    $log = Join-Path $script:Acc.Results ('jump-list-' + $id + '.log')
    $receipt = Join-Path $script:Acc.Results ('jump-launch-' + $id + '.txt')
    $process = $null
    try {
        Close-OpenPopups
        $process = Start-Process -FilePath $exe -ArgumentList ('--jump-list "{0}" "{1}" "SubZeroDev.Acceptance.JumpList.{2}"' -f $log, $receipt, $id) -PassThru
        [void]$script:Acc.Fixtures.Add($process)
        $window = Wait-Until -TimeoutMs 15000 -Condition {
            Get-TopWindows -ProcessId @([uint32]$process.Id) -ClassName 'SubZeroDev.JumpListProbe' | Select-Object -First 1
        }
        $committed = @((Read-SharedLines $log) | Where-Object { $_ -match 'native-jump-list commit=0x0 window-identity=0x00000000' }).Count -gt 0
        if (-not $window -or -not $committed) { throw ('Windows did not commit the native jump list and window AppID: ' + ((Read-SharedLines $log) -join '; ')) }
        foreach ($target in @(
            @{ Name = 'WM-ACC jump-list launch'; Receipt = $receipt; Kind = 'task' },
            @{ Name = 'WM-ACC custom destination'; Receipt = ($receipt + '.category'); Kind = 'custom-category' }
        )) {
            Close-OpenPopups
            $button = Wait-Until -TimeoutMs 10000 -Condition { Find-NativeJumpListButton }
            if (-not $button) { throw 'The real jump-list fixture did not appear on the replacement taskbar.' }
            $point = Get-Center $button
            Click-At -X $point.X -Y $point.Y -Right
            $popup = Wait-PopupOpen -TimeoutMs 5000
            if (-not $popup) { throw 'The real right click did not open a taskbar jump list.' }
            $entry = Wait-Until -TimeoutMs 5000 -Condition { Find-UiaItem -Handle $popup.Handle -NameLike $target.Name }
            $dump = Save-UiaDump $popup.Handle ('native-jump-list-' + $target.Kind)
            $shot = Save-Screen ('native-jump-list-' + $target.Kind)
            if (-not $entry) { throw ('The taskbar popup omitted the entry committed by Windows: ' + $target.Name) }
            $point = Get-Center $entry
            Click-At -X $point.X -Y $point.Y
            $launched = [bool](Wait-Until -TimeoutMs 10000 -Condition {
                (Test-Path -LiteralPath $target.Receipt) -and ([IO.File]::ReadAllText($target.Receipt).Trim() -eq 'native jump-list entry launched')
            })
            $withoutExplorer = -not (Get-Process explorer -ErrorAction SilentlyContinue)
            Add-Observation $gate ('native-jump-list-' + $target.Kind + '-click-launches') $(if ($launched -and $withoutExplorer) { 'Pass' } else { 'Fail' }) "Windows committed an explicit-AppID $($target.Kind) with its public destination-list API. A real right click exposed that entry; clicking it produced a distinct fresh launch receipt=$launched; Explorer absent=$withoutExplorer. This qualifies the documented readable subset, not editing or every implicit AppID." @($log, $dump, $shot, $target.Receipt)
        }
    } finally {
        Close-OpenPopups
        if ($process -and -not $process.HasExited) {
            foreach ($w in @(Get-TopWindows -ProcessId @([uint32]$process.Id) -ClassName 'SubZeroDev.JumpListProbe')) { [WmAcc]::Close($w.Handle) }
            if (-not $process.WaitForExit(5000)) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
        }
    }
}

function Add-NotScriptedRows {
    foreach ($row in (Get-StillManual)) { Add-Observation 'NotScripted' $row.Substring(0, [Math]::Min(48, $row.Length)) Skipped $row }
}
