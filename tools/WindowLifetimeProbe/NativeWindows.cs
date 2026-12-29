using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text.Json;

namespace Acceptance.WindowLifetimes;

internal static class NativeWindows
{
    private delegate nint WindowProcedure(nint hwnd, uint message, nuint wparam, nint lparam);
    private static readonly WindowProcedure Procedure = DefWindowProc;
    private const string ClassName = "SubZeroDev.Acceptance.WindowLifetimes";

    public static int Run(string statePath, string controlPath)
    {
        var instance = GetModuleHandle(null);
        var windowClass = new WindowClass { Size = (uint)Marshal.SizeOf<WindowClass>(), Procedure = Procedure,
            Instance = instance, ClassName = ClassName };
        if (RegisterClassEx(ref windowClass) == 0) return 20;
        var first = Create(instance, "WM-ACC-LIFETIME-A", 100);
        var second = Create(instance, "WM-ACC-LIFETIME-B", 360);
        if (first == 0 || second == 0) return 21;
        var original = first;
        var parked = new Queue<nint>();
        var phase = "initial";
        WriteState(statePath, phase, first, second, original, 0);
        var lifetime = Stopwatch.StartNew();
        try
        {
            while (lifetime.Elapsed.TotalMinutes < 12)
            {
                Pump();
                var command = File.Exists(controlPath) ? File.ReadAllText(controlPath).Trim() : string.Empty;
                if (command == "stop") return 0;
                if (command == "reuse" && phase == "initial")
                {
                    DestroyWindow(first);
                    first = 0;
                    Pump();
                    Thread.Sleep(50);
                    // Bound actual native allocation attempts. Never substitute a fake HWND.
                    var search = Stopwatch.StartNew();
                    var attempts = 0;
                    while (attempts < 524288 && search.Elapsed.TotalSeconds < 180)
                    {
                        // Message-only windows use real HWNDs without creating
                        // thousands of desktop surfaces. Compare the entire handle.
                        first = Create(instance, "WM-ACC-LIFETIME-REUSED", 100, visible: false);
                        attempts++;
                        if (first == 0) return 22;
                        if (first == original)
                        {
                            SetParent(first, 0);
                            if (GetParent(first) != 0) return 24;
                            SetWindowLong(first, -16, 0x00CF0000);
                            if (!SetWindowPos(first, 0, 100, 160, 340, 220, 0x0034)) return 25;
                            ShowWindow(first, 5);
                            Pump();
                            break;
                        }
                        // Keep other allocation slots occupied briefly instead of
                        // cycling forever through an unrelated free slot. The low
                        // word is only a search hint; success still requires the
                        // entire real HWND to equal the destroyed original.
                        if (((long)first & 0xFFFF) == ((long)original & 0xFFFF))
                            DestroyWindow(first);
                        else
                        {
                            parked.Enqueue(first);
                            if (parked.Count > 512) DestroyWindow(parked.Dequeue());
                        }
                        first = 0;
                        // Let the host consume the real WinEvents, including Destroyed.
                        if (attempts % 64 == 0) { Pump(); Thread.Sleep(2); }
                    }
                    phase = first == original ? "reused" : "exhausted";
                    WriteState(statePath, phase, first, second, original, attempts);
                }
                Thread.Sleep(20);
            }
            return 23;
        }
        finally
        {
            foreach (var hwnd in parked) DestroyWindow(hwnd);
            if (first != 0) DestroyWindow(first);
            DestroyWindow(second);
        }
    }

    private static nint Create(nint instance, string title, int x, bool visible = true)
    {
        // Intermediate handles are message-only. Convert the exact reused
        // handle into an ordinary top-level window before publishing it.
        var hwnd = CreateWindowEx(0, ClassName, title, visible ? 0x00CF0000u : 0,
            x, 160, visible ? 340 : 0, visible ? 220 : 0, visible ? 0 : -3, 0, instance, 0);
        if (hwnd != 0 && visible) ShowWindow(hwnd, 5);
        return hwnd;
    }

    private static void WriteState(string path, string phase, nint first, nint second, nint original, int attempts)
    {
        var json = JsonSerializer.Serialize(new { phase, first = (long)first, second = (long)second,
            original = (long)original, attempts, pid = Environment.ProcessId });
        var pending = path + ".pending";
        File.WriteAllText(pending, json);
        File.Move(pending, path, overwrite: true);
    }

    private static void Pump()
    {
        while (PeekMessage(out var message, 0, 0, 0, 1))
        {
            TranslateMessage(ref message);
            DispatchMessage(ref message);
        }
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct WindowClass
    {
        public uint Size, Style;
        public WindowProcedure Procedure;
        public int ClassExtra, WindowExtra;
        public nint Instance, Icon, Cursor, Background;
        public string? MenuName;
        public string ClassName;
        public nint SmallIcon;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct Message
    {
        public nint Hwnd;
        public uint Id;
        public nuint WParam;
        public nint LParam;
        public uint Time;
        public int X, Y;
        public uint Private;
    }

    [DllImport("kernel32", CharSet = CharSet.Unicode)] private static extern nint GetModuleHandle(string? name);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern ushort RegisterClassEx(ref WindowClass windowClass);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern nint CreateWindowEx(uint exStyle, string className, string title, uint style, int x, int y, int width, int height, nint parent, nint menu, nint instance, nint parameter);
    [DllImport("user32")] [return: MarshalAs(UnmanagedType.Bool)] private static extern bool DestroyWindow(nint hwnd);
    [DllImport("user32")] private static extern bool ShowWindow(nint hwnd, int show);
    [DllImport("user32")] private static extern nint SetParent(nint hwnd, nint parent);
    [DllImport("user32")] private static extern nint GetParent(nint hwnd);
    [DllImport("user32", EntryPoint = "SetWindowLongW")] private static extern int SetWindowLong(nint hwnd, int index, int value);
    [DllImport("user32")] private static extern bool SetWindowPos(nint hwnd, nint after, int x, int y, int width, int height, uint flags);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern nint DefWindowProc(nint hwnd, uint message, nuint wparam, nint lparam);
    [DllImport("user32")] [return: MarshalAs(UnmanagedType.Bool)] private static extern bool PeekMessage(out Message message, nint hwnd, uint first, uint last, uint remove);
    [DllImport("user32")] private static extern bool TranslateMessage(ref Message message);
    [DllImport("user32", CharSet = CharSet.Unicode)] private static extern nint DispatchMessage(ref Message message);
}
