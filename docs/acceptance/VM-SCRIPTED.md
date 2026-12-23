# Scripted acceptance run

`Invoke-AcceptanceAuto.ps1` runs as much of the [acceptance ledger](../acceptance.md) as a script can, inside the disposable VM, and collects the evidence. It drives the real desktop with `SendInput` and observes it through the host log, window enumeration, UI Automation and screenshots. It never sets the test hook, so the real key pipeline is exercised.

## Run it

The configured Beast/SzaVerify01 workflow starts the VM, restores the clean checkpoint, handles sign-ins and uploads evidence. Run it from a machine with GitHub CLI access; no command or assistant is needed inside the guest:

```powershell
gh workflow run windowmanager.yml --repo The-Running-Dev/SubZeroDev.Automation.Acceptance --ref main
```

The commands below are the alternative for a separately managed disposable VM.

Take a VM snapshot, install with the [one-command setup](VM-START-HERE.md), then in 64-bit Windows PowerShell:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r45\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm
```

Leave the VM alone while it runs: it sends real keys and mouse clicks. The coexistence stage takes a few minutes. It refuses to run unless the machine reports both a hypervisor and a VM manufacturer or model, and unless you pass `-ConfirmDisposableVm`.

To include the replacement-shell stage (registers the guest shell, signs out, probes after sign-in, restores Explorer, signs out again and checks Explorer is back), use an elevated PowerShell and add the flags that acknowledge the risk:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r45\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm -IncludeReplacement -SnapshotTaken -AllowSignOut
```

The run resumes itself after each sign-in through a scheduled task. **You sign in yourself both times**; no password is handled. Set the guest to sign in automatically if you want it fully unattended.

With `-ExternalSignIn` a host automation does the sign-ins: run `-ConfirmDisposableVm -IncludeReplacement -SnapshotTaken -ExternalSignIn`, then `-Resume -ConfirmDisposableVm` after each of two fresh sign-ins. It needs no elevation. The `WindowManager VM acceptance` workflow in [SubZeroDev.Automation.Acceptance](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance) does this on a disposable Hyper-V VM with no manual step.

| Option | Meaning |
| --- | --- |
| `-Only Coexistence,WinX,AltTab,Hover,Desktop,TaskbarTransport,ShowDesktop,FullScreen,Samples,ExplorerRestart` | Run only those probes. |
| `-WinXAttempts 20` | Real-mouse clicks on a Win+X entry (1-200). |
| `-Resume` | Used by the scheduled task or host automation. Continues an interrupted run. |
| `-ExternalSignIn` | The caller does the sign-ins: no sign-out, no scheduled task. |
| `-Abort` | Restores Explorer registration, then stops the host/runtime and removes the sign-in task. A failed unregistration stops cleanup before runtime release. |
| `-ReportOnly` | Rebuilds the report and ZIP from the results already on disk. |

## What you get

Everything lands in `C:\WindowManager-r45\acceptance-results`: `auto-observations.csv`, `auto-report.md`, screenshots, UI Automation dumps and the evidence ZIP. Each scripted gate is also recorded through `Test-AcceptanceVM.ps1 -Action Record`, so the manual runner's `observations.csv` and ZIP include it. The configured workflow uploads these automatically; a separately managed VM requires copying the ZIP out.

Verdicts: **Pass** (the scripted observation held), **Fail**, **Inconclusive** (recorded as `Blocked`; a person must look at the attached evidence) and **Skipped** (recorded as `NotRun`). Nothing the script could not observe is reported as a pass.

## Scripted

- Coexistence: the host starts beside Explorer, panels exist, 30 s stability, no log errors or warnings of concern.
- S28: twenty Win+X openings followed by real mouse clicks on Run. Each attempt must open the launcher's run box with focus; lost clicks, missing launches and focus failures retain separate outcomes. The current native result is in the ledger. Replacement stage only: beside Explorer, Win+X is Windows' own.
- S31: Alt+Tab commits with real chords across three fixture windows, menu-mode control, the Alt-release mask and Esc cancels. The first two overlays must contain all three fixtures' paint, and the second must reflect a source repaint while open. Replacement stage only.
- S29.2: hover over a taskbar button, wait for the fixture's painted content, change its colour and require the open thumbnail to update, then verify closure after pointer exit.
- S29.3: the native `TaskbarProbe.exe` (shipped in the VM package) runs under Explorer to record an Explorer baseline, then again under the replacement shell with the host taskbar trace switched on (`SUBZERODEV_WM_TASKBAR_TRACE`, set for the run and removed afterwards). Passing requires matching native results, a received-message trace, clean shutdown and UI Automation evidence of both percentage values and both overlay descriptions inside the probe's taskbar button. Screenshots and UIA trees are captured for each state. Missing evidence remains Inconclusive.
- S12.6: Win+D hides a real window, the desktop panel stays, a second Win+D restores it, and the panels return below a clicked window.
- S12.3: a borderless full-screen window covers the monitor and holds the foreground; the panels must drop below it and return afterwards. A real game or presentation is recorded as not run.
- S14.4: the two sample presets are switched through `settings.json`, the host log confirms each hot reload, and one screenshot per preset is attached. The settings file is restored afterwards. Whether they look right is Inconclusive for a person.
- S30: desktop right-click menu, rename, delete to the Recycle Bin and restore, with cleanup.
- Explorer restart while the shell runs.
- Replacement stage (optional): Explorer absent, host owns the tray and desktop, the Windows key opens the launcher, and the way back to Explorer.
- Configured workflow: signed notification identity and access setup, independent native toast production/history/activation, account-switch restoration, exact HWND reuse and observer recovery, and native jump-list tasks and custom categories.
- Configured workflow: eight fresh-sign-in/recovery stages, Windows' actual lock state, and real sign-out/restart/shutdown confirmation clicks. The host independently verifies each requested session or VM transition and the final restoration of Explorer. See the [current native ledger](NATIVE-VM-2026-12-20.md) for executed results; regression tests alone do not qualify these routes.

## Review and physical coverage

The [native ledger](NATIVE-VM-2026-12-20.md) and [dated visual review](VISUAL-REVIEW-2026-12-20.md) separate executed software checks, reviewed screenshots and physical-device requirements. A saved report's generic "Still manual" list is not a newer acceptance decision.

r45 completed all seventeen stages on Beast/SzaVerify01. All five appearance images and the additional unknown-message diagnostic pass separate review; the raw six Inconclusive rows remain unchanged. Four coexistence skips are covered by replacement results; two physical exclusive-fullscreen skips remain. The ledger records the exact source pins, archive hash and independent session-transition receipts. Remaining qualification is physical-device and intended-installation coverage listed in [the manual](VM-MANUAL.md#finish-on-the-intended-machine).

- S24.1 and S24.9 are automated in the disposable fixture, including trust/access setup. Their current native verdict is in the ledger. Trusting a certificate and granting access on a personal installation remain the account owner's choice; issue #28's daily-use observation remains open.
- S27.4: radios, DDC/CI monitors and a built-in panel are physical hardware.
- New appearance evidence is assessed directly from screenshots, with separate review records rather than rewriting the raw observations. Native jump-list execution and badge states are automated; jump lists remain the implemented readable subset.
- Physical display hotplug and mixed 100%/150% DPI need the target monitor setup; this fixture has only one virtual display ([test matrix](../test-matrix.md)).
- A real full-screen game or presentation.
- A week of daily use and the open design questions.
- Sign-ins for a separately managed guest, unless configured otherwise. The Beast/SzaVerify01 workflow already handles them.

If the guest becomes unusable, restore the snapshot from the hypervisor. `-Abort` is the in-guest way back.
