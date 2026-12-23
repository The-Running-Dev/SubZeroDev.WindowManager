# Monitor, DPI and full-screen test matrix

The unit/desktop rows run in `MonitorTests` on every build. Extra monitors there are simulated through the test hook (`<hook>\monitors`), so the real display configuration is never touched; a simulated monitor has no taskbar and the shell refuses app bars on it, so its panels show as overlay. The [unattended VM ledger](acceptance/NATIVE-VM-2026-12-20.md) records separate native Explorer-restart, Win+D and notification checks. Physical display rows still require the intended hardware; a disruptive desktop action alone no longer makes a row manual.

Development desktop: one monitor, 3440 × 1440 at 125 % (120 DPI). The unattended Hyper-V acceptance fixture is separate: its recent native evidence is 1024 × 768 on one virtual display. Neither environment qualifies physical monitor hotplug or multiple-monitor DPI transitions.

| Scenario | Acceptance | How | Result |
| --- | --- | --- | --- |
| Panel on `all` monitors, a monitor added, removed and added again | S12.1 | Automated, simulated second monitor at 100 % | Pass |
| Thickness 40 DIP on a 100 % monitor (40 px) and a 150 % monitor (60 px) | S12.2 | Automated, simulated monitors at 96 and 144 DPI | Pass |
| Full-screen window on a monitor drops its panels below it and back | S12.3 | Automated, full-screen fixture on a simulated monitor | Pass |
| Reserve panel registers again after the shell restarts | S12.4 | Automated: the app bar is removed and `TaskbarCreated` is sent to the host | Pass |
| `autoHide` collapses to 2 px and expands within 200 ms | S12.5 | Automated, cursor moved (no clicks) on the primary monitor | Pass |
| `desktop` panel stays below a normal window when activated | S12.6 | Automated, panel activated through the test hook | Pass |
| A real second monitor plugged in and out | S12.1 | Manual | Not run |
| A real display at 150 % (change the scale in Settings, then back) | S12.2 | Manual | Not run |
| A full-screen game or presentation on the primary monitor | S12.3 | Manual | Not run |
| `explorer.exe` killed and restarted | S12.4 | Native VM automation | r26 passed Explorer/taskbar respawn with the same host and no overlap; r45 additionally passed independent tray re-registration after real host-shell restart and native appbar work-area restoration |
| Win+D and a click on the desktop with a `desktop` panel shown | S12.6 | Native VM automation | r45 replacement passed: normal window hid/restored, desktop panel stayed visible and remained below the normal window after a click |
| Notifications reach the history with Explorer not running, and Windows shows its own pop-ups or not | S24.1 | Native VM automation | r45 passed native history and AUMID activation with Explorer absent; fixture-specific tagged-notification cleanup completed before tray checks. r44's native Windows banner was visibly present; banner absence is not a requirement |
| A worker started suspended and put in the job object keeps its package identity; starting an application by AUMID reaches it | S24.1 | Native VM automation | r45 passed native history and actual centre-click AUMID activation with a new producer invocation receipt. Notification-specific launch arguments are not exposed by the listener |
| Certificate trust, notification access and the notifications switch | S24.9 | External setup in the disposable VM; personal setup on the intended machine | r45 passed fixture identities' real consent, account switch-off observation and account restoration. Personal certificate trust, consent and Enterprise policy remain separate |
