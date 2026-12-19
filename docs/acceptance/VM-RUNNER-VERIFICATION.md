# VM installer and manual runner verification

## r17 verification — 2026-12-19

The current candidate is `WindowManager-VM-acceptance-2026-12-19-r17.zip`,
assembled from successful [release run 50496284451](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50496284451)
(`release-0.1.0-ci.99`, source head `c9d96aeec10e270c7c29991a513f5ae8b9b9f0c1`).
CI compiled the corrected native taskbar probe and exercised its usage-only exit.
[bootstrap-build.json](bootstrap-build.json) records the bundle and inner app
hashes, CI build commit and source head. The r16 release remains unchanged.

`tools/tests/Test-AcceptanceScripts.ps1` passed with the real r17 bundle on
Windows PowerShell **5.1.26100.10068** and PowerShell **7.7.0**, including
drive-root extraction, repeat IEX installation, corrupt-download rejection,
preservation of unrelated folders, modified-file rejection, registration guards
and real evidence ZIP collection. Launches and registration were mocked.
`tools/tests/Test-AutomationAcceptance.ps1` also passed in both shells with
this bundle: actual staging, overwrite/corruption refusal, all three guest-hook
phases, missing/failed observations and inconclusive summaries. The pinned
shared runner accepted the staged scenario with `-ValidateOnly`.

All **495 Core tests** passed locally. The scripted acceptance entry-point
tests passed in both shells, including delayed hover paint, stale preview
rejection, taskbar GUI selection, badge evidence and Alt release after an error.
The native r16 findings and their corrections are documented in
[R16-RESULTS-2026-12-19.md](R16-RESULTS-2026-12-19.md). The new paint and badge
checks still require an r17 VM run; local mocks do not establish native acceptance.

## r16 verification — 2026-12-19

The r16 candidate was `WindowManager-VM-acceptance-2026-12-19-r16.zip`,
assembled from successful [release run 50484558039](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/actions/runs/50484558039)
(`release-0.1.0-ci.95`). [bootstrap-build.json](bootstrap-build.json) records
the bundle and inner application hashes, the CI merge commit and source head.

`tools/tests/Test-AcceptanceScripts.ps1` passed with this real bundle on
Windows PowerShell **5.1.26100.10068** and PowerShell **7.7.0**. Both exercised
drive-root extraction, repeat IEX installation, corrupt-download rejection,
preservation of unrelated folders, detection of modified installed files,
status/CSV collection, snapshot guards and evidence ZIP contents. Process
launches and shell registration were mocked. The Windows PowerShell run also
reproduced the original drive-root error with the old call restored in memory.
`tools/tests/Test-AcceptanceAuto.ps1` passed in both shells.

From a matching checkout and a downloaded r16 bundle:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools\tests\Test-AcceptanceScripts.ps1 -BundlePath C:\Downloads\WindowManager-VM-acceptance-2026-12-19-r16.zip
pwsh -NoProfile -File tools\tests\Test-AcceptanceScripts.ps1 -BundlePath C:\Downloads\WindowManager-VM-acceptance-2026-12-19-r16.zip
```

The release solution built with no warnings or errors; all 493 Core tests
passed locally. These checks do not establish native VM acceptance. Use
[VM-START-HERE.md](VM-START-HERE.md) for the actual guest run and
[PERFORMANCE-2026-12-19.md](PERFORMANCE-2026-12-19.md) for the remaining
heartbeat, DWM and rendering checks.

## Historical r2 verification — 2026-11-05

The original bootstrap failed in Windows PowerShell 5.1 at the default install
location. `New-Item -ItemType Directory -Path 'C:\' -Force` produced:

```text
New-Item : The path is not of a legal form.
CategoryInfo : InvalidArgument: (C:\:String) [New-Item], ArgumentException
FullyQualifiedErrorId : CreateDirectoryArgumentError,Microsoft.PowerShell.Commands.NewItemCommand
```

The installer now uses `Directory.CreateDirectory` for the existing parent and
normalizes drive-root paths consistently during temporary-directory cleanup.
Its manual runner/checklist are delivered in the new pinned `r2` bundle; the
application inside remains the CI build identified in bootstrap-build.json.
The earlier immutable release tag retains its original script; use the new URL
in VM-MANUAL.md or VM-START-HERE.md.

Verification on 2026-11-05:

- Windows PowerShell 5.1.26100.9711: the regression harness reproduced the exact
  drive-root failure after reverting the fix in memory, then passed with it.
- PowerShell 5.1.26100.9711 and 7.6.9: real bundle extracted to a fresh directory
  directly under `C:\`, recording 762 installed files. `-NoLaunch` started no
  process. The repeat IEX path verified hashes and requested the expected
  launcher/instruction viewer, with process starts mocked.
- Both versions: corrupt downloads, unrelated existing folders and changed
  installed files were rejected. Baseline capture, CSV observations with quoted
  text, and real ZIP evidence collection passed. The ZIP contained observations,
  logs, provenance and collection status; application settings were excluded.
- Both versions: shell enabling without the snapshot/force flags was rejected.
  Explicit enable/restore actions requested `--shell on` / `--shell off` with
  process starts mocked. No host shell registration or desktop launch occurred.
- Bundle decompression and bundled-document/runner byte comparisons passed;
  workflow YAML and runner artifact paths parsed successfully.

Reproduce from a matching checkout after downloading the public r2 bundle:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools\tests\Test-AcceptanceScripts.ps1 -BundlePath C:\Downloads\WindowManager-VM-acceptance-2026-11-05-r2.zip
pwsh -NoProfile -File tools\tests\Test-AcceptanceScripts.ps1 -BundlePath C:\Downloads\WindowManager-VM-acceptance-2026-11-05-r2.zip
```

The harness retains its randomly named `C:\Codex-WM-regression-*` directories for
inspection. It does not execute real registration or launch desktop apps. These
checks qualify the scripts; real VM sign-in, rendering and input acceptance is
still pending in acceptance.md. CI on the new PR is reported separately.
