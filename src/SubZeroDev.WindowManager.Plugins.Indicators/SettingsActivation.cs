using System.Runtime.InteropServices;

namespace SubZeroDev.WindowManager.Plugins.Indicators;

internal static class SettingsActivation
{
    internal const string AppId = "windows.immersivecontrolpanel_cw5n1h2txyewy!microsoft.windows.immersivecontrolpanel";

    [DllImport("ole32.dll")]
    internal static extern int CoAllowSetForegroundWindow([MarshalAs(UnmanagedType.IUnknown)] object target, nint reserved);

    [ComImport, Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C")]
    internal class ApplicationActivationManager;

    [ComImport, Guid("2E941141-7F97-4756-BA1D-9DECDE894A3D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IApplicationActivationManager
    {
        void ActivateApplication([MarshalAs(UnmanagedType.LPWStr)] string appUserModelId,
            [MarshalAs(UnmanagedType.LPWStr)] string arguments, int options, out uint processId);
    }
}
