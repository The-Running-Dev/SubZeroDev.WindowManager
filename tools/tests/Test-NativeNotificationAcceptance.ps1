# Execute the real producer/history/activation probe with only native boundaries
# mocked. A transient toast is deliberately returned before the actual centre.
& {
    . (Join-Path $modules 'Notifications.ps1')
    $scratch=Join-Path ([IO.Path]::GetTempPath()) ('wm-native-notifications-' + [guid]::NewGuid().ToString('N'))
    $probe=Join-Path $scratch 'notification-fixture/probe'
    [IO.Directory]::CreateDirectory($probe) | Out-Null
    $results=Join-Path $scratch 'results'
    [IO.Directory]::CreateDirectory($results) | Out-Null
    $marker='0123456789abcdef0123456789abcdef'
    $script:Acc=[pscustomobject]@{Install=$scratch;Results=$results;Fixtures=(New-Object Collections.ArrayList)}
    function Save-AcceptanceNotificationPlatform { param($Name) }
    function Start-Process {
        param($FilePath,$WorkingDirectory,$ArgumentList,[switch]$PassThru,$WindowStyle)
        if ($ArgumentList -eq '--acceptance-cleanup') {
            Assert-True $script:NativeStopped 'cleanup follows the activation attempt and producer stop'
            Assert-True (Test-Path (Join-Path $results 'notification-producer.txt')) 'producer evidence is preserved before cleanup'
            $script:NativeCleaned=$true
            if ($script:NativeCase -ne 'cleanup-no-receipt') { [IO.File]::WriteAllText((Join-Path $probe 'acceptance-cleanup.txt'),'removed own tag') }
            $cleaner=[pscustomobject]@{ExitCode=$(if ($script:NativeCase -eq 'cleanup-failed') {1} else {0})}
            $cleaner | Add-Member ScriptMethod WaitForExit { param($Milliseconds) return $true }
            return $cleaner
        }
        Assert-True (-not (Test-Path (Join-Path $probe 'probe-output.txt'))) 'old producer output cannot satisfy readiness'
        [IO.File]::WriteAllText((Join-Path $probe 'probe-output.txt'), "ownShown: True`nacceptanceMarker: $marker")
        $script:NativeProducer=[pscustomobject]@{Id=77;HasExited=$false}
        $script:NativeProducer | Add-Member ScriptMethod WaitForExit { param($Milliseconds) return $this.HasExited }
        $script:NativeProducer
    }
    function Stop-Process { param($Id,[switch]$Force,$ErrorAction) $script:NativeStopped=($Id -eq 77); if ($script:NativeStopped) { $script:NativeProducer.HasExited=$true } }
    function Get-Process { param($Name,$ErrorAction) }
    function Send-Chord { param($Modifier,$Key) }
    function Wait-PopupOpen { param($TimeoutMs) [pscustomobject]@{Handle=101} }
    function Get-PopupWindows {
        [pscustomobject]@{Handle=101} # Arrival toast, which has no centre controls.
        [pscustomobject]@{Handle=$(if ($script:MarkerReads -gt 0 -and $script:NativeCase -eq 'recreated') {203} else {202})}
    }
    function Find-UiaItem {
        param($Handle,$NameLike)
        if ($Handle -eq 101) { return }
        if ($NameLike -eq 'Clear all notifications') { return [pscustomobject]@{Name=$NameLike} }
        if ($NameLike -eq $marker) {
            $script:MarkerReads++
            if ($script:NativeCase -eq 'missing' -or ($script:NativeCase -eq 'recreated' -and $Handle -eq 202)) { return }
            return [pscustomobject]@{Name=$NameLike}
        }
        if ($NameLike -eq 'Open the application') {
            $script:ActivationHandle=$Handle
            $script:ButtonReads++
            $top=if ($script:NativeCase -eq 'moving' -and $script:ButtonReads -eq 1) {10} else {20}
            return [pscustomobject]@{Name=$NameLike;Left=1;Top=$top;Right=100;Bottom=($top+10)}
        }
        throw "Unexpected notification query: $NameLike"
    }
    function Wait-Until {
        param($TimeoutMs,$Condition,$PollMs)
        for ($poll=0; $poll -lt 3; $poll++) { $value=& $Condition; if ($value) { return $value } }
    }
    function Save-Screen { param($Name) "$Name.png" }
    function Save-WindowDump { param($Name) "$Name.json" }
    function Save-UiaDump { param($Handle,$Name) $script:DumpHandle=$Handle; "$Name.json" }
    function Get-Center { param($Item) [pscustomobject]@{X=1;Y=2} }
    function Get-ForegroundInfo { [pscustomobject]@{Handle=$(if ($script:NativeCase -eq 'unfocused') {101} elseif ($script:NativeCase -eq 'recreated') {203} else {202})} }
    function Click-At {
        param($X,$Y)
        Assert-True $script:NativeStopped 'the producer has exited before activation so an existing instance cannot consume the launch'
        Assert-True ($script:ButtonReads -ge 2) 'native notification button settles before the physical click'
        if ($script:NativeCase -eq 'moving') { Assert-True ($script:ButtonReads -ge 3) 'a moved button requires a new stable rectangle' }
        $script:NativeClicked=$true
        if ($script:NativeCase -ne 'no-receipt') { [IO.File]::WriteAllText((Join-Path $probe 'acceptance-activation.txt'),'real-control-click') }
    }
    function Add-Observation { param($Gate,$Check,$Verdict,$Detail,$Evidence) $script:NativeVerdicts[$Check]=$Verdict }
    try {
        foreach ($case in 'toast-first','recreated','moving','no-receipt','unfocused','missing','cleanup-failed','cleanup-no-receipt') {
            $script:NativeCase=$case; $script:MarkerReads=0; $script:NativeVerdicts=@{}; $script:DumpHandle=0; $script:ActivationHandle=0; $script:ButtonReads=0; $script:NativeClicked=$false
            $script:NativeStopped=$false; $script:NativeCleaned=$false
            [IO.File]::WriteAllText((Join-Path $probe 'probe-output.txt'), 'stale producer output')
            $failure=$null
            try { Invoke-ProbeNativeNotifications } catch { $failure=$_.Exception.Message }
            Assert-True $script:NativeStopped 'the independent producer is stopped even when activation fails'
            Assert-True $script:NativeCleaned 'own native banner cleanup runs even on a failed history or activation check'
            $expected=if ($case -eq 'missing') {'Fail'} else {'Pass'}
            Assert-Equal $script:NativeVerdicts['explorer-free-native-history'] $expected "native notification $case history verdict"
            Assert-Equal ([bool]$failure) ($case -in @('missing','unfocused','cleanup-failed','cleanup-no-receipt')) "native notification $case error"
            if ($case -notin @('missing','unfocused')) {
                $handle=if ($case -eq 'recreated') {203} else {202}
                Assert-Equal $script:DumpHandle $handle 'evidence comes from the current centre'
                Assert-Equal $script:ActivationHandle $handle 'activation uses the centre that displayed the marker'
                Assert-Equal $script:NativeVerdicts['native-aumid-activation'] $(if ($case -eq 'no-receipt') {'Fail'} else {'Pass'}) 'actual activation receipt required'
            } else { Assert-Equal $script:NativeClicked $false 'missing marker or foreground cannot launch the producer' }
        }
    } finally { Remove-Item -LiteralPath $scratch -Recurse -Force }
}
Pass 'Native notification entry point requires current history, foreground, settled button bounds and an independent activation receipt.'
