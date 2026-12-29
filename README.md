# SubZeroDev.WindowManager

A themeable, plugin-based desktop environment for Windows 11, written in C# on .NET 10 and WinUI 3. It runs beside Explorer by default, and can take Explorer's place as your shell.

**Status: pre-release.** There is no official release and nothing is signed. The repository has no licence file, so it is not open source and no permission to copy, change or redistribute the code has been granted.

Site and documentation: <https://window-manager.subzerodev.com/>

## Read this before you run it

- Start beside Explorer, which is the default.
- Try replacement mode only in a virtual machine you can roll back. The ways back to Explorer have automated tests with stand-ins, but none has been checked on a real sign-in ([issue 28](https://github.com/The-Running-Dev/SubZeroDev.WindowManager/issues/28)).
- While the app is your shell, do not move, rename or delete its folder. You could sign in to an empty screen.
- Plugins are not sandboxed.
- Do not run `dotnet test` on the whole solution on your own desktop.

If you are stuck without a taskbar or desktop, follow [the manual way back](docs/replacement-mode.md#by-hand-when-nothing-else-works).

## Build and run

You need Windows 11 22H2 or later (x64), Git, PowerShell 7 and the .NET 10 SDK (10.0.300 or later).

```powershell
git clone https://github.com/The-Running-Dev/SubZeroDev.WindowManager.git
cd SubZeroDev.WindowManager
pwsh build/release.ps1 -Version 0.1.0
.\artifacts\release\SubZeroDev.WindowManager.exe
```

To stop, right-click the panel and choose **Exit SubZeroDev.WindowManager**.

## Documentation

- [Quick start](docs/quick-start.md)
- [Replacement mode](docs/replacement-mode.md)
- [Releases, installing and writing a plugin](docs/release.md)
- [Sample looks](docs/samples.md)

## Layout

| Folder | Holds |
| --- | --- |
| `src/` | Guardian, host, plugin SDK and the built-in plugins |
| `content/` | Layouts, themes, palettes, asset packs and presets |
| `samples/` | An example plugin built from the released packages, and a test fixture |
| `tests/` | Core and end-to-end tests |
| `docs/` | User documentation and acceptance records |
| `website/` | The public site |

## Developing

Run `dotnet test tests/SubZeroDev.WindowManager.Host.Core.Tests`. Contribution rules are in [AGENTS.md](AGENTS.md).
