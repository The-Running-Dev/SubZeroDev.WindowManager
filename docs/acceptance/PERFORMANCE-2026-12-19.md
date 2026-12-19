# Heartbeat, DWM and 300-window performance investigation

The native r16 run completed: 50 Pass, 0 Fail, 9 Inconclusive and 9 Skipped. It recorded no heartbeat scheduler-delay warnings or DWM thumbnail refusals. [The r16 evidence assessment](R16-RESULTS-2026-12-19.md) separates those results from the remaining visual, badge and hardware acceptance gates. The next candidate must rerun the corrected paint and badge checks; a green orchestration run alone does not close acceptance. The current downloadable candidate's exact build commit, workflow run and SHA-256 are recorded in [bootstrap-build.json](bootstrap-build.json).

## Evidence and fixes

The r15 VM evidence from [acceptance run 49875661724](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/49875661724) contains heartbeat checks delayed by 6–35 seconds, often for both workers together. A delayed host check cannot establish a hung worker. The existing policy restarts the silence deadline after such a pause; it also cleared the outstanding-request marker, temporarily losing timeout protection for a request still in flight. `HeartbeatLease` preserves the marker while restarting the deadline. Normal timeout behavior remains ten seconds since the last successful reply, as S3.2 requires. Successful replies clear the marker; failed retries cannot extend the deadline. The warning now includes the plugin, thread-pool counts, pending work and cumulative GC pause time to distinguish host scheduling pressure from worker failure on the next run. The r15 logs alone cannot distinguish VM descheduling, GC and thread-pool starvation; this change does not claim to cure an unmeasured 35-second host pause.

The two `DwmRegisterThumbnail` failures (HRESULT `0x80070057`) identify `WindowsForms10.STATIC...` sources with the fixture titles WM-ACC-B and WM-ACC-C. Those are the fixtures' label controls. WinEvents report `OBJID_WINDOW` for child controls too, and the facts reader previously admitted them. DWM requires top-level source and destination windows. `Win32WindowFacts` now rejects `WS_CHILD` handles before reading their identity or facts. Owned top-level popups remain eligible; testing ownership or `GetParent` would incorrectly exclude them. This removes the demonstrated invalid source path. It does not turn a successful registration or a screenshot colour count into proof of a live image; inspect Alt+Tab and hover previews in the VM.

The earlier C7 CI measurement drew 300 buttons but reported a median 27.1% of one CPU core while the status hook walked every control every 250 ms. Computing each control's bounds walked its ancestors separately for each panel/popup. Bounds now resolve through one XAML-root map per snapshot. The dispatcher watchdog also left a one-second timeout timer alive after every successful 25 ms probe; `WaitAsync` disposes that timeout when the probe completes. The watchdog runs only in debug/test-hook sessions, so it cannot explain the native r15 pauses.

C7 now records both diagnostic-on and snapshot-paused idle CPU in the same host, verifies pause/resume acknowledgements and a fresh status generation, and proves all 300 windows/buttons remain after resuming. Rendering, model updates, workers and the watchdog keep running. [Budget documentation](../budgets.md) defines the metrics. Existing budgets and retry limits are unchanged; a new strip budget still needs ten measured runs on both target machines.

## Verification

Hidden native-window coverage rejects a child label while accepting its top-level parent and an owned popup. Restoring the previous admission check makes that test fail. Deterministic heartbeat tests cover the normal silence deadline, a 35-second scheduler pause with an outstanding request, successful replies and failed retries. Restoring the pause's request-marker reset makes the pause test fail. Full Core tests and CI results belong in the pull request; no interactive acceptance test runs on the development desktop.

## Run r16 inside the disposable VM

Use the VM console, install its graphics integration tools and take a snapshot. In **64-bit Windows PowerShell**, install into a fresh folder (an older r15 receipt cannot be reused):

```powershell
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$setup = irm 'https://raw.githubusercontent.com/The-Running-Dev/SubZeroDev.WindowManager/acceptance-vm-2026-12-19-r16/tools/Start-AcceptanceVM.ps1'
& ([scriptblock]::Create($setup)) -InstallDirectory 'C:\WindowManager-r16' -NoLaunch
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r16\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm
```

For the full replacement-shell run, take another snapshot and open **PowerShell as administrator** in the VM:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r16\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm -IncludeReplacement -SnapshotTaken -AllowSignOut
```

Leave the console alone while probes send input. Sign back into the same test account at both sign-outs; the scheduled task resumes the run and restores Explorer. Do not start a second run while one is awaiting sign-in. Results and the evidence ZIP are under `C:\WindowManager-r16\acceptance-results`. Check `auto-report.md`, Alt+Tab/hover screenshots, and the included host log for `ThumbnailUnavailable` and `HeartbeatSchedulerDelayed`. Any new scheduler warning includes its diagnostic counters. A new DWM rejection must retain its full source/destination description. An inconclusive gate still needs a person; a successful script exit is not acceptance of those gates.

Recovery from an elevated VM PowerShell:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r16\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm -Abort
```

If the guest cannot open a terminal, restore the hypervisor snapshot. Hardware radio/DDC/CI/panel checks and the week of daily use remain outside this VM run. No SDK, Git or Codex is needed inside the VM.
