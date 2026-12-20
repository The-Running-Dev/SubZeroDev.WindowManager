# Agent contract

## Shared contract

**Read `AGENTS.shared.md` completely before this file.** It holds the rules every repository using the kit shares, resolved from the `AGENTKIT_HOME` environment variable if set, else `.agent-kit` in the home directory.

## Tests on the development machine

Never run `SubZeroDev.WindowManager.EndToEnd.Tests`, the desktop probes or `tools/acceptance` scripts on the development machine, and never run `dotnet test` on the `.slnx`: it includes the end-to-end project, which starts real hosts that flash the screen and change display modes. Locally run only `dotnet test tests/SubZeroDev.WindowManager.Host.Core.Tests`. The end-to-end tests run in the acceptance VM or on CI; the project refuses to run elsewhere unless `WM_ALLOW_DESKTOP_TESTS=1`.
