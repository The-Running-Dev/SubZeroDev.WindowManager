# WindowManager acceptance VM — r45

For the existing unattended Hyper-V fixture, use [Automated VM acceptance](AUTOMATION.md). The host handles sign-ins and collects evidence; the commands below are the manual VM alternative.

Finish installing Windows 11 x64 and its guest graphics/integration tools. Use the VM console and a disposable account. Take a clean snapshot. No GitHub login, Git, SDK or Codex is needed inside the VM.

## Install the pinned candidate

Open **64-bit Windows PowerShell** as your normal test user and paste:

```powershell
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$setup = irm 'https://raw.githubusercontent.com/The-Running-Dev/SubZeroDev.WindowManager/b80adfa2407ef19cec277263d1139427c9994c64/tools/Start-AcceptanceVM.ps1'
& ([scriptblock]::Create($setup)) -InstallDirectory 'C:\WindowManager-r45' -NoLaunch
```

Keep the terminal open until it prints the installation path. Setup verifies both the public bundle SHA-256 and the inner CI application hash. The fresh folder avoids conflicting with an older candidate's receipt. A repeat verifies and reuses this same candidate; unrelated or changed files are refused. Setup leaves Explorer enabled. Omit `-NoLaunch` to open the instructions and start WindowManager beside Explorer.

The inner `acceptance-artifacts.json` records the application build's exact commit, version and CI run. The installer commit pins this already-built archive; it is not a second application build. The r45 release tag predates that pin, so use the exact installer URL above. [bootstrap-build.json](bootstrap-build.json) records the public bundle. Download or verification failure launches nothing and is saved to `%TEMP%\WindowManager-bootstrap-error.log`.

## Run acceptance

For coexistence checks, in the same terminal:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r45\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm
```

For the full replacement-shell test, take another snapshot and open **PowerShell as administrator** inside the VM:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r45\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm -IncludeReplacement -SnapshotTaken -AllowSignOut
```

Leave the console alone while the script sends keys and clicks. Sign back into the same test account at both sign-outs. The scheduled task resumes the run, restores Explorer and checks recovery. Results and the evidence ZIP are in `C:\WindowManager-r45\acceptance-results`. Do not launch a second run while one awaits sign-in.

Read the [current native results](NATIVE-VM-2026-12-20.md), [visual review](VISUAL-REVIEW-2026-12-20.md), [performance investigation](PERFORMANCE-2026-12-19.md), [scripted workflow](VM-SCRIPTED.md) and [manual workflow](VM-MANUAL.md). r45 passed all seventeen unattended stages and separate review of all five appearance images and the unknown-message diagnostic. Raw results remain 123 Pass / 0 Fail / 6 Inconclusive / 6 Skipped; the ledger accounts for every non-Pass row. Installation or a successful script exit alone is not native acceptance. The unattended workflow overlays its pinned repository harness onto the verified bundle and adds fresh-sign-in, lock and session-ending checks; those additional stages are not part of this standalone manual command.

Recovery from an elevated VM PowerShell:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\WindowManager-r45\Invoke-AcceptanceAuto.ps1 -ConfirmDisposableVm -Abort
```

If the guest cannot open a terminal, restore the hypervisor snapshot. Physical radio/DDC/CI/panel checks, real multi-monitor DPI behavior and the week of daily use remain separate. Earlier `acceptance-build.json` and dated handoffs describe historical candidates, not this bundle.
