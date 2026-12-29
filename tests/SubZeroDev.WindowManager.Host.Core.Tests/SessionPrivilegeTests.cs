using System.Reflection;
using System.Runtime.InteropServices;
using SubZeroDev.WindowManager.Host.Platform;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class SessionPrivilegeTests
{
    [Fact]
    public void Shutdown_privilege_request_matches_the_Windows_token_privileges_layout()
    {
        // winnt.h: DWORD count, followed by LUID (two DWORDs) and DWORD attributes.
        // A managed Int64 has stronger alignment than the native LUID on x64.
        var type = typeof(SessionService).GetNestedType("TokenPrivileges", BindingFlags.NonPublic)!;
        Assert.Equal(16, Marshal.SizeOf(type));
        Assert.Equal(0, Marshal.OffsetOf(type, "Count").ToInt32());
        Assert.Equal(4, Marshal.OffsetOf(type, "Luid").ToInt32());
        Assert.Equal(12, Marshal.OffsetOf(type, "Attributes").ToInt32());
    }
}
