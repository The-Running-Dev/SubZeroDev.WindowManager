using Microsoft.Win32;

[assembly: AssemblyFixture(typeof(SubZeroDev.WindowManager.EndToEnd.Tests.DesktopGate))]

namespace SubZeroDev.WindowManager.EndToEnd.Tests;

/// <summary>
/// These tests start real window-manager hosts that take over the desktop: windows flash, work areas
/// and display modes change. They run only in a virtual machine or on CI. On a development machine the
/// fixture throws before any test starts a host, so every test fails fast with this message instead.
/// Set <c>WM_ALLOW_DESKTOP_TESTS=1</c> only to run them deliberately on a disposable desktop.
/// </summary>
public sealed class DesktopGate
{
    public DesktopGate()
    {
        if (IsAllowed(out _))
        {
            return;
        }

        throw new InvalidOperationException(
            "Refusing to run the end-to-end tests on a development machine: they take over the real desktop. " +
            "Run them in the acceptance VM or on CI. To override on a disposable desktop, set WM_ALLOW_DESKTOP_TESTS=1.");
    }

    internal static bool IsAllowed(out string reason)
    {
        if (Environment.GetEnvironmentVariable("WM_ALLOW_DESKTOP_TESTS") == "1")
        {
            reason = "WM_ALLOW_DESKTOP_TESTS=1";
            return true;
        }

        if (string.Equals(Environment.GetEnvironmentVariable("GITHUB_ACTIONS"), "true", StringComparison.OrdinalIgnoreCase))
        {
            reason = "GitHub Actions";
            return true;
        }

        if (IsHyperVGuest())
        {
            reason = "Hyper-V guest";
            return true;
        }

        reason = "physical or unrecognised machine";
        return false;
    }

    private static bool IsHyperVGuest()
    {
        using var key = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Virtual Machine\Guest\Parameters");
        return key is not null;
    }
}
