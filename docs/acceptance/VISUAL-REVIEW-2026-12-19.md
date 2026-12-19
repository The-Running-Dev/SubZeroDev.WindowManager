# VM visual review and physical-device coverage

## Evidence inspected

All five remaining appearance observations from [native r17 run 50497291239](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50497291239) were inspected directly. Evidence is the unmodified PNGs under `guest-evidence/Standard/restored/acceptance-results` in artifact `vm-evidence-50497291239-1-SzaVerify01`, guest run `c41760903a9c4366a798e55d5331b407`. The guest used Windows 26300.9457 and one 1024 × 768 virtual display. The reference is [samples.md](../samples.md).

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

Verification: the real-host `Sample_surface_has_no_native_frame_and_glass_shape_is_cleared_on_retro_reload` entry point passes on a 125% display, checking the native style, window/client dimensions, rounded inset, excluded corner, included centre, 2-pixel shrink/expansion, and glass → retro → glass reload. It uses an overlay layout to resize the real HWND without sending desktop input. The acceptance entry-point checks pass under Windows PowerShell 5.1 and PowerShell 7. Restoring the frame-style defect fails the native assertion (`Expected: 0; Actual: 4194304`); restoring the old capture order fails its entry-point regression. Fresh VM pictures are required to qualify the repaired rendering.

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
