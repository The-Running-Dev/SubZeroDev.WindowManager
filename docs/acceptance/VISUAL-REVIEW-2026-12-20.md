# Static visual review — r26 through r45

## r45 Full — direct appearance review

All five original PNGs were directly inspected from successful [Full run 50745693862](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50745693862), artifact `vm-evidence-50745693862-1-SzaVerify01`. The retained host ZIP has SHA-256 `b3a6bc0a6af04f887b25a48503a403e22171ef18d366a1f8023152f77b2c8dd4`. These cumulative copies are relative to `guest-evidence/Standard/power-final/acceptance-results`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence-coexistence-20261221-070207-642.png` | Pass: Apps and clock loaded on a straight dark panel, separate Explorer taskbar; no unfinished startup placeholder. |
| Coexistence Glass | `coexistence-preset-glass-20261221-070247-071.png` | Pass: rounded charcoal panel with readable controls and wallpaper outside its inset corners above Explorer. |
| Coexistence Retro | `coexistence-preset-retro-20261221-070250-748.png` | Pass: square gray panel, readable Apps/clock and classic beveled controls above Explorer. |
| Replacement Glass | `replacement-run-preset-glass-20261221-071214-349.png` | Pass: one rounded charcoal panel with readable Apps/clock and wallpaper outside its corners; Explorer's taskbar is absent. |
| Replacement Retro | `replacement-run-preset-retro-20261221-071217-957.png` | Pass: one square gray panel with readable classic controls; Explorer's taskbar is absent. |

Separate appearance result: **5/5 Pass**. The five raw Inconclusive appearance rows remain unchanged. The sixth Inconclusive row is an unknown taskbar diagnostic, separately assessed in the [native ledger](NATIVE-VM-2026-12-20.md#r45-full-qualification--21-december). Still images do not establish animation, physical mixed-DPI displays or intended-GPU behavior; live hover and Alt+Tab repaint checks have separate passing native evidence.

## r41 retry — direct appearance review

Directly inspected all five images from [retry 50701842087](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50701842087), archive SHA-256 `e78ef55fd5158b7380e279b5a41cbf2923afd273a86281e7879e00ae1a41e4c7`. Paths are relative to `guest-evidence/Standard`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence/acceptance-results/coexistence-coexistence-20261221-005115-232.png` | Pass: readable Apps and clock with a separate Explorer taskbar. |
| Coexistence Glass | `coexistence/acceptance-results/coexistence-preset-glass-20261221-005154-442.png` | Pass: readable rounded charcoal panel. |
| Coexistence Retro | `coexistence/acceptance-results/coexistence-preset-retro-20261221-005158-125.png` | Pass: readable gray beveled controls. |
| Replacement Glass | `replacement/acceptance-results/replacement-run-preset-glass-20261221-010045-772.png` | Pass: one rounded WindowManager panel, no Explorer taskbar. |
| Replacement Retro | `replacement/acceptance-results/replacement-run-preset-retro-20261221-010049-343.png` | Pass: one gray classic panel, no Explorer taskbar. |

Separate appearance result: **5/5 Pass**. The five raw Inconclusive rows are unchanged. This failed run did not qualify fresh held-Shift sign-in or the later power stages.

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

## Corrective r28 repeat

All five pictures were directly inspected from [run 50572321654](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50572321654), artifact `vm-evidence-50572321654-1-SzaVerify01`. Archive SHA-256 is `b180c331e07cc749117e0b6ec076f65a3b721bc2ac5d24430b80dea73c81d326`. These copies are relative to `guest-evidence/Standard/power-lock/acceptance-results`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence-coexistence-20261220-030651-645.png` | Pass: Apps and clock loaded, separate Explorer taskbar, no startup placeholder or unwanted frame. |
| Coexistence Glass | `coexistence-preset-glass-20261220-030731-114.png` | Pass: inset rounded charcoal panel with readable controls and wallpaper outside its corners. |
| Coexistence Retro | `coexistence-preset-retro-20261220-030734-824.png` | Pass: square gray panel, readable classic controls above Explorer's taskbar. |
| Replacement Glass | `replacement-run-preset-glass-20261220-031727-647.png` | Pass: rounded charcoal bottom panel with readable controls and no Explorer taskbar. |
| Replacement Retro | `replacement-run-preset-retro-20261220-031731-164.png` | Pass: square gray bottom panel with readable classic controls and no Explorer taskbar. |

Separate appearance review: **5/5 Pass**. The five raw Inconclusive appearance rows remain unchanged. The sixth Inconclusive row is the heartbeat scheduler warning and is not cleared by this visual review. The visible notification marker in this run led to the stale-popup probe correction recorded in the native ledger; a picture does not establish activation.

## r29 repeat

All five pictures were directly inspected from [run 50581680016](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50581680016), artifact `vm-evidence-50581680016-1-SzaVerify01`. Archive SHA-256 is `51aacc7a48b4bfb25f7c37a3c9a5984d7bd485e5301b06fdbc5d17f1855b6c87`. Paths are relative to `guest-evidence/Standard/replacement/acceptance-results`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence-coexistence-20261220-045421-870.png` | Pass: readable Apps and clock, separate Explorer taskbar, no startup placeholder or unwanted frame. |
| Coexistence Glass | `coexistence-preset-glass-20261220-045504-541.png` | Pass: readable controls on a rounded charcoal panel with wallpaper visible outside its corners. |
| Coexistence Retro | `coexistence-preset-retro-20261220-045508-254.png` | Pass: square gray panel with readable classic controls above Explorer's taskbar. |
| Replacement Glass | `replacement-run-preset-glass-20261220-050455-527.png` | Pass: rounded charcoal bottom panel, readable controls and no Explorer taskbar. |
| Replacement Retro | `replacement-run-preset-retro-20261220-050459-074.png` | Pass: square gray bottom panel, readable classic controls and no Explorer taskbar. |

Separate appearance review: **5/5 Pass**. Raw CSV observations remain unchanged. Still images do not qualify animation, physical displays, notification CPU, exact HWND reuse or the stages that did not run.

## r30 repeat

All five pictures were directly inspected from [run 50589628804](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50589628804). Retained archive `52953b2889214ec3be7e1884b5415300.zip` has SHA-256 `3914cd3b05871a84c6c52ce77167ebbcce38ea0b4c075f7114591560dedec99c`. Paths are relative to `guest-evidence/Standard/replacement/acceptance-results`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence-coexistence-20261220-062820-998.png` | Pass: Apps and clock loaded, separate Explorer taskbar, no startup placeholders or unwanted frame. |
| Coexistence Glass | `coexistence-preset-glass-20261220-062900-465.png` | Pass: readable Apps/clock, rounded charcoal panel and wallpaper outside its inset corners. |
| Coexistence Retro | `coexistence-preset-retro-20261220-062904-148.png` | Pass: square gray panel and readable classic controls above Explorer's separate taskbar. |
| Replacement Glass | `replacement-run-preset-glass-20261220-063654-393.png` | Pass: rounded charcoal bottom panel, readable Apps/clock and no Explorer taskbar. |
| Replacement Retro | `replacement-run-preset-retro-20261220-063657-891.png` | Pass: square gray bottom panel, readable classic controls and no Explorer taskbar. |

Separate appearance review: **5/5 Pass**. The five original Inconclusive observations remain unchanged. Still images do not establish animation, mixed-DPI or physical GPU behavior. Tray, CPU and Shift failures remain software acceptance work.

## r37 repeat

All five pictures were directly inspected from [Full run 50651546303](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50651546303). The original archive is 867,954,877 bytes with SHA-256 `f44b9613616ce31ff15c1c01433d2d7afbd828c7950bf4159955b9c80e343c4b`; its local copy matches Beast. Paths below are relative to `guest-evidence/Standard/signin-budget/acceptance-results`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence-coexistence-20261220-165349-011.png` | Pass: Apps and clock loaded above Explorer's separate taskbar, no startup placeholder. |
| Coexistence Glass | `coexistence-preset-glass-20261220-165428-595.png` | Pass: rounded charcoal panel with readable controls and wallpaper outside the inset corners. |
| Coexistence Retro | `coexistence-preset-retro-20261220-165432-086.png` | Pass: square gray panel with readable classic controls above Explorer's taskbar. |
| Replacement Glass | `replacement-run-preset-glass-20261220-170312-000.png` | Pass: rounded charcoal bottom panel, readable Apps/clock and no Explorer taskbar. |
| Replacement Retro | `replacement-run-preset-retro-20261220-170315-574.png` | Pass: square gray bottom panel, readable classic controls and no Explorer taskbar. |

Separate appearance review: **5/5 Pass**. The raw CSV remains unchanged. This review does not clear the shell warning, notification activation or recovery-dialog failures recorded in the native ledger. Still images do not qualify animation, physical displays or exclusive-fullscreen GPU behavior.

## r38 repeat

All five pictures were directly inspected from [run 50661899330](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50661899330). The retained 808,868,062-byte archive has SHA-256 `060c81782aff5a9ff8e4fb532ad5041861486581887776acb66122be1ee7063e`. Paths below are relative to `guest-evidence/Standard/signin-budget/acceptance-results`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence-coexistence-20261220-183344-947.png` | Pass: readable Apps and clock above Explorer's separate taskbar; no loading placeholders. |
| Coexistence Glass | `coexistence-preset-glass-20261220-183427-808.png` | Pass: rounded charcoal panel with readable controls and wallpaper outside the inset corners. |
| Coexistence Retro | `coexistence-preset-retro-20261220-183431-486.png` | Pass: square gray classic controls above Explorer's separate taskbar. |
| Replacement Glass | `replacement-run-preset-glass-20261220-184258-306.png` | Pass: rounded charcoal bottom panel, readable controls and no Explorer taskbar. |
| Replacement Retro | `replacement-run-preset-retro-20261220-184301-864.png` | Pass: square gray bottom panel, readable classic controls and no Explorer taskbar. |

Separate appearance review: **5/5 Pass**. The five raw Inconclusive appearance observations remain unchanged. This review does not clear the three software failures or qualify the later stages that did not execute; see the native ledger. Still images do not establish animation or physical GPU/display behavior.

## r39 repeat

All five pictures were directly inspected from [Full run 50675708410](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50675708410). The retained 843,057,121-byte archive has SHA-256 `9555feeae6b0cdddcda3096c82e18adfc9fefa9bb7bc0bfa79981035424cdb4a`. Paths below are relative to `guest-evidence/Standard/signin-budget/acceptance-results`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence-coexistence-20261220-204056-479.png` | Pass: readable Apps and clock above Explorer's separate taskbar; no loading placeholders. |
| Coexistence Glass | `coexistence-preset-glass-20261220-204136-341.png` | Pass: rounded charcoal panel with readable controls and wallpaper outside the inset corners. |
| Coexistence Retro | `coexistence-preset-retro-20261220-204140-058.png` | Pass: square gray classic controls above Explorer's separate taskbar. |
| Replacement Glass | `replacement-run-preset-glass-20261220-205027-611.png` | Pass: rounded charcoal bottom panel, readable controls and no Explorer taskbar. |
| Replacement Retro | `replacement-run-preset-retro-20261220-205031-210.png` | Pass: square gray bottom panel, readable classic controls and no Explorer taskbar. |

Separate appearance review: **5/5 Pass**. Raw CSV observations remain unchanged. This does not clear the fresh sign-in recovery failure or qualify later stages that did not execute, animation, or physical GPU/display behavior.

## r40 repeat

All five pictures were directly inspected from [Full run 50684954832](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50684954832). The retained 981,072,925-byte archive has SHA-256 `66075dc63a6d7f416f601afc580ce406828ec494e66af2db478570d725f94d32`. Paths are relative to `guest-evidence/Standard`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence/acceptance-results/coexistence-coexistence-20261220-221017-755.png` | Pass: readable Apps and clock above Explorer's separate taskbar; no loading placeholders. |
| Coexistence Glass | `coexistence/acceptance-results/coexistence-preset-glass-20261220-221057-075.png` | Pass: rounded charcoal panel with readable controls and wallpaper outside the inset corners. |
| Coexistence Retro | `coexistence/acceptance-results/coexistence-preset-retro-20261220-221100-770.png` | Pass: square gray classic controls above Explorer's separate taskbar. |
| Replacement Glass | `replacement/acceptance-results/replacement-run-preset-glass-20261220-221948-947.png` | Pass: rounded charcoal bottom panel, readable controls and no Explorer taskbar. |
| Replacement Retro | `replacement/acceptance-results/replacement-run-preset-retro-20261220-221952-461.png` | Pass: square gray bottom panel, readable classic controls and no Explorer taskbar. |

Separate appearance review: **5/5 Pass**. The five raw Inconclusive rows remain unchanged. This does not clear the tray failure or the failed held-Shift sign-in, nor qualify the unexecuted stages or the r41 candidate. Still images do not establish animation or physical GPU/display behavior.

## r41 first Full run

All five pictures were directly inspected from [Full run 50694929718](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50694929718). The retained 962,626,270-byte archive has SHA-256 `e9ce04854f2b69c94101df12453dd234906a189a5027a5b1f38e44cbbc753369`. Paths are relative to `guest-evidence/Standard`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence | `coexistence/acceptance-results/coexistence-coexistence-20261220-234534-925.png` | Pass: readable Apps and clock above Explorer's separate taskbar; no loading placeholders. |
| Coexistence Glass | `coexistence/acceptance-results/coexistence-preset-glass-20261220-234614-267.png` | Pass: rounded charcoal panel with readable controls and wallpaper outside the inset corners. |
| Coexistence Retro | `coexistence/acceptance-results/coexistence-preset-retro-20261220-234617-960.png` | Pass: square gray classic controls above Explorer's separate taskbar. |
| Replacement Glass | `replacement/acceptance-results/replacement-run-preset-glass-20261220-235504-907.png` | Pass: rounded charcoal bottom panel, readable controls and no Explorer taskbar. |
| Replacement Retro | `replacement/acceptance-results/replacement-run-preset-retro-20261220-235508-475.png` | Pass: square gray bottom panel, readable classic controls and no Explorer taskbar. |

Separate appearance review: **5/5 Pass**. Raw CSV observations remain unchanged. The input-worker fixture failure prevented fresh held-Shift and subsequent stages from executing; this review does not qualify those stages, animation or physical GPU/display behavior.
