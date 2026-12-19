# Automated VM acceptance

WindowManager owns [windows-vm.json](../../windows-vm.json), the [guest hook](../../tools/automation/windowmanager.ps1), and the [staging command](../../tools/Stage-AutomationAcceptance.ps1). The existing [SubZeroDev.Automation.Acceptance workflow](https://github.com/The-Running-Dev/SubZeroDev.Automation.Acceptance/actions/workflows/windowmanager.yml) is the trusted caller: its protected `main` branch already has access to the `windows-hyperv` runner, disposable `SzaVerify01` VM, `clean` checkpoint and guest credential secrets. No credentials move to WindowManager.

The caller pins a WindowManager source commit in `windowmanager-source.json`. It checks out that source, runs its staging command, and validates the staged scenario with the same pinned SubZeroDev.Automation runner that executes it. Staging downloads the public candidate from `docs/acceptance/bootstrap-build.json`, verifies its size and SHA-256, and copies the committed installer, scenario and hook. It neither builds the app nor mutates a VM. Updating the candidate does not require copying scenario code into another repository.

After the caller pin is merged, start the workflow from the host:

```powershell
gh workflow run windowmanager.yml --repo The-Running-Dev/SubZeroDev.Automation.Acceptance --ref main
gh run list --repo The-Running-Dev/SubZeroDev.Automation.Acceptance --workflow windowmanager.yml --limit 1
gh run watch RUN_ID --repo The-Running-Dev/SubZeroDev.Automation.Acceptance --exit-status
gh run download RUN_ID --repo The-Running-Dev/SubZeroDev.Automation.Acceptance --pattern 'vm-evidence-*' --dir artifacts/vm-evidence-RUN_ID
```

The shared runner restores the checkpoint (discarding guest changes), installs as the standard user, runs coexistence, boots and signs in under WindowManager, runs replacement checks, and restores Explorer. Eight further stages exercise fresh sign-in after the Settings shell toggle, restore-Explorer command, exhausted restart budget, missing host and held Shift, then verify the final Explorer session. `-ExternalSignIn` leaves sign-in to the host; the guest creates no resume task, receives no credential from the app hook, and needs no SDK, Git or Codex. Do not use this fixture for a concurrent manual session.

Each step collects its script logs, screenshots, observations and host log. `acceptance-summary.json` lists failed and inconclusive checks explicitly. Probe failures remain recorded while independent fresh-sign-in stages run; the final stage fails if any recorded check failed. A stage that cannot safely complete still stops the scenario. Inconclusive checks retain `NeedsManualReview`. A successful workflow is evidence of completed orchestration, not proof that every native gate passed. Physical hardware and visual judgement remain separate.

For a local Hyper-V host with SubZeroDev.Automation checked out:

```powershell
pwsh -NoProfile -File tools/Stage-AutomationAcceptance.ps1 -OutputDirectory artifacts/vm-acceptance
pwsh -NoProfile -File ../SubZeroDev.Automation/Invoke-VmScenario.ps1 -ScenarioPath artifacts/vm-acceptance/windows-vm.json -ValidateOnly
```

Run the staged scenario from elevated PowerShell with the shared runner's `-VMName`, `-Checkpoint`, `-AdminCredential`, `-StandardCredential`, and `-DisposableVm` parameters. Staging refuses a nonempty output directory; choose a fresh directory for another candidate.
