# Finishing replacement-shell acceptance

The implementation slices S1–S31 are marked done. That records implementation progress, not completion of the native acceptance gates. Do not call the replacement shell accepted or publish native taskbar-badge support while the required evidence below is missing.

This ledger reconciles the S31 handoff with main at `4951f01` (including PR #45's taskbar transport diagnostic). Automated tests use isolated data, marked keys, synthetic windows and fake devices. They cannot establish behavior at a real Explorer-free sign-in.

A script can run most VM checks and collect the evidence: see the [scripted acceptance run](acceptance/VM-SCRIPTED.md), which also lists what stays manual. The [VM start guide](acceptance/VM-START-HERE.md), [inspection and verification report](acceptance/INSPECTION.md), and [local build provenance](acceptance/acceptance-build.json) are retained with this ledger. The historical candidate patch is beside them; downloadable CI builds are Actions artifacts rather than Git source files.

## Remaining gates

Current qualification is recorded in the [20 December unattended VM ledger](acceptance/NATIVE-VM-2026-12-20.md), including exact candidate hashes, failed attempts, corrective runs and the physical-device boundary. It takes precedence over the historical gate inventory below. PR #93 remains on its owner's merge hold. The seventeen-stage harness automates fresh sign-ins, keyboard paths, lock and session-ending actions. The full r30 run passed ten stages but failed before Shift recovery; its native tray, Settings-link and notification CPU failures remain recorded. Focused run 50600592687 subsequently qualified the real lock transition but failed sign-out menu readiness. The [r32 focused run](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50607226878) failed after four of eight stages: CPU samples and Lock passed; the tray icon was admitted but absent from the panel, Settings activation returned false, and the sign-out worker lost its confirmation before clicking. The next candidate changes power-worker startup ordering, adds direct Settings activation as a fallback, and traces tray publication through rendering. Native retesting and a full-scenario repeat remain required; no current native pass is claimed.

The [20 December VM visual review](acceptance/VISUAL-REVIEW-2026-12-20.md) records direct inspection and passing results for all five appearance checks through r30, separately from their unchanged Inconclusive CSV rows. The native ledger also records actual pointer, thumbnail, taskbar, desktop-action and fresh-sign-in evidence. The table below distinguishes that evidence from remaining qualification work; a failed suite is never reported as a passing suite because earlier observations passed.

| Area | Evidence still needed | Where to run | Completion rule |
| --- | --- | --- | --- |
| Shell registration and recovery, issue #28 | Settings off, following Explorer sign-in, restore command, exhausted restart budget and missing host passed again in r30. Corrective r28 passed Shift bypass and final CLI-off restoration, but the latest full r30 run stopped before those stages. The Sticky Keys fixture correction and all session-ending actions still require a successful current repeat | Disposable account/VM first; daily-use evidence on the intended machine | Fill the tables in [replacement-mode.md](replacement-mode.md) from actual evidence; keep #28 open for remaining criteria, including daily use |
| S24.1 / S24.9 notifications | r28 passed Explorer-free history, identity under normal job launch, real AUMID activation, trust/consent and account-switch restoration. One saved frame showed no Windows banner; it does not prove continuous absence | Tested VM qualified for those recorded observations | Preserve the native receipts and exact limits of the screenshot evidence. Personal consent remains an account setup step |
| S26.8 thumbnails | Native VM live hover and Alt+Tab updates passed; physical placement/scaling remains | Real DPI/monitor setup | Observe live changes and correct bounds on the intended displays |
| S26.9 other desktops | Native desktop switching/activation passed; external cloak operations returned access denied | Disposable session, already observed | Retain the supported hide/show and card fallback. Live thumbnails of other desktops remain excluded |
| S27.4 devices | Unpackaged Wi-Fi/Bluetooth control, DDC/CI on the actual monitors, built-in panel brightness | Physical hardware | Read back actual state and restore the original state; absent VM devices do not qualify this row |
| S28 pointer selection | Twenty real pointer selections passed in the native VM | Intended desktop for physical-device coverage | Retain native launch/focus receipts; Enter is not the pointer test |
| S29.2 hover | Native opening, live updates and leave/close passed | Intended displays for DPI coverage | Retain native evidence and qualify placement/scaling on the actual displays |
| S29.3 native progress/overlays | Twelve real `ITaskbarList3` calls passed with decoded progress/overlay updates and UI observations | Tested VM build qualified; intended machine for build coverage | See [taskbar-backchannel-experiment.md](taskbar-backchannel-experiment.md). The transport is build-sensitive; preserve receiver/payload and visible-state evidence |
| S29.4 jump lists | r26 passed both native task and custom-category launch receipts after the application-ID cache correction | Tested VM qualified for the supported subset | Record the supported readable/launchable subset. Pin/unpin and a complete Windows jump-list implementation are outside scope |
| S30 desktop actions | Native icon/empty-space menu, rename and Recycle Bin paths passed | Tested VM qualified; intended Desktop folders for personal configuration | Retain input and restoration evidence; fixture files do not qualify a user's folders |
| S31 Alt+Tab | Native unmarked chords, menu mask, focus, repeated commit/cancel and two live thumbnails passed | Intended GPU/driver and displays | Retain the native receipts; physical rendering coverage remains |
| Monitor/DPI/full screen | Real second display, scale change, full-screen app and shell restart | Physical setup | Complete the manual rows in [test-matrix.md](test-matrix.md) |
| S24.8 idle CPU stability | r30 failed a native sample at 2.181496% of one core. A later unmodified-product focused run passed all three samples; neither result qualifies the new CPU correction. A separate kernel CPU trace attributed 265 of 275 sampled milliseconds to the notification worker's tiered compilation thread. r32 disables tiered compilation only for that worker and awaits native verification | Disposable VM first; intended idle reference desktop for physical performance coverage | Keep the unchanged 2% limit, sampling windows and failed attempts; do not extend budget retries to this test |
| S25 version pairs | r26 release run `50552113657` has two actual Passed TRX results: an older plugin runs unchanged on the newer host; the older host refuses the newer plugin and keeps running | Release CI, qualified | No manual VM action; retain `version-pairs-s25-6/s25-6.trx` |
| S25.10 rollback | The same release run has an actual Passed result restoring the previous release's plugin and tracker together | Release CI, qualified | No manual VM action; retain `rollback-s25-10/s25-10.trx` |
| S25 native lifetimes | r26 passed exact full HWND reuse, a new production key for the replacement, the untouched window's stable key and observer-restart lifetime checks | Tested VM qualified | Preserve native receipts and failed earlier search attempts; a bounded search miss remains Inconclusive |
| C7 strip rendering | The 300-window budget adds cloaked windows with `strip: false`, so it measures tracking, not 300 drawn strip buttons. `BudgetTests.C7_hundreds_of_listed_windows_are_drawn_as_strip_buttons_and_idle_is_measured` now lists the same 300 windows, fails unless the strip draws exactly 300 more buttons, and writes `strip.json` (drawn buttons, draw time, host and worker memory, idle CPU) apart from `windows.json`. It runs in the `budgets` CI job. It has no budget column yet | The `budgets` CI job on a `windows-latest` runner; the reference desktop for the budget numbers | Read `strip.json` from a green `budgets` artifact, set CI and reference budgets for the drawn strip in `docs/budgets.md`, and assert them |

## VM sequence

1. Create Windows 11 x64, preferably the same build as the target machine. Keep Explorer configured as the shell. Use an ordinary test user for the application. Keep the VM console and snapshot restoration accessible.
2. Snapshot the clean installed guest. Record Windows build, display resolution/scale, VM graphics driver, app commit and artifact hashes. If developing inside the guest, use the SDK requested by `global.json`; a published self-contained app needs no installed .NET.
3. Copy a complete matching release folder, including its `host` and `runtime` folders. Run coexistence first; verify basic panels, input and normal exit. Do not copy the main machine's personal configuration, Desktop files or notification history.
4. Before permanent registration, run PR #45's [session-only Explorer/replacement/restored-Explorer comparison](taskbar-backchannel-experiment.md#comparison-and-restoration). It deliberately leaves sign-in registration alone. This gives us the native taskbar evidence early.
5. Snapshot again. Follow [replacement-mode.md](replacement-mode.md) to register with `--shell on`, sign out/in and qualify the cold-sign-in/recovery rows. Save `--shell status` before and after. Exercise `--shell off` and Shift escape separately; confirm Explorer returns. A successful session-only takeover does not establish cold-sign-in acceptance.
6. Test the S24/S26/S28–S31 rows above using disposable app windows/files. Stop on a failed gate, preserve logs without private notification content, and record the exact reproduction before changing the implementation.
7. Restore Explorer and verify registration, wallpaper and work area. Revert the VM snapshot when repeating destructive recovery scenarios. Hardware rows and the week of daily use remain separate.

VM performance is useful for detecting hangs, but it must not replace the reference/CI budgets or be used to raise them. A VM with no radio, DDC/CI display, built-in panel or accelerated DWM cannot qualify those device/rendering paths.

## Explicit pointer probes

After building the matching source in an idle interactive VM, run the two explicit tests from the repository root:

```powershell
$pointerTests = 'tests/SubZeroDev.WindowManager.EndToEnd.Tests/bin/Release/net10.0-windows10.0.26100.0/win-x64/SubZeroDev.WindowManager.EndToEnd.Tests.exe'
& $pointerTests -explicit only -xml artifacts/native-pointer.xml
```

These exercise ten consecutive Win+X selections and a hover preview's open/update/close path with synthetic application windows. The development desktop produced both passing and failing attempts, which remain retained. The later unattended VM supplied the native pointer evidence recorded above. The normal suite leaves these explicit tests unrun. Keep the VM idle during the probes. Running these tests with the native hook alone does not establish a real Explorer-free sign-in.

## Evidence format

For each row record: commit/artifact hash; OS build and display configuration; exact inputs; expected and observed behavior; relevant log timestamps; pass/fail/inconclusive; restoration result. Preserve failed attempts too. A missing device or unavailable observer is inconclusive, not a pass. Link the record from the owning issue/PR when that publication is requested.
