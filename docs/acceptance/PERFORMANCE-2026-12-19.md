# Heartbeat, DWM and 300-window performance investigation

## r45 complete native run — 21 December

Successful [Full run 50745693862](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50745693862) retains zero `HeartbeatSchedulerDelayed` entries in the latest cumulative host log. Its single `ThumbnailUnavailable` at `07:08:37.5883656Z` is the desktops plugin's deliberately hidden other-desktop window: DWM has nothing to draw, so the declared card fallback is used. The immediately following `other-desktop-card-activates-window` check passed and explicitly does not infer hidden-window pixels from that card. This is separate from the passing real hover preview (Plum to DeepSkyBlue while open) and Alt+Tab overlays (all three fixtures in 2/2 captures and a live repaint in 1/1). There is no claim of zero DWM fallbacks or universal physical-GPU qualification.

Three unchanged-worker, unprofiled ten-second notification-idle samples were **0.000%, 0.000%, 0.468%** of one core, each below the unchanged strict 2% limit, with one worker and no process-set change. Two zero-payload unknown taskbar numbers (`0xC0CD`, `0xC1AF`) were safely ignored. The initial `0xC0CD` observation is separately assessed in the [native ledger](NATIVE-VM-2026-12-20.md#r45-full-qualification--21-december); native progress/overlay transport independently passed. Evidence ZIP SHA-256: `b3a6bc0a6af04f887b25a48503a403e22171ef18d366a1f8023152f77b2c8dd4`.

## r45 product CI measurements — 21 December

All seven checks passed on product source `233c333bc7a39b66dc4a3c60859b970d438655cf` in [CI 50743669258](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50743669258) and [release 50743669260](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50743669260). The downloaded budget artifact records three samples per metric on four-processor runner `runnervm8z2it`. Median/max startup was **1,110/1,110 ms**, normal-host private memory **44.53/45.47 MB**, and normal idle **5.52%/5.55%** of one core. Replacement startup was **1,971/2,045 ms**. With 300 tracked windows, private memory was **47.50/49.26 MB** and idle **3.38%/4.24%**. Both retry-eligible checks passed on attempt 1; budgets and tolerances were unchanged.

The separate strip experiment drew all 300 buttons in every sample. Median/max draw time was **700.25/720.94 ms**, private memory **85.49/93.01 MB**, idle with diagnostic snapshots paused **1.64%/1.74%**, and idle with snapshots active **20.37%/20.48%**. These strip metrics have no acceptance threshold. Hosted-runner results are not a controlled comparison with older runs and do not qualify the physical reference or ten-sample strip budget. Complete native qualification remains separate in the [VM ledger](NATIVE-VM-2026-12-20.md).

## r44 CI measurements — 21 December

All seven checks passed on instructions head `d1f9b874286a6383a08482c3754204515a36346f` in [CI 50732054355](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50732054355) and [release 50732054576](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50732054576). The downloaded budget artifact records three samples per metric on four-processor runner `runnervm8z2it`. Median/max startup was **1,470/1,485 ms**, normal-host private memory **42.67/42.79 MB**, and normal idle **6.56%/6.64%** of one core. The idle median exceeds the 6.5% nominal budget but passes the existing 10% tolerance (7.15%); neither budget nor tolerance changed. Replacement startup was **2,588/2,615 ms**. With 300 tracked windows, private memory was **45.80/47.43 MB** and idle **3.75%/4.66%**. Both retry-eligible checks passed on attempt 1.

The separate strip experiment drew all 300 buttons in every sample. Median/max draw time was **884.23/965.26 ms**, private memory **81.91/84.63 MB**, idle with diagnostic snapshots paused **1.72%/2.11%**, and idle with snapshots active **38.99%/41.46%**. Those strip metrics have no acceptance threshold. These hosted-runner observations are not a controlled comparison with older runs and do not qualify the physical reference or ten-sample strip budget. Native qualification remains separate in the [VM ledger](NATIVE-VM-2026-12-20.md).

## r43 CI measurements — 21 December

All seven checks passed on instruction head `817c854` in [CI 50721235958](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50721235958) and [release 50721235960](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50721235960). The downloaded budget artifact has three samples per metric on four-processor runner `runnervm8z2it`. Median/max startup was **1,413/1,447 ms**, normal-host private memory **42.76/43.25 MB**, and normal idle **6.07%/6.38%** of one core. Replacement startup was **2,528/2,579 ms**. With 300 tracked windows, private memory was **45.79/46.07 MB** and idle **3.33%/3.96%**. Both retry-eligible checks passed on attempt 1; budgets and retry limits were unchanged.

The separate strip experiment drew all 300 buttons in every sample. Median/max draw time was **793.48/842.90 ms**, private memory **86.40/88.14 MB**, idle with diagnostic snapshots paused **1.77%/2.14%**, and idle with snapshots active **25.49%/26.26%**. These strip metrics have no acceptance threshold. Hosted-runner results are not a controlled comparison with older runs or qualification of the physical reference. Native results remain separate in the [VM ledger](NATIVE-VM-2026-12-20.md).

## r42 CI measurements — 21 December

[CI 50711754295](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50711754295) passed on `100750ef732c466a1e4033a6a7f5df5a6139264d`. Its downloaded budget artifact records three samples per metric on four-processor runner `runnervm8z2it`. Median/max startup was **1,053/1,072 ms**, normal-host private memory **43.18/47.35 MB**, and normal idle **4.82%/5.03%** of one core. Replacement startup was **1,904/1,996 ms**. With 300 tracked windows, private memory was **47.41/47.79 MB** and idle **3.36%/3.38%**. Both retry-eligible checks passed on attempt 1; existing budgets and retry limits were unchanged.

The separate strip experiment drew all 300 buttons in every sample. Median/max draw time was **663.87/741.68 ms**, private memory **87.30/91.74 MB**, idle with diagnostic snapshots paused **1.41%/1.67%**, and idle with snapshots active **21.86%/25.56%**. Those strip metrics have no acceptance threshold. These hosted-runner observations are not a controlled comparison with older runs, do not replace the earlier ten-sample CI evidence, and do not qualify the physical reference. Native qualification remains recorded separately in the [VM ledger](NATIVE-VM-2026-12-20.md).

## r41 full retry — 21 December

The latest cumulative host log from failed [retry 50701842087](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50701842087) contains zero `HeartbeatSchedulerDelayed` and zero `ThumbnailUnavailable` entries. Three unchanged-worker, unprofiled ten-second notification-idle samples measured **0.000%, 0.156%, 0.936%** of one core, each below the unchanged 2% limit. One unknown `0xC18C` taskbar message was ignored; two trace-file-already-exists entries followed intentional host restarts. These observations do not qualify universal taskbar decoding, physical GPU cloaking or the fresh sign-in/power stages that did not pass. Complete archive SHA-256: `e78ef55fd5158b7380e279b5a41cbf2923afd273a86281e7879e00ae1a41e4c7`.

Current qualification and bundle provenance are in the [native VM ledger](NATIVE-VM-2026-12-20.md). The dated runs and r17 instructions below are retained investigation history; use [VM-START-HERE](VM-START-HERE.md) for the current candidate.

The native r16 run completed: 50 Pass, 0 Fail, 9 Inconclusive and 9 Skipped. It recorded no heartbeat scheduler-delay warnings or DWM thumbnail refusals. [The r16 evidence assessment](R16-RESULTS-2026-12-19.md) separates those results from the remaining visual, badge and hardware acceptance gates. The next candidate must rerun the corrected paint and badge checks; a green orchestration run alone does not close acceptance. The current downloadable candidate's exact build commit, workflow run and SHA-256 are recorded in [bootstrap-build.json](bootstrap-build.json).

## Evidence and fixes

The r15 VM evidence from [acceptance run 49875661724](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/49875661724) contains heartbeat checks delayed by 6–35 seconds, often for both workers together. A delayed host check cannot establish a hung worker. The existing policy restarts the silence deadline after such a pause; it also cleared the outstanding-request marker, temporarily losing timeout protection for a request still in flight. `HeartbeatLease` preserves the marker while restarting the deadline. Normal timeout behavior remains ten seconds since the last successful reply, as S3.2 requires. Successful replies clear the marker; failed retries cannot extend the deadline. The warning now includes the plugin, thread-pool counts, pending work and cumulative GC pause time to distinguish host scheduling pressure from worker failure on the next run. The r15 logs alone cannot distinguish VM descheduling, GC and thread-pool starvation; this change does not claim to cure an unmeasured 35-second host pause.

The two `DwmRegisterThumbnail` failures (HRESULT `0x80070057`) identify `WindowsForms10.STATIC...` sources with the fixture titles WM-ACC-B and WM-ACC-C. Those are the fixtures' label controls. WinEvents report `OBJID_WINDOW` for child controls too, and the facts reader previously admitted them. DWM requires top-level source and destination windows. `Win32WindowFacts` now rejects `WS_CHILD` handles before reading their identity or facts. Owned top-level popups remain eligible; testing ownership or `GetParent` would incorrectly exclude them. This removes the demonstrated invalid source path. It does not turn a successful registration or a screenshot colour count into proof of a live image; inspect Alt+Tab and hover previews in the VM.

The earlier C7 CI measurement drew 300 buttons but reported a median 27.1% of one CPU core while the status hook walked every control every 250 ms. Computing each control's bounds walked its ancestors separately for each panel/popup. Bounds now resolve through one XAML-root map per snapshot. The dispatcher watchdog also left a one-second timeout timer alive after every successful 25 ms probe; `WaitAsync` disposes that timeout when the probe completes. The watchdog runs only in debug/test-hook sessions, so it cannot explain the native r15 pauses.

C7 now records both diagnostic-on and snapshot-paused idle CPU in the same host, verifies pause/resume acknowledgements and a fresh status generation, and proves all 300 windows/buttons remain after resuming. Rendering, model updates, workers and the watchdog keep running. [Budget documentation](../budgets.md) defines the metrics. Existing budgets and retry limits are unchanged; a new strip budget still needs ten measured runs on both target machines.

## Verification

Hidden native-window coverage rejects a child label while accepting its top-level parent and an owned popup. Restoring the previous admission check makes that test fail. Deterministic heartbeat tests cover the normal silence deadline, a 35-second scheduler pause with an outstanding request, successful replies and failed retries. Restoring the pause's request-marker reset makes the pause test fail. Full Core tests and CI results belong in the pull request; no interactive acceptance test runs on the development desktop.

## Run r17 inside the disposable VM

Use the VM console, install its graphics integration tools and take a snapshot. In **64-bit Windows PowerShell**, install into a fresh folder (an older r15 receipt cannot be reused):

```powershell
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$setup = irm 'https://raw.githubusercontent.com/The-Running-Dev/SubZeroDev.WindowManager/acceptance-vm-2026-12-19-r17/tools/Start-AcceptanceVM.ps1'
& ([scriptblock]::Create($setup)) -InstallDirectory 'C:\WindowManager-r17' -NoLaunch
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r17\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm
```

For the full replacement-shell run, take another snapshot and open **PowerShell as administrator** in the VM:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r17\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm -IncludeReplacement -SnapshotTaken -AllowSignOut
```

Leave the console alone while probes send input. Sign back into the same test account at both sign-outs; the scheduled task resumes the run and restores Explorer. Do not start a second run while one is awaiting sign-in. Results and the evidence ZIP are under `C:\WindowManager-r17\acceptance-results`. Check `auto-report.md`, Alt+Tab/hover screenshots, and the included host log for `ThumbnailUnavailable` and `HeartbeatSchedulerDelayed`. Any new scheduler warning includes its diagnostic counters. A new DWM rejection must retain its full source/destination description. An inconclusive gate still needs a person; a successful script exit is not acceptance of those gates.

Recovery from an elevated VM PowerShell:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r17\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm -Abort
```

If the guest cannot open a terminal, restore the hypervisor snapshot. Hardware radio/DDC/CI/panel checks and the week of daily use remain outside this VM run. No SDK, Git or Codex is needed inside the VM.

## Later native and CI measurements

[Native r21 run 50527657978](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50527657978) has 68 Pass, 7 Fail, 6 Inconclusive and 6 Skipped. The final host log has no `HeartbeatSchedulerDelayed`, `ThumbnailUnavailable` or `TaskbarMessageUndecoded` entries. It retains ten `WindowGone` entries during fixture teardown. Live hover repainting, live Alt+Tab repainting, ten Alt+Tab commits, five cancels, twenty Win+X pointer selections, desktop rename/Recycle Bin/empty-space menu and other-desktop activation pass. The three real notification-worker idle intervals measure 0.156%, 0.936% and 0.624% of one core, all below the unchanged strict 2% limit. These measurements do not clear that run's failed software checks.

The seven failures exposed acceptance-fixture defects: the second publish reused the producer's embedded package identity; a mutually supervising Guardian/Host pair raced acceptance shutdown; the native jump-list window inherited hidden startup state; an absent account switch threw in Windows PowerShell 5.1; and the notification producer failed COM registration before publishing. The r23 candidate separates the access apphost, validates both embedded identities, drains supervised processes to a quiet interval, shows the real jump-list window, reads an absent switch as its Windows default, and uses the OS toast API for the acceptance producer. Reverting the shutdown, visibility and switch fixes fails their entry-point regressions. Both PowerShell versions pass the corrected entry points. Native requalification remains required; no notification-history pass is inferred from fixture compilation.

[CI 50531233315](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50531233315), source `4187c07e5f9def72628e540040c0b87c26773bfd`, retains the `budgets` artifact. On its four-processor runner the three C7 runs draw all 300 buttons. Median draw time is 586.54 ms (max 589.04), host private memory 88.03 MB (max 90.34), and snapshot-paused idle 0.83% of one core (max 0.89). With snapshots active the same-process median is 17.78% (max 19.80). This supports substantial diagnostic-snapshot overhead, not a claim that the paused measurement represents a hook-free production host. C7 has no invented threshold: ten reference/CI measurements are still required before defining a strip budget.

The same CI run passes the existing budgets: startup median 879 ms / 2400 ms budget, host private memory 43.12 / 73 MB, host idle 3.85% / 6.5%, replacement startup 8890 / 12220 ms, tracking-only 300-window host memory 46.58 / 73 MB and idle 2.32% / 6.5%. All nine isolated fake-provider notification idle intervals pass, ranging from 0.156% to 0.937% of one core. This fake-provider result is separate from the three real-provider VM measurements above.

## r23 source CI qualification

[CI 50533296126](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50533296126), source `9b471fb71920f963c11d89800732f55cb51bc1eb`, passes all six jobs, and [release 50533296086](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50533296086) passes separately. The build reports 500 Core tests passed, 161 desktop tests passed and 11 desktop tests skipped. The `budgets` artifact records all existing budgets passing on their first attempt on a four-processor runner:

| Measurement | Median | Maximum | Unchanged budget |
| --- | --- | --- | --- |
| Startup | 1134 ms | 1411 ms | 2400 ms |
| Host private memory | 44.01 MB | 44.45 MB | 73 MB |
| Host idle, one core | 4.90% | 5.13% | 6.5% |
| Replacement startup | 9942 ms | 9957 ms | 12220 ms |
| Tracking-only 300-window host memory | 48.44 MB | 50.11 MB | 73 MB |
| Tracking-only 300-window host idle, one core | 2.76% | 3.05% | 6.5% |

The three C7 samples draw all 300 buttons. Median draw time is 677.58 ms (max 775.31), host private memory 87.07 MB (max 89.13), and snapshot-paused idle 1.46% of one core (max 1.77). With diagnostics active the median is 24.23% (max 25.61). This remains an experimental comparison with no new threshold; it does not qualify performance on the intended physical machine. All nine isolated fake-provider notification idle intervals pass, ranging from 0.156% to 1.250% of one core. Native notification history, activation and real-provider measurements require the separate VM evidence.

## r29 worker-startup starvation correction

The corrective r28 native log records three genuine startup scheduler delays of 5,140–6,156 ms. The host had fifteen busy pool threads, fourteen to sixteen pending work items and no recorded GC pause. Worker stderr uses synchronous anonymous pipes. Calling `StreamReader.ReadLineAsync` on these streams falls back to blocking pool work: every quiet worker can occupy a pool thread needed by heartbeats and RPC.

`WorkerStandardErrorPump` drains each stderr stream on a dedicated long-running reader, preserving line logging, EOF/disposal and error handling. It does not raise pool minimums, extend heartbeat deadlines or suppress warnings. A regression using a synchronous blocking stream fails with the original async implementation and passes with the dedicated reader; all 502 Core tests pass.

[Product-source CI 50580109175](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50580109175), source `f06882585b9b92773c5925b4ebe507db704cdb9c`, passes all six jobs. On its four-processor runner, three replacement-startup samples are 1,999, 2,883 and 1,906 ms against the unchanged 12,220 ms budget. This is a different hosted run, not a controlled before/after comparison. All three C7 samples draw 300 buttons; median/max snapshot-paused idle is 1.30%/1.46%, versus 24.48%/24.83% with snapshots active. Native scheduler and strict notification-idle qualification and the independent ten-sample CI result are tracked in the current ledger. No strip threshold has been introduced.


## Current r29 native and ten-sample results

The r29 native host log contains no heartbeat warnings, and the production notification history, activation and switch restoration checks pass. The third strict notification idle interval fails at 2.339229% of one core (0.234375 CPU seconds over 10.0193267 seconds). The limit remains below 2%; timing near the minute resync is a correlation, not an attribution. The r29 runner stopped after two stages with a missing-file exception; its replacement guest had completed, and later sign-in/power stages did not run. The shared runner now retains the exact failing stack and operation if this recurs.

Ten-sample CI 50581418056 passed all six checks. Replacement startup median/max is 2,439/3,235 ms. The 300-button strip drew all buttons in all ten samples; paused idle median/max is 1.87%/2.71%, compared with 27.46%/32.69% with diagnostic snapshots active. Normal-host idle median/max is 6.20%/6.77%; the existing tolerance policy passed, which is not an all-samples-below-6.5% claim. Full measurements and provenance are in [the native ledger](NATIVE-VM-2026-12-20.md). A physical reference and strip threshold remain open.

VM trace 50587686150 completed with the profiler runtime isolated from product processes. Its sampled-thread-time report is dominated by waits and does not establish a product CPU hot path. Instrumented CPU is not used to qualify the unprofiled gate. Earlier profiler setup failures and invalid samples remain recorded in the native ledger. No product CPU change is justified by those samples alone.

## Native Windows CPU attribution and candidate correction

[Windows kernel trace 50599947012](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50599947012) completed against the unchanged r30 notification worker. Its CPU-stack report contains 275 sampled milliseconds: 162 ms exclusive in `clrjit`, 68 ms exclusive in `coreclr`, and 265 ms inclusive on threads named `.NET Tiered Compilation Worker`. Unlike the earlier thread-time report, these are sampled CPU stacks. Fourteen instrumented ten-second process measurements include one interval at 2.03% of one core; they remain diagnostic, not acceptance measurements.

The notification executable now disables tiered compilation through its generated runtime configuration. This makes methods compile once, avoiding background recompilation in a mostly idle worker. It is scoped to this executable; it does not change the below-2% idle limit, skip samples, cache notification history, or change polling. Startup and unprofiled native CPU still require the new candidate's checks before this correction can be called qualified. The setting and its startup tradeoff follow [Microsoft's compilation configuration documentation](https://learn.microsoft.com/en-us/dotnet/core/runtime-config/compilation).

## r41 CI measurements

All seven checks passed on PR head `fb48b1f9e4ce485863d207b9fb1464ffaed8b01c`: [CI 50694613906](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50694613906) and [release 50694613904](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50694613904). The retained `budgets` artifact records three samples on four-processor runner `runnervm8z2it`. Replacement startup and tracking-only checks passed on their first attempts; no budget or tolerance was changed.

| Measurement | Median | Maximum | Unchanged budget |
| --- | --- | --- | --- |
| Startup | 1416 ms | 1424 ms | 2400 ms |
| Host private memory | 44.06 MB | 44.77 MB | 73 MB |
| Host idle, one core | 5.65% | 5.99% | 6.5% |
| Replacement startup | 2556 ms | 2581 ms | 12220 ms |
| Tracking-only 300-window host memory | 47.07 MB | 47.43 MB | 73 MB |
| Tracking-only 300-window host idle, one core | 3.49% | 3.91% | 6.5% |

The separate C7 strip experiment drew all 300 buttons in every sample. Median/max draw time was 848.23/907.61 ms, host private memory 89.88/93.40 MB and snapshot-paused idle 1.67%/1.74% of one core. With diagnostic snapshots active, median/max idle was 23.82%/24.44%. These are diagnostic comparisons on this CI runner, not a controlled comparison with older runs or physical-reference qualification. C7 still has no new threshold. The earlier ten-sample CI result remains separate; the current unprofiled native notification, heartbeat and DWM results belong in the native execution ledger.

## r41 first Full native measurements

[Run 50694929718](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50694929718) retained three notification-worker samples of **0.156%, 0.000% and 0.624% of one core**, each over ten seconds with one unchanged worker. All passed the original strict <2% gate. The latest retained `signin-missing/logs/host-20261220.log` contains **zero `HeartbeatSchedulerDelayed`**, one `ThumbnailUnavailable` and one `TaskbarMessageUndecoded`; this is not a warning-free log claim.

The thumbnail warning occurs during the other-desktop activation probe, immediately before its source window disappears. That probe explicitly qualifies card activation without inferring live pixels for a hidden window; the separate Alt+Tab live-paint probe passed. The undecoded message `0xC18C` occurs during the real Win+E folder-opening probe. Its format remains unknown and is ignored; the independent native progress/overlay transport probe passed. Neither warning is relabelled as a decoded message or live cross-desktop DWM support.

This Full run stopped on a reboot input-worker fixture failure after ten stages. These measurements do not qualify the unexecuted fresh held-Shift, final sign-in or power stages, continuous reliability, or physical reference performance.
