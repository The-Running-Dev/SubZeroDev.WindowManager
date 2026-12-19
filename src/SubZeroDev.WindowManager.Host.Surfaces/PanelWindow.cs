using System.Collections.Concurrent;
using System.Runtime.InteropServices;
using Microsoft.UI.Composition.SystemBackdrops;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;
using SubZeroDev.WindowManager.Host.Core;
using SubZeroDev.WindowManager.Host.Surfaces.Controls;
using SubZeroDev.WindowManager.Host.Theming;
using SubZeroDev.WindowManager.Protocol;

namespace SubZeroDev.WindowManager.Host.Surfaces;

/// <summary>How a subclassed window is held in the z-order.</summary>
internal enum ZPin { None, Desktop, Floor }

/// <summary>
/// One panel: a borderless WinUI window that never appears in Alt+Tab, holding a <see cref="WmPanel"/>.
/// It is always on top, except a <c>desktop</c> panel, which is pinned to the bottom of the z-order: every
/// z-order change it is asked to make is turned into "bottom", or, when the desktop floor is up, "just above
/// the floor". The surface manager decides where it goes; this class only shows it there.
/// </summary>
public sealed unsafe class PanelWindow
{
    private static readonly ConcurrentDictionary<nint, (nint Previous, ZPin Pin)> Subclassed = new();
    private static nint[] _floors = [];
    private (int Left, int Top, int Right, int Bottom, int Diameter)? _shape;

    private readonly Window _window;
    private readonly OverlappedPresenter _presenter;
    private bool _closeRequested;
    private bool _yielding;

    public PanelWindow(PanelDefinition definition, MonitorInfo monitor, PanelEdge edge, WmPanel panel)
    {
        Definition = definition;
        Monitor = monitor;
        Edge = edge;
        Panel = panel;
        ThicknessPx = (int)Math.Round(definition.Thickness * monitor.Dpi / 96.0, MidpointRounding.AwayFromZero);

        _window = new Window { Title = "SubZeroDev.WindowManager panel", Content = panel };
        _presenter = OverlappedPresenter.Create();
        _presenter.SetBorderAndTitleBar(hasBorder: false, hasTitleBar: false);
        _presenter.IsResizable = false;
        _presenter.IsMaximizable = false;
        _presenter.IsMinimizable = false;
        // An auto-hide panel collapses to a strip a couple of pixels thick.
        _presenter.PreferredMinimumHeight = 0;
        _presenter.PreferredMinimumWidth = 0;
        WantsTopmost = definition.Behaviour != PanelBehaviour.Desktop;
        _presenter.IsAlwaysOnTop = WantsTopmost;
        _window.AppWindow.SetPresenter(_presenter);
        PanelWindow.HideFromSwitchers(_window.AppWindow);
        // Panels are shell surfaces: Alt+F4 and WM_CLOSE from elsewhere do not close them.
        _window.AppWindow.Closing += (_, e) => e.Cancel = !_closeRequested;
        _window.Closed += (_, _) => Closed?.Invoke(this, EventArgs.Empty);
        Handle = WinRT.Interop.WindowNative.GetWindowHandle(_window);
        RemoveFrame(Handle);
        // A tool window is left out of window lists, so a panel never lists itself or takes "active" from the app.
        SetWindowLongPtrW(Handle, GwlExStyle, GetWindowLongPtrW(Handle, GwlExStyle) | WsExToolWindow);
        Subclass(Handle, definition.Behaviour == PanelBehaviour.Desktop ? ZPin.Desktop : ZPin.None);
        Panel.LayoutUpdated += RefreshShape;
    }

    /// <summary>
    /// The desktop floor's windows, which desktop panels sit just above. Setting them sends every desktop panel
    /// back down to its place. Empty when there is no floor (coexistence mode).
    /// </summary>
    internal static IReadOnlyList<nint> Floors
    {
        get => Volatile.Read(ref _floors);
        set
        {
            Volatile.Write(ref _floors, [.. value]);
            foreach (var (hwnd, subclass) in Subclassed)
            {
                if (subclass.Pin == ZPin.Desktop)
                {
                    SetWindowPos(hwnd, HwndBottom, 0, 0, 0, 0, SwpNoMove | SwpNoSize | SwpNoActivate);
                }
            }
        }
    }

    private const int GwlExStyle = -20;
    private const int GwlpWndProc = -4;
    private const nint WsExToolWindow = 0x80;
    private const nint WsExTopmost = 0x8;
    private const uint WmWindowPosChanging = 0x46;
    private const uint WmDestroy = 0x2;
    private const uint SwpNoSize = 0x1;
    private const uint SwpNoMove = 0x2;
    private const uint SwpNoZOrder = 0x4;
    private const uint SwpNoActivate = 0x10;
    private const uint GwHwndFirst = 0;
    private const uint GwHwndNext = 2;
    private static readonly nint HwndBottom = 1;
    private static readonly nint HwndTopmost = -1;
    private static readonly nint HwndNoTopmost = -2;

    /// <summary>
    /// Keeps a shell surface out of the system switchers. With no Explorer (replacement mode) the call is not
    /// implemented and there is no list to leave; each surface is a tool window, which keeps it out of the rest.
    /// </summary>
    internal static void HideFromSwitchers(Microsoft.UI.Windowing.AppWindow window)
    {
        try
        {
            window.IsShownInSwitchers = false;
        }
        catch (NotImplementedException)
        {
        }
    }

    /// <summary>Raised while the window closes, before its handle is destroyed.</summary>
    public event EventHandler? Closed;

    public PanelDefinition Definition { get; }

    public MonitorInfo Monitor { get; }

    public PanelEdge Edge { get; }

    public WmPanel Panel { get; }

    public nint Handle { get; }

    public int ThicknessPx { get; }

    /// <summary>The rectangle the shell granted, when the panel reserves space.</summary>
    public RectInt? AppBarRect { get; set; }

    /// <summary>Why a reserve panel fell back to overlay (a <c>CoreErrorCode</c> name), or null.</summary>
    public string? ReserveError { get; set; }

    /// <summary>Where the panel sits when shown in full (for an auto-hide panel, when expanded).</summary>
    public RectInt Home { get; set; }

    /// <summary>An auto-hide panel that is down to its strip.</summary>
    public bool Collapsed { get; set; }

    /// <summary>Whether the window has <c>WS_EX_TOPMOST</c> right now.</summary>
    public bool IsTopmost => (GetWindowLongPtrW(Handle, GwlExStyle) & WsExTopmost) != 0;

    /// <summary>Whether the panel should be topmost: false for a desktop panel and while its monitor is full-screen.</summary>
    public bool WantsTopmost { get; private set; }

    /// <summary>
    /// Puts the panel above ordinary windows, or (while its monitor is full-screen) below the full-screen
    /// window; a desktop panel is never topmost.
    /// </summary>
    public void SetTopmost(bool topmost)
    {
        WantsTopmost = topmost && Definition.Behaviour != PanelBehaviour.Desktop;
        _yielding = !topmost && Definition.Behaviour != PanelBehaviour.Desktop;
        _presenter.IsAlwaysOnTop = WantsTopmost;
        ApplyTopmost();
    }

    public RectInt Bounds
    {
        get
        {
            var p = _window.AppWindow.Position;
            var s = _window.AppWindow.Size;
            return new RectInt(p.X, p.Y, p.X + s.Width, p.Y + s.Height);
        }
    }

    /// <summary>
    /// Moves the window in physical pixels. A move onto a monitor with another scale makes Windows rescale
    /// the window as it lands, so the size is applied a second time once it is there.
    /// </summary>
    public void MoveTo(RectInt rect)
    {
        for (var pass = 0; pass < 2; pass++)
        {
            SetWindowPos(Handle, 0, rect.Left, rect.Top, rect.Width, rect.Height, SwpNoZOrder | SwpNoActivate);
        }
    }

    /// <summary>
    /// Shows the panel without taking focus. The presenter's always-on-top flag set before the first show does
    /// not always reach the window, so the flag is applied directly once shown, and again once the queue is
    /// idle because the presenter can apply its own state after the show returns.
    /// </summary>
    public void Show()
    {
        _window.AppWindow.Show(activateWindow: false);
        ApplyTopmost();
        _window.DispatcherQueue.TryEnqueue(DispatcherQueuePriority.Low, ApplyTopmost);
    }

    /// <summary>
    /// Why the last attempt left <c>WS_EX_TOPMOST</c> not matching <see cref="WantsTopmost"/>: the Win32 error
    /// of a failed z-order change, -1 when the change succeeded but did not stick, 0 when it matched.
    /// </summary>
    public int TopmostError { get; private set; }

    /// <summary>
    /// Makes <c>WS_EX_TOPMOST</c> match <see cref="WantsTopmost"/>. The presenter keeps its own always-on-top
    /// state and can hold the window to it, so a window that does not match has the presenter's state set
    /// afresh (flipped and back; a desktop panel is never flipped to topmost) before the z-order is changed
    /// directly.
    /// </summary>
    public void ApplyTopmost()
    {
        MatchTopmost();
        YieldToForeground();
    }

    /// <summary>
    /// Losing <c>WS_EX_TOPMOST</c> leaves a window above every other ordinary one, the full-screen window
    /// included, so a yielding panel is also put behind the foreground window.
    /// </summary>
    private void YieldToForeground()
    {
        if (!_yielding || _closeRequested)
        {
            return;
        }

        // A topmost foreground window is already above the panel; inserting behind one would make it topmost again.
        var foreground = GetForegroundWindow();
        if (foreground == 0 || foreground == Handle || (GetWindowLongPtrW(foreground, GwlExStyle) & WsExTopmost) != 0)
        {
            return;
        }

        SetWindowPos(Handle, foreground, 0, 0, 0, 0, SwpNoMove | SwpNoSize | SwpNoActivate);
    }

    private void MatchTopmost()
    {
        if (_closeRequested || WantsTopmost == IsTopmost)
        {
            return;
        }

        if (Definition.Behaviour != PanelBehaviour.Desktop)
        {
            _presenter.IsAlwaysOnTop = !WantsTopmost;
        }

        _presenter.IsAlwaysOnTop = WantsTopmost;
        if (WantsTopmost != IsTopmost
            && !SetWindowPos(Handle, WantsTopmost ? HwndTopmost : HwndNoTopmost, 0, 0, 0, 0, SwpNoMove | SwpNoSize | SwpNoActivate))
        {
            TopmostError = Marshal.GetLastPInvokeError();
            return;
        }

        TopmostError = WantsTopmost == IsTopmost ? 0 : -1;
    }

    public void Close()
    {
        _closeRequested = true;
        Panel.LayoutUpdated -= RefreshShape;
        _window.Close();
    }

    // A window-wide SystemBackdrop also fills transparent XAML margins. Clip the
    // HWND to the theme's explicit surface, so acrylic and hit testing end at the
    // rounded pill. Appbar reservation and panel coordinates remain unchanged.
    private void RefreshShape(object? sender, object e)
    {
        if (_closeRequested)
        {
            return;
        }

        var surface = Panel.Surface;
        // An auto-hide strip can be thinner than the template's inset. Never
        // retain an expanded region whose top lies outside that tiny HWND.
        if (surface is null || Collapsed || surface.ActualWidth <= 0 || surface.ActualHeight <= 0
            || Panel.ActualWidth <= surface.Margin.Left + surface.Margin.Right
            || Panel.ActualHeight <= surface.Margin.Top + surface.Margin.Bottom)
        {
            if (_shape is not null && SetWindowRgn(Handle, 0, true) != 0)
            {
                _shape = null;
            }

            return;
        }

        if (Panel.XamlRoot is null)
        {
            return;
        }

        var scale = Panel.XamlRoot.RasterizationScale;
        var origin = surface.TransformToVisual(Panel).TransformPoint(new Windows.Foundation.Point());
        var radius = surface.CornerRadius;
        // The native round-rectangle API supports a uniform radius. Other corner
        // shapes retain the rectangular bounds rather than clipping their content.
        var uniform = radius.TopLeft == radius.TopRight && radius.TopLeft == radius.BottomLeft && radius.TopLeft == radius.BottomRight;
        var shape = ((int)Math.Round(origin.X * scale), (int)Math.Round(origin.Y * scale),
            (int)Math.Round((origin.X + surface.ActualWidth) * scale), (int)Math.Round((origin.Y + surface.ActualHeight) * scale),
            uniform ? (int)Math.Round(2 * radius.TopLeft * scale) : 0);
        if (_shape == shape)
        {
            return;
        }

        var region = shape.Item5 > 0
            ? CreateRoundRectRgn(shape.Item1, shape.Item2, shape.Item3 + 1, shape.Item4 + 1, shape.Item5, shape.Item5)
            : CreateRectRgn(shape.Item1, shape.Item2, shape.Item3, shape.Item4);
        if (region == 0)
        {
            return;
        }

        if (SetWindowRgn(Handle, region, true) != 0)
        {
            _shape = shape; // Windows owns the region after a successful call.
        }
        else
        {
            DeleteObject(region);
        }
    }

    /// <summary>Remove native frame styles left behind by a non-resizable WinUI presenter.</summary>
    internal static void RemoveFrame(nint handle)
    {
        const int styleIndex = -16;
        const nint frameStyles = 0x00C40000; // WS_CAPTION (BORDER | DLGFRAME) and WS_THICKFRAME.
        // Showing the window or changing IsAlwaysOnTop can make the presenter
        // restore WS_DLGFRAME. Keep the surface borderless through those changes.
        delegate* unmanaged<nint, uint, nuint, nint, nuint, nuint, nint> procedure = &FrameProcedure;
        SetWindowSubclass(handle, (nint)procedure, 1, 0);
        SetWindowLongPtrW(handle, styleIndex, GetWindowLongPtrW(handle, styleIndex) & ~frameStyles);
        SetWindowPos(handle, 0, 0, 0, 0, 0, SwpNoMove | SwpNoSize | SwpNoZOrder | SwpNoActivate | 0x20 /* FRAMECHANGED */);
    }

    [UnmanagedCallersOnly]
    private static nint FrameProcedure(nint hwnd, uint message, nuint wParam, nint lParam, nuint id, nuint data)
    {
        var result = DefSubclassProc(hwnd, message, wParam, lParam);
        if (message == 0x7C /* WM_STYLECHANGING */ && unchecked((int)wParam) == -16 && lParam != 0)
        {
            ((StyleChange*)lParam)->New &= ~0x00C40000u;
        }
        else if (message == 0x82 /* WM_NCDESTROY */)
        {
            delegate* unmanaged<nint, uint, nuint, nint, nuint, nuint, nint> procedure = &FrameProcedure;
            RemoveWindowSubclass(hwnd, (nint)procedure, id);
        }

        return result;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct StyleChange
    {
        public uint Old;
        public uint New;
    }

    /// <summary>
    /// Applies the theme's backdrop. <c>transparent</c> needs a custom composition backdrop that S1
    /// does not build, so it shows as <see cref="PanelBackdrop.None"/>.
    /// </summary>
    public void SetBackdrop(PanelBackdrop backdrop) => _window.SystemBackdrop = backdrop switch
    {
        PanelBackdrop.Mica => new MicaBackdrop(),
        PanelBackdrop.MicaAlt => new MicaBackdrop { Kind = MicaKind.BaseAlt },
        PanelBackdrop.Acrylic => new DesktopAcrylicBackdrop(),
        _ => null,
    };

    /// <summary>
    /// Takes over the window procedure so the window can be any size (Windows otherwise keeps it a few pixels
    /// tall at least, too thick for an auto-hide strip). A pinned window is also sent to its place and kept
    /// there by rewriting every z-order change it is asked to make: a floor to the very bottom, a desktop panel
    /// to the bottom or just above the floor.
    /// </summary>
    internal static void Subclass(nint handle, ZPin pin)
    {
        delegate* unmanaged<nint, uint, nuint, nint, nint> procedure = &PanelProcedure;
        Subclassed[handle] = (GetWindowLongPtrW(handle, GwlpWndProc), pin);
        SetWindowLongPtrW(handle, GwlpWndProc, (nint)procedure);
        if (pin != ZPin.None)
        {
            SetWindowPos(handle, HwndBottom, 0, 0, 0, 0, SwpNoMove | SwpNoSize | SwpNoActivate);
        }
    }

    /// <summary>
    /// The window a desktop panel goes just below, so it lands directly above the highest floor window:
    /// <see cref="HwndBottom"/> with no floor, the panel itself when it is there already, 0 (the top) when
    /// nothing is above the floor.
    /// </summary>
    private static nint AboveFloor(nint panel)
    {
        var floors = Volatile.Read(ref _floors);
        if (floors.Length == 0)
        {
            return HwndBottom;
        }

        nint previous = 0;
        for (var window = GetWindow(panel, GwHwndFirst); window != 0; window = GetWindow(window, GwHwndNext))
        {
            if (Array.IndexOf(floors, window) >= 0)
            {
                return previous;
            }

            previous = window;
        }

        return HwndBottom;
    }

    [UnmanagedCallersOnly]
    private static nint PanelProcedure(nint hwnd, uint message, nuint wParam, nint lParam)
    {
        if (!Subclassed.TryGetValue(hwnd, out var subclass))
        {
            return 0;
        }

        if (message == WmWindowPosChanging && lParam != 0)
        {
            var position = (WindowPos*)lParam;
            if (subclass.Pin != ZPin.None && (position->Flags & SwpNoZOrder) == 0)
            {
                var after = subclass.Pin == ZPin.Floor ? HwndBottom : AboveFloor(hwnd);
                if (after == hwnd)
                {
                    position->Flags |= SwpNoZOrder;
                }
                else
                {
                    position->InsertAfter = after;
                }
            }

            // The size asked for is the size given: nothing below may hold the window at a minimum height.
            var (width, height) = (position->Width, position->Height);
            var result = CallWindowProcW(subclass.Previous, hwnd, message, wParam, lParam);
            if ((position->Flags & SwpNoSize) == 0)
            {
                position->Width = width;
                position->Height = height;
            }

            return result;
        }

        if (message == WmDestroy)
        {
            Subclassed.TryRemove(hwnd, out _);
            SetWindowLongPtrW(hwnd, GwlpWndProc, subclass.Previous);
        }

        return CallWindowProcW(subclass.Previous, hwnd, message, wParam, lParam);
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct WindowPos
    {
        public nint Window;
        public nint InsertAfter;
        public int X;
        public int Y;
        public int Width;
        public int Height;
        public uint Flags;
    }

    [DllImport("user32.dll")]
    private static extern nint GetWindowLongPtrW(nint hwnd, int index);

    [DllImport("user32.dll")]
    private static extern nint SetWindowLongPtrW(nint hwnd, int index, nint value);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowPos(nint hwnd, nint insertAfter, int x, int y, int width, int height, uint flags);

    [DllImport("user32.dll")]
    private static extern nint GetWindow(nint hwnd, uint command);

    [DllImport("user32.dll")]
    private static extern nint GetForegroundWindow();

    [DllImport("user32.dll")]
    private static extern int SetWindowRgn(nint hwnd, nint region, [MarshalAs(UnmanagedType.Bool)] bool redraw);

    [DllImport("gdi32.dll")]
    private static extern nint CreateRoundRectRgn(int left, int top, int right, int bottom, int ellipseWidth, int ellipseHeight);

    [DllImport("gdi32.dll")]
    private static extern nint CreateRectRgn(int left, int top, int right, int bottom);

    [DllImport("gdi32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool DeleteObject(nint handle);

    [DllImport("user32.dll")]
    private static extern nint CallWindowProcW(nint previous, nint hwnd, uint message, nuint wParam, nint lParam);

    [DllImport("comctl32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetWindowSubclass(nint hwnd, nint procedure, nuint id, nuint data);

    [DllImport("comctl32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool RemoveWindowSubclass(nint hwnd, nint procedure, nuint id);

    [DllImport("comctl32.dll")]
    private static extern nint DefSubclassProc(nint hwnd, uint message, nuint wParam, nint lParam);
}
