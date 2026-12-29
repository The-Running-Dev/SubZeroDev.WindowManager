using System.Runtime.InteropServices;
using SubZeroDev.WindowManager.Host.Platform;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class WindowFactsNativeTests
{
    [Fact]
    public void App_id_assigned_after_window_creation_is_eventually_read()
    {
        var window = CreateWindowExW(0, "Static", "late identity", 0x00CF0000, 0, 0, 100, 100, 0, 0, 0, 0);
        Assert.NotEqual(0, window);
        try
        {
            var facts = new Win32WindowFacts();
            Assert.Null(facts.Read(window)!.Aumid);
            var iid = typeof(IPropertyStore).GUID;
            Marshal.ThrowExceptionForHR(SHGetPropertyStoreForWindow(window, ref iid, out var store));
            try
            {
                var key = new PropertyKey { Format = new("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"), Id = 5 };
                var value = new PropertyValue { Type = 31, Text = Marshal.StringToCoTaskMemUni("SubZeroDev.Acceptance.LateIdentity") };
                try { Marshal.ThrowExceptionForHR(store.SetValue(ref key, ref value)); }
                finally { Marshal.FreeCoTaskMem(value.Text); }
                Marshal.ThrowExceptionForHR(store.Commit());
                Assert.True(SpinWait.SpinUntil(() => facts.Read(window)!.Aumid == "SubZeroDev.Acceptance.LateIdentity", 2000),
                    "An initial missing application ID must not be cached for the window's entire lifetime.");
            }
            finally { Marshal.ReleaseComObject(store); }
        }
        finally { DestroyWindow(window); }
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct PropertyKey { public Guid Format; public uint Id; }
    [StructLayout(LayoutKind.Explicit, Size = 24)]
    private struct PropertyValue { [FieldOffset(0)] public ushort Type; [FieldOffset(8)] public nint Text; }
    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IPropertyStore
    {
        [PreserveSig] int GetCount(out uint count);
        [PreserveSig] int GetAt(uint index, out PropertyKey key);
        [PreserveSig] int GetValue(ref PropertyKey key, out PropertyValue value);
        [PreserveSig] int SetValue(ref PropertyKey key, ref PropertyValue value);
        [PreserveSig] int Commit();
    }
    [DllImport("shell32.dll", ExactSpelling = true)]
    private static extern int SHGetPropertyStoreForWindow(nint window, ref Guid iid, out IPropertyStore store);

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
