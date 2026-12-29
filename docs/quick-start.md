# Quick start

This builds the app from source and runs it beside Explorer, where your taskbar, Start menu and desktop stay as they are.

SubZeroDev.WindowManager is pre-release. There is no official release, nothing is signed, and the repository has no licence file, so it is not open source and no permission to copy, change or redistribute it has been granted.

## Before you start

- Windows 11 22H2 or later, x64.
- Git, PowerShell 7 and the .NET 10 SDK (10.0.300 or later).

## Build and run

In PowerShell 7:

```powershell
git clone https://github.com/The-Running-Dev/SubZeroDev.WindowManager.git
cd SubZeroDev.WindowManager
pwsh build/release.ps1 -Version 0.1.0
.\artifacts\release\SubZeroDev.WindowManager.exe
```

`SubZeroDev.WindowManager.exe` is the guardian. It starts the host, which draws a panel along the bottom of the primary monitor with a launcher and a clock.

The GitHub releases page holds "VM acceptance" pre-releases. They are automated test builds for virtual machines. Do not use them instead of building.

## First things to try

- Press **Ctrl+Alt+Space** to open the launcher.
- Right-click the panel and choose **Settings**.
  - **Appearance** switches between the three presets.
  - **Layout** adds, moves and removes panel items, such as the window list.
  - **Plugins** enables, disables and installs plugins.

Leave **Use as my shell** off. Read [replacement mode](replacement-mode.md) first.

A plugin is an ordinary program with your account's rights. It is not sandboxed, and the capabilities its manifest lists are not enforced. Install only plugins you trust.

## Stop it

Right-click the panel and choose **Exit SubZeroDev.WindowManager**. Explorer was running all along.

If the panel does not respond, open Task Manager and end `SubZeroDev.WindowManager.exe` first, then `SubZeroDev.WindowManager.Host.exe`. If screen space stays reserved where the panel was, sign out and back in.

## Remove it

Exit the app, then run this from the folder you built in:

```powershell
.\artifacts\release\SubZeroDev.WindowManager.exe --uninstall | Out-String
```

It removes the Start-menu shortcut and the start-at-sign-in entry if there are any, and puts your shell setting back if you had changed it. Run it before you delete the folder. Settings, layouts, plugins and logs stay in `%LOCALAPPDATA%\SubZeroDev\WindowManager` until you delete that folder yourself.

## Running the tests

Run only the core tests on your own desktop:

```powershell
dotnet test tests/SubZeroDev.WindowManager.Host.Core.Tests
```

The end-to-end tests start real hosts that take over the screen and change display modes. Do not run `dotnet test` on the whole solution outside a disposable virtual machine.

## Next

- [Replacement mode](replacement-mode.md): the app as your Windows shell.
- [Sample looks](samples.md): the two sample presets.
- [Releases, installing and writing a plugin](release.md).
