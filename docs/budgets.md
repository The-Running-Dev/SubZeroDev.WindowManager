# Performance budgets

Each budget is the 90th percentile of ten measured runs plus 20%, rounded down. The reference column comes from the reference machine (16 logical processors, Windows 11 26200, one 3440×1440 monitor at 125%), measured on 2 November 2026. The CI column comes from the `budgets` job on a GitHub `windows-latest` runner on the same day. The runner's numbers differ enough from the reference machine's that it has budgets of its own: memory is lower at 100% scale and startup is noisier.

| Metric | What is measured | Reference | CI |
| --- | --- | --- | --- |
| `startupMs` | Guardian start until all three built-in plugins show a live view (ms) | 2300 | 2400 |
| `hostPrivateMb` | Host private bytes after 60 s idle (MiB) | 114 | 73 |
| `clockPrivateMb` | Clock worker private bytes after 60 s idle (MiB) | 13.3 | 11.3 |
| `runningWindowsPrivateMb` | Running-windows worker private bytes after 60 s idle (MiB) | 14.5 | 11.9 |
| `launcherPrivateMb` | Launcher worker private bytes after 60 s idle (MiB) | 19 | 16.6 |
| `hostIdleCpuPercent` | Host CPU over 60 s idle (% of one core) | 8.1 | 6.5 |
| `hotkeyToPopupMs` | Launcher hotkey until the popup is shown with the query focused, second open (ms) | 26 | 27 |
| `clickToForegroundMs` | Click on a minimised window's item until it is the foreground window (ms) | 92 | 92 |
| `replacementStartupMs` | Guardian start in replacement mode until every item of the built-in `subzerodev.shell` layout shows a live view (ms) | 2354 | 12220 |

## How they are measured

`BudgetTests` in the end-to-end tests does the measuring. Each run starts the guardian with a fresh data folder and a layout holding the clock, the running-windows strip and the launcher, then:

1. Startup is the time from starting the guardian to the latest moment one of the three views went live, stamped by the host.
2. Idle waits 60 s, then reads the host's CPU time over that minute and the private bytes of the host and each worker.
3. The hotkey opens the launcher once, closes it, then times the second open, as S8.1 does.
4. A test window is minimised and its item clicked; the test polls for it to become the foreground window.

Replacement startup (S23) is measured separately: the guardian starts with `--mode replacement` and no layout of its own, so the host shows the built-in `subzerodev.shell` layout with all twelve items. The test hook fakes Explorer, the shell roles and the indicator devices, so nothing on the machine changes. Its runs go to `replacement.json`.

The notifications worker (S24.8) is guarded rather than budgeted: `NotificationsTests` runs it against a fake history for 10 s with nothing changing and fails when it uses 2% of a core or more. The fake now observes file changes rather than polling metadata every 100 ms; the production provider resyncs every 60 s and refreshes when the centre opens. It avoids Windows event registration because that registration crashed the notification broker in the native VM comparison. The test now checks three consecutive ten-second windows in each of three fresh workers; every window must pass. See the [S24.8 investigation](acceptance/NOTIFICATION-IDLE.md) for activity traces and the separate portable comparison. The pop-up path creates no window until the first notification, so it adds nothing to host start.

The 300-window idle test adds cloaked windows, which the strip does not list, so it measures tracking. `C7_hundreds_of_listed_windows_are_drawn_as_strip_buttons_and_idle_is_measured` adds the same windows listed, checks the strip drew all 300 buttons and writes `strip.json` (`drawnButtons`, `drawMs`, `hostPrivateMb`, `runningWindowsPrivateMb`, `hostIdleCpuPercent`, `hostIdleWithDiagnosticsCpuPercent`) separately. Neither result is folded into the other, and the drawn-strip numbers have no budget until ten runs give them one.

First CI measurement (`budgets` job of CI run 50020653724 on `61e6edd`, three runs on a 4-processor runner, medians): 300 of 300 buttons drawn, `drawMs` 682 (max 803), `hostPrivateMb` 102 (max 114), `runningWindowsPrivateMb` 16.5, `hostIdleCpuPercent` 27.1 (24.7 to 27.5). The tracking-only 300-window test on the same run idled at 3.0% (2.5 to 3.5). The strip draw adds about 24 points of idle CPU. The status hook walks the visual tree every 250 ms and 300 buttons make that walk longer, so part or all of that may be the hook and not the shipped host; nothing yet separates the two. A run with the hook's snapshot interval raised, or a profile of the idle host, would show which. Until then 27% is a measurement, not a budget.

Since the [heartbeat/DWM/performance investigation](acceptance/PERFORMANCE-2026-12-19.md), C7 measures two consecutive 60-second idle intervals in the same process: `hostIdleWithDiagnosticsCpuPercent` includes the 250 ms status snapshots; `hostIdleCpuPercent` pauses only those snapshots, after a four-second settling interval. Rendering, window tracking, workers, command polling and the dispatcher watchdog continue. The test resumes snapshots and checks all 300 synthetic windows and buttons still exist. The acknowledged mode switch and a fresh snapshot generation prevent a stale status file from passing that check. This paired diagnostic comparison is not a production profile: the hook's command polling and watchdog still run. Other budget tests retain their existing measurement semantics and limits.

Snapshot bounds now use a per-snapshot XAML-root lookup instead of walking each control's ancestors against every host window. The watchdog cancels completed probe timeouts rather than retaining forty timers per second. These changes reduce diagnostic overhead; native rendering and heartbeat pause acceptance still require the new VM run. The old 27.1% includes snapshots and must be compared with the new `hostIdleWithDiagnosticsCpuPercent`, not with the paused value.

The host caps .NET's gen0 budget (`runtimeconfig.template.json`), so `hostPrivateMb` does not follow the CPU's cache size.

## Measuring

On the reference machine, from a Release build:

```bash
SUBZERODEV_WM_BUDGETS=measure SUBZERODEV_WM_BUDGET_OUT=artifacts/budgets tests/SubZeroDev.WindowManager.EndToEnd.Tests/bin/Release/net10.0-windows10.0.26100.0/win-x64/SubZeroDev.WindowManager.EndToEnd.Tests.exe -class SubZeroDev.WindowManager.EndToEnd.Tests.BudgetTests
```

`measurements.json` holds every run, the p50, p90 and maximum, and the suggested budget for each metric. Copy the suggested budgets into the table and record why in `design/90-decisions.md`.

## Checking

The `budgets` job in `.github/workflows/ci.yml` runs startup, idle and replacement startup three times on every pull request with `SUBZERODEV_WM_BUDGETS=ci` and fails when a median is more than 10% over its CI budget. `SUBZERODEV_WM_BUDGETS=reference` checks against the reference column instead. `SUBZERODEV_WM_BUDGET_RUNS` changes the number of runs.

For ten CI samples, including the experimental 300-button strip comparison, dispatch CI against the candidate branch:

```powershell
gh workflow run ci.yml --repo The-Running-Dev/SubZeroDev.WindowManager --ref fix/heartbeat-dwm-strip-performance -f budget_runs=10
```

This changes the sample count only for that explicit run. Pull-request runs remain at three samples, existing limits still apply, and every invocation is retained in the `budgets` artifact. Ten CI samples do not replace the ten controlled reference-machine measurements needed before setting a strip budget.

CI retries only `S23_2_replacement_startup_stays_within_budget` and `S25_11_idle_with_hundreds_of_windows_stays_within_budget` once, through `tools/Check-Budgets.ps1`. Other budget tests fail immediately. Thresholds, run counts and assertions are unchanged. Each invocation writes XML and measurements into a separate subdirectory of the uploaded `budgets` artifact; a recovered failure emits a warning and a step-summary entry. A second failure fails the job. This limits the two observed slow-runner flakes without silently discarding the first result.
