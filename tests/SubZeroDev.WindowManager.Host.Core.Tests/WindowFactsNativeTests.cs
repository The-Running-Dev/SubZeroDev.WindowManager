using System.Runtime.InteropServices;
using SubZeroDev.WindowManager.Host.Platform;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class WindowFactsNativeTests
{
    [Fact]
    public void Child_controls_cannot_be_window_candidates_but_owned_popups_can()
    {
        // Hidden windows: no activation or changes to the user's desktop.
        var parent = CreateWindowExW(0, "Static", "parent", 0x00CF0000, 0, 0, 100, 100, 0, 0, 0, 0);
        Assert.NotEqual(0, parent);
        try
        {
            var child = CreateWindowExW(0, "Static", "WM-ACC-label", 0x40000000, 0, 0, 30, 30, parent, 0, 0, 0);
            var popup = CreateWindowExW(0, "Static", "owned popup", 0x80000000, 0, 0, 30, 30, parent, 0, 0, 0);
            try
            {
                Assert.NotEqual(0, child);
                Assert.NotEqual(0, popup);
                var facts = new Win32WindowFacts();
                Assert.NotNull(facts.Read(parent));
                Assert.NotNull(facts.Fingerprint(parent));
                Assert.Null(facts.Read(child));
                Assert.Null(facts.Fingerprint(child));
                Assert.NotNull(facts.Read(popup));
                Assert.NotNull(facts.Fingerprint(popup));
            }
            finally
            {
                DestroyWindow(popup);
                DestroyWindow(child);
            }
        }
        finally { DestroyWindow(parent); }
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern nint CreateWindowExW(uint exStyle, string className, string title, uint style,
        int x, int y, int width, int height, nint parent, nint menu, nint module, nint param);

    [DllImport("user32.dll", ExactSpelling = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool DestroyWindow(nint window);
}
