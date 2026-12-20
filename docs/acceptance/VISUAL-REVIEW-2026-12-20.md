# Static visual review — r26 and r28

All five images were directly inspected from [native run 50555583572](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50555583572), artifact `vm-evidence-50555583572-1-SzaVerify01`. The downloaded evidence ZIP has SHA-256 `55aa399886b5b4bf3f9fdf9e306938d7ad9e28f81eb922c60c8ac87944b9684c`. Paths below are relative to `guest-evidence/Standard`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence/acceptance-results/coexistence-coexistence-20261220-000428-534.png` | Pass: loaded Apps/clock, separate Explorer taskbar, no startup placeholder or unwanted frame. |
| Coexistence Glass | `coexistence/acceptance-results/coexistence-preset-glass-20261220-000507-842.png` | Pass: rounded charcoal panel, readable controls and wallpaper outside its inset corners. |
| Coexistence Retro | `coexistence/acceptance-results/coexistence-preset-retro-20261220-000511-547.png` | Pass: square light-gray panel, classic border and readable controls above Explorer. |
| Replacement Glass | `replacement/acceptance-results/replacement-run-preset-glass-20261220-001432-848.png` | Pass: rounded bottom panel and readable controls; Explorer's taskbar is absent. |
| Replacement Retro | `replacement/acceptance-results/replacement-run-preset-retro-20261220-001436-402.png` | Pass: square gray bottom panel, intended border and readable controls; Explorer's taskbar is absent. |

This separate 5/5 review preserves all five raw Inconclusive rows. Still images do not establish animation, mixed-DPI displays or physical graphics behavior. Notification failures and the unexecuted Shift/session-ending stages remain software acceptance work.

## r28 repeat

All five images below were directly inspected from [native run 50565493070](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50565493070), artifact `vm-evidence-50565493070-1-SzaVerify01`. Paths remain relative to `guest-evidence/Standard`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence/acceptance-results/coexistence-coexistence-20261220-015059-787.png` | Pass: Apps and clock loaded, Explorer's taskbar remains separate, no startup placeholder or unwanted frame. |
| Coexistence Glass | `coexistence/acceptance-results/coexistence-preset-glass-20261220-015139-088.png` | Pass: rounded charcoal panel with readable controls and wallpaper outside the inset corners. |
| Coexistence Retro | `coexistence/acceptance-results/coexistence-preset-retro-20261220-015142-781.png` | Pass: square gray panel and readable classic controls above Explorer's taskbar. |
| Replacement Glass | `replacement/acceptance-results/replacement-run-preset-glass-20261220-020008-699.png` | Pass: rounded charcoal bottom panel, readable controls and no Explorer taskbar. |
| Replacement Retro | `replacement/acceptance-results/replacement-run-preset-retro-20261220-020012-207.png` | Pass: square gray bottom panel, readable classic controls and no Explorer taskbar. |

The separate review is again **5/5 Pass**; the five raw Inconclusive observations are preserved. The notification-centre picture `replacement/acceptance-results/replacement-run-native-notification-centre-20261220-015815-316.png` also visibly contains the probe title and exact marker `7c9480806a7046bbbfddb419ae6cb611` in the real centre while the independent producer reports `explorerRunning: False`. Its preceding raised-toast picture has no Windows banner visible in that frame; this is a single-frame observation, not proof that Windows never displayed a banner. Native history and AUMID activation have separate passing automation receipts. CPU and Shift/session-ending failures remain in the native ledger.
