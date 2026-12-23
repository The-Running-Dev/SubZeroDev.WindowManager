# VM visual review and physical-device coverage

## Corrected r24 run 50544253786

All five static appearance pictures from [this failed native run](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50544253786) were inspected directly. They pass static review. Original PNGs and raw Inconclusive CSV rows remain unchanged in artifact `vm-evidence-50544253786-1-SzaVerify01`, guest archive `ba0f3516baf64ecaadf23d27ed9d15e9.zip`.

| Check | Screenshot | Direct result |
| --- | --- | --- |
| Coexistence panel | `coexistence-coexistence-20261219-221043-517.png` | Pass: loaded Apps/clock panel above Explorer's taskbar, no unwanted native frame. |
| Coexistence glass | `coexistence-preset-glass-20261219-221123-129.png` | Pass: legible rounded pill; wallpaper visible outside inset and corners. |
| Coexistence retro | `coexistence-preset-retro-20261219-221126-867.png` | Pass: opaque gray rectangular panel, navy launcher, intended bevels and legible text. |
| Replacement glass | `replacement-run-preset-glass-20261219-222231-021.png` | Pass: clean rounded panel over unframed wallpaper; Explorer taskbar absent. |
| Replacement retro | `replacement-run-preset-retro-20261219-222234-533.png` | Pass: opaque beveled panel over unframed wallpaper; Explorer taskbar absent. |

This separate review does not qualify the run's notification, jump-list, HWND-reuse or Shift failures, animation, or physical displays.

## r24 follow-up

[Native r24 run 50541214509](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50541214509) stopped after coexistence because the shared runner relocates each hook without its sibling `summary.ps1`. The missing helper was a harness failure; the raw coexistence CSV contains 19 Pass, 4 Inconclusive, 5 Skipped and no Fail. It does not contain replacement or fresh-sign-in evidence. The helper is now staged inside the installed scenario suite, and the relocated entry point is exercised in PowerShell 5.1 and 7.

Direct inspection of the three coexistence appearance images in artifact `vm-evidence-50541214509-1-SzaVerify01` confirmed the loaded default panel, rounded glass pill and square beveled retro panel. Their filenames are `coexistence-coexistence-20261219-213826-337.png`, `coexistence-preset-glass-20261219-213905-477.png` and `coexistence-preset-retro-20261219-213909-226.png`.

The fourth image, `coexistence-explorer-restart-20261219-213921-546.png`, exposed a separate product failure: Explorer's taskbar returned, but the live host panel was absent. An initially refused appbar registration had left the panel in overlay mode; the `TaskbarCreated` handler skipped panels without an existing reservation. The r25 product retries registration for every reserve panel, including this state, and the native Explorer-restart probe now checks panel visibility and overlap. Its native qualification is pending. No replacement images were produced by this failed run, so it cannot establish a five-picture pass.

## r23 follow-up

[Native r23 run 50534449217](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50534449217) completed with five failed replacement-mode observations. Disabled contributions prevented the initial-view readiness receipt, the lifetime observer was not explicitly enabled, and a notification broker error obscured the account switch's off state. The independent notification producer also read history before sending; it never reached its marker within the fixture deadline. These remain software failures pending the corrected candidate's native run. Earlier aggregate failure prevented the fresh-sign-in stages; final adjudication now occurs after those independent stages.

All five r23 static images were directly inspected under `guest-evidence/Standard/restored/acceptance-results` in artifact `vm-evidence-50534449217-1-SzaVerify01` (inner ZIP SHA-256 `eae9bac50070efa3d6e2979f2c3479e5d265057319085eea89d339f4d1e3b41f`):

| Check | Screenshot | Direct visual result |
| --- | --- | --- |
| Coexistence | `coexistence-coexistence-20261219-203129-297.png` | Pass: loaded Apps/clock, separate Explorer taskbar, no placeholder or native frame. |
| Coexistence glass | `coexistence-preset-glass-20261219-203208-743.png` | Pass: inset rounded pill, legible controls, wallpaper visible outside the corners. |
| Coexistence retro | `coexistence-preset-retro-20261219-203212-445.png` | Pass: opaque square gray panel, navy icon and intended bevels above Explorer. |
| Replacement glass | `replacement-run-preset-glass-20261219-204343-376.png` | Pass: bottom inset pill and edge-to-edge wallpaper without the Explorer taskbar or unwanted native frame. |
| Replacement retro | `replacement-run-preset-retro-20261219-204347-164.png` | Pass: square opaque panel, intended bevels, legible controls and unframed wallpaper. |

This separate 5/5 static review preserves the raw Inconclusive observations. It does not qualify animation, physical displays, or the software failures above.

## Evidence inspected

All five remaining appearance observations were inspected directly in r17, corrected, and inspected again in [native r18 run 50505522737](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50505522737). **The five fresh r18 static visual checks pass.** The reference and unmodified replacement-mode sample pair are in [samples.md](../samples.md).

## r17 findings before correction

The original [native r17 run 50497291239](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50497291239) retains the before evidence: unmodified PNGs under `guest-evidence/Standard/restored/acceptance-results` in artifact `vm-evidence-50497291239-1-SzaVerify01`, guest run `c41760903a9c4366a798e55d5331b407`. The guest used Windows 26300.9457 and one 1024 × 768 virtual display.

| Check | r17 screenshot | Finding |
| --- | --- | --- |
| Coexistence panel | `coexistence-coexistence-20261219-142037-124.png` | Explorer's taskbar and the host panel both appear, but the panel still shows plugin-ID placeholders. Capture preceded the clock/launcher Running log entries by 161/283 ms. This picture cannot qualify completed startup. |
| Coexistence glass | `coexistence-preset-glass-20261219-142148-542.png` | Apps, clock and window list are legible, with cyan icon and rounded inner border. A native white rectangular frame and window-wide backdrop outside the rounded inset violate the floating-pill appearance. |
| Coexistence retro | `coexistence-preset-retro-20261219-142152-020.png` | Gray opaque surface, square bevels, navy pixel icon and black text match the retro sample. The native white outer frame is unwanted. |
| Replacement glass | `replacement-run-preset-glass-20261219-142725-389.png` | Same glass frame/backdrop defects; Explorer is absent and the panel is at the screen bottom. The wallpaper also has a native white frame. |
| Replacement retro | `replacement-run-preset-retro-20261219-142728-824.png` | The retro contents match the sample, but the outer panel and wallpaper frames are unwanted. |

These are product/capture defects, not requests for Ben to judge the same five pictures. Still frames establish static appearance only: animation timing and changing acrylic compositing need temporal evidence.

## Corrections

The non-resizable WinUI presenter can restore `WS_DLGFRAME` when showing or updating a window. Panel, wallpaper and popup surfaces now remove native caption/frame styles and retain that rule across style changes. The native style-change callback runs the underlying procedure first, then removes the frame bits from the final proposed style.

Glass names its template border `PART_Surface`. The host clips that panel's native window to the border's DPI-scaled inset and uniform corner radius, so the window-wide backdrop and native hit testing end at the pill. App-bar reservation remains unchanged. Themes without the optional part, including retro, keep the full rectangular window; reloading retro clears the glass region. Region handles transfer to Windows only on successful `SetWindowRgn` and are otherwise deleted. Unchanged geometry does not allocate another region.

The coexistence picture is taken after the existing stability wait, rather than before workers finish startup. This check continues to request visual assessment; it does not manufacture an automated appearance Pass from elapsed time.

Clipping also clears when an auto-hide strip or other small layout cannot fit the template's inset, then returns on expansion. A 2-pixel panel with a stale region starting 5 pixels below its origin was reproduced by the native regression before this correction.

Verification: the real-host `Sample_surface_has_no_native_frame_and_glass_shape_is_cleared_on_retro_reload` entry point passes on a 125% display, checking the native style, window/client dimensions, rounded inset, excluded corner, included centre, 2-pixel shrink/expansion, and glass → retro → glass reload. It uses an overlay layout to resize the real HWND without sending desktop input. The acceptance entry-point checks pass under Windows PowerShell 5.1 and PowerShell 7. Restoring the frame-style defect fails the native assertion (`Expected: 0; Actual: 4194304`); restoring the old capture order fails its entry-point regression.

## r18 qualification after correction

The protected-main workflow started the fixture, exercised coexistence, signed into the replacement shell, and restored Explorer. All three stages passed. Scenario times were 19 December 2026 15:35:00.9446077–15:54:06.0018809 UTC. The guest was `SzaVerify01`, run `66156c962d4d4f229817fed7c1b5c7b7`, Windows 11 Pro 26300.9457, Windows PowerShell 5.1, one 1024 × 768 virtual display.

Evidence is [artifact `vm-evidence-50505522737-1-SzaVerify01`](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50505522737/artifacts/17317387324), SHA-256 `2020cb771a1a889e7b91dd2bb80da7431cebfb6a117f33c175a5bf7933d1a929`. The following unmodified pictures are under `guest-evidence/Standard/restored/acceptance-results`:

| Check | r18 screenshot | Direct visual result |
| --- | --- | --- |
| Coexistence panel | `coexistence-coexistence-20261219-154331-672.png` | **Pass.** Apps and clock have loaded; Explorer's taskbar and host panel are both visible. No plugin-ID placeholders or unwanted native white frame. |
| Coexistence glass | `coexistence-preset-glass-20261219-154411-517.png` | **Pass.** Rounded inset pill, cyan launcher, legible controls and clock. Wallpaper remains visible outside the pill and corners; no rectangular backdrop/frame surrounds it. |
| Coexistence retro | `coexistence-preset-retro-20261219-154414-968.png` | **Pass.** Opaque gray square panel, navy pixel icon, legible black text and intended bevels. Explorer's taskbar remains below it. The intended thin top bevel is not the former native outer frame. |
| Replacement glass | `replacement-run-preset-glass-20261219-155014-506.png` | **Pass.** Explorer is absent, wallpaper reaches the screen edges, and the bottom glass pill has clean inset rounded edges. Controls are loaded and legible. |
| Replacement retro | `replacement-run-preset-retro-20261219-155017-964.png` | **Pass.** Explorer is absent, wallpaper has no native white frame, and the opaque square panel has the intended bevels and legible controls. |

The native observations remain **55 Pass, 0 Fail, 5 Inconclusive, 8 Skipped**. The five Inconclusive rows request screenshot review; the independent static review above adds **5/5 Pass** without changing the raw CSV or claiming 60 automated passes. The eight skips cover coexistence hover and desktop panel (replacement covers them), desktop-icons listing in both modes, exclusive fullscreen in both modes, real jump-list sources, and disabled-switcher fallback. These are not visual failures, but omitted paths remain unqualified.

Fresh r18 native observations also pass live hover open/repaint/close, 20/20 Win+X mouse selections with focus, 10/10 Alt+Tab commits with the menu bar closed, 5/5 Esc cancels, all three live overlay pictures and a source repaint, and the taskbar transport sequence with both progress values and both overlay descriptions visible in paired screenshots/UIA trees. Both Explorer and host probes completed 12 native calls without failure or deadline expiry.

The repository's sample copies match the original replacement PNGs byte for byte: glass SHA-256 `11d01db9c59959b951293cda6262b62797dfaf66a90a8f905cfb1f11aaa391c8`; retro SHA-256 `09c043dce2342b7a3ec64d4e51f4a2a1518a7e23f756fde23f93230986172492`.

The final host log has four `WindowGone` warnings during fixture teardown. It has no heartbeat timeout/scheduler warning, DWM thumbnail refusal, or undecoded taskbar warning. This is a result for this run, not proof that all timing or graphics-driver issues are eliminated. Static screenshots do not prove animation smoothness or changing acrylic compositing.

The immutable [r18 bundle](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/releases/tag/acceptance-vm-2026-12-19-r18) has SHA-256 `f35496a4e2f5ff235d4d82d97ec344c999bb6e410cfdcc270f521ad8132877e6`. Its app is `0.1.0-ci.101`, source head `9727020fc21db5506ad55375226e45e3b02c2626`, packaged CI merge `45797dc4e5c2cffa7d143808223db0827d96fc75`; the caller pins installer/provenance commit `14ade1ceb1b66db7532543a32e7b7e5d75c83e4e`. The bundle predates this final qualification write-up; the repository contains the latest review and sample images.

All seven checks passed on `14ade1c`: 495 Core tests passed, 161 desktop tests passed, 11 skipped, no failures; the native surface regression passed. The earlier source-head CI run `50504430024` failed an older plugin diagnostic test, although the new surface regression passed there too. Its full assertion was:

```text
PluginTests.S2_5_and_S2_6_invalid_views_and_stale_patches_leave_the_shown_view
Assert.Equal() Failure: Collections differ at index 0
Expected: "ok"
Actual:   ""
PluginTests.cs:75
```

That test passed in the full suite on `14ade1c` without a product-code change for the diagnostic race. The failed attempt remains part of the CI record.

## What actually requires the intended hardware

| Hardware | Exact remaining check | Why this VM is insufficient |
| --- | --- | --- |
| Wi-Fi and Bluetooth adapters (S27.4) | From the unpackaged host, read state, toggle each supported radio/airplane control, read back the physical state, restore the original state. | No physical radios are presented to this fixture. A disabled/absent device is not a toggle pass. |
| Each external monitor with DDC/CI (S27.4) | Read brightness, change it, verify both hardware readback and visible brightness, restore the original value. Record unsupported models individually. | The Hyper-V virtual display is not Ben's DDC/CI monitor. |
| Built-in display, if present (S27.4) | Exercise the built-in-panel brightness path and restore it. | An external-only desktop cannot qualify this path; mark it not applicable on that machine. |
| Actual second monitor and mixed scaling (S12.1/S12.2, thumbnail placement) | Unplug/replug a real display, change 100%/150% scale, move panels and previews between differently scaled displays, check bounds and restoration. | This run has one 1024 × 768 virtual display. Simulated monitor tests do not exercise physical enumeration/driver changes. |
| Intended graphics driver and fullscreen workload (S12.3) | Use an actual fullscreen game/presentation, verify panel yielding/restoration and thumbnails across mode changes. | A borderless fixture is not exclusive fullscreen. Actual target-driver behaviour remains unqualified. |
| Actual audio/network endpoints and battery, if present (S22) | Confirm volume/mute changes reach the chosen output, adapter status follows physical connectivity, and battery/AC state follows unplug/replug. | Virtual endpoints validate only their own behaviour. A desktop without a battery should hide the item; battery charging needs a battery-equipped device. |

If native sleep/resume or a week of daily use is used for final acceptance, those must also be recorded on the intended machine. They are separate from the five screenshot checks; VM orchestration does not establish physical power behaviour or sustained daily-use reliability.

## Remaining software checks that do not require Ben's hardware

Notifications with Explorer absent and retained identity/AUMID activation (S24.1/S24.9), a disposable desktop-icons layout for right-click/rename/Recycle Bin restoration (S30), known real jump-list source apps (S29.4), disabled-switcher fallback (S31), other-desktop cloaking (S26.9), and destructive recovery/Shift-escape scenarios can be exercised in a disposable VM with the appropriate fixtures. They are coverage gaps, not physical-device blockers. Idle/reference performance also needs an idle controlled measurement, not a loaded build run.

r17 already proves live hover and Alt+Tab repainting, four visible native progress/overlay labels, repeated Win+X pointer selection, menu-mask/commit/cancel behaviour, replacement Show Desktop checks and normal Explorer restoration. Those results do not qualify omitted desktop icons, every recovery route, mixed DPI or physical devices. See [R16-RESULTS-2026-12-19.md](R16-RESULTS-2026-12-19.md) for the earlier investigation and the native run artifact for individual observations.

## r21 static recheck

Directly inspected all five unmodified PNGs from [native r21 run 50527657978](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50527657978), artifact `vm-evidence-50527657978-1-SzaVerify01`, SHA-256 `a088452eee727613b774f742549a349f093204330b469b96bc396a94ea74af5e`. Paths below are relative to `guest-evidence/Standard/restored/acceptance-results`.

| Check | Screenshot | Direct visual result |
| --- | --- | --- |
| Coexistence | `coexistence-coexistence-20261219-192534-651.png` | Pass: loaded Apps/clock, panel above Explorer's taskbar, no placeholders or native frame. |
| Coexistence glass | `coexistence-preset-glass-20261219-192614-327.png` | Pass: rounded inset pill, clean corners, legible cyan launcher/window item/clock; wallpaper outside the pill. |
| Coexistence retro | `coexistence-preset-retro-20261219-192618-220.png` | Pass: opaque square gray panel, intended bevels, navy launcher, legible text; Explorer's taskbar remains below. |
| Replacement glass | `replacement-run-preset-glass-20261219-193307-981.png` | Pass: clean bottom pill and edge-to-edge wallpaper, loaded controls; Explorer absent. |
| Replacement retro | `replacement-run-preset-retro-20261219-193311-469.png` | Pass: clean square bottom panel with intended bevels, loaded controls and no wallpaper frame; Explorer absent. |

This adds five static visual passes without altering the raw six Inconclusive observations. The sixth concerns the host-log time range, not appearance. The same run has seven software/fixture failures; these visual passes do not qualify those failed checks. Native r23 requalification is pending.
