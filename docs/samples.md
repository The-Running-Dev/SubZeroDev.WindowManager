# Sample looks

Two presets ship with the app to show how far a theme can move the same desktop. Both use the layout `subzerodev.sample`: one bottom panel with the launcher at the start, the window list in the centre and the clock at the end. Switching between them restyles the panel in place. No plugin restarts and no plugin setting changes.

To switch, pick the preset in **Settings → Appearance**, or set `activePreset` in `settings.json`.

| | `subzerodev.sample-glass` | `subzerodev.sample-retro` |
| --- | --- | --- |
| Panel shape | Floating rounded pill, inset from the screen edge | Square, edge to edge, bevelled |
| Backdrop | Acrylic | None (opaque) |
| Font | Segoe UI Variable Display | Tahoma |
| Accent | `#5CE1E6` cyan | `#000080` navy |
| Button states | Eased fades (80–400 ms) | Instant, with a pushed-in bevel |
| Icons | `subzerodev.sample-glass`: smooth outline | `subzerodev.sample-retro`: pixel art |

Each preset is four files, and a theme author can copy them as a starting point:

- `content/themes/<id>/`: `theme.json` (tokens, backdrop) and `Panel.xaml` (styles)
- `content/palettes/<id>.json`: the colours that override the theme's tokens
- `content/assetpacks/<id>/`: `assetpack.json` and the icon images
- `content/presets/<id>.json`: ties layout, theme, palette and asset pack together

An inset panel template can name its outer `Border` `PART_Surface`. The host uses that border's bounds and uniform corner radius to clip the native panel window, including its backdrop and hit testing. Bounds are converted from DIPs using the window's current rasterization scale. Omitting the part keeps the complete rectangular surface; switching to such a theme clears the previous clip. Non-uniform corner radii use rectangular clipping to the border's bounds.

## Screenshots

These unmodified r18 replacement-mode screenshots use the same layout and open window on the same 1024 × 768 guest. They come from [native run 50505522737](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/runs/50505522737), app `0.1.0-ci.101`. See the [five-check visual review](acceptance/VISUAL-REVIEW-2026-12-19.md) for provenance, findings and remaining hardware coverage.

### Glass

![Glass preset on the r18 replacement desktop](images/sample-glass.png)

Source: `replacement-run-preset-glass-20261219-155014-506.png`.

### Retro

![Retro preset on the r18 replacement desktop](images/sample-retro.png)

Source: `replacement-run-preset-retro-20261219-155017-964.png`.
