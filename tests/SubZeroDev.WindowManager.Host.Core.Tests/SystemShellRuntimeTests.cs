using SubZeroDev.WindowManager.Recovery;

namespace SubZeroDev.WindowManager.Host.Core.Tests;

public sealed class SystemShellRuntimeTests
{
    [Theory]
    [InlineData("C:\\Windows\\System32\\ShellAppRuntime.exe", 3, true)]
    [InlineData("c:\\windows\\SYSTEM32\\shellappruntime.EXE", 3, true)]
    [InlineData("C:\\Users\\TestUser\\ShellAppRuntime.exe", 3, false)]
    [InlineData("C:\\Windows\\System32\\ShellAppRuntime.exe", 0, false)]
    [InlineData("C:\\Windows\\explorer.exe", 3, false)]
    public void Only_the_system_runtime_in_this_session_can_share_shell_ownership(string image, int session, bool expected)
    {
        Assert.Equal(expected, SystemShellRuntime.IsRuntimeImage(image, session, 3, "C:\\Windows"));
    }
}
