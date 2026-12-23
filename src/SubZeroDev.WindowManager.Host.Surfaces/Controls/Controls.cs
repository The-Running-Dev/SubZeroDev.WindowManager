using System.Windows.Input;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace SubZeroDev.WindowManager.Host.Surfaces.Controls;

/// <summary>
/// The templated root of a panel window. Themes restyle it through the <c>Wm.Panel</c> key; the
/// <c>Start</c>, <c>Center</c> and <c>End</c> slots hold the panel's zones. <see cref="Edge"/> and
/// <see cref="Behaviour"/> are strings (<c>bottom</c>, <c>reserve</c>) so a loose XAML theme can
/// trigger on them without referencing host enums.
/// </summary>
public sealed partial class WmPanel : Control
{
    public static readonly DependencyProperty EdgeProperty =
        DependencyProperty.Register(nameof(Edge), typeof(string), typeof(WmPanel), new PropertyMetadata("bottom"));

    public static readonly DependencyProperty BehaviourProperty =
        DependencyProperty.Register(nameof(Behaviour), typeof(string), typeof(WmPanel), new PropertyMetadata("reserve"));

    public static readonly DependencyProperty StartProperty =
        DependencyProperty.Register(nameof(Start), typeof(object), typeof(WmPanel), new PropertyMetadata(null));

    public static readonly DependencyProperty CenterProperty =
        DependencyProperty.Register(nameof(Center), typeof(object), typeof(WmPanel), new PropertyMetadata(null));

    public static readonly DependencyProperty EndProperty =
        DependencyProperty.Register(nameof(End), typeof(object), typeof(WmPanel), new PropertyMetadata(null));

    public WmPanel()
    {
        DefaultStyleKey = typeof(WmPanel);
        IsTabStop = false;
        TabFocusNavigation = Microsoft.UI.Xaml.Input.KeyboardNavigationMode.Cycle;
        XYFocusKeyboardNavigation = Microsoft.UI.Xaml.Input.XYFocusKeyboardNavigationMode.Enabled;
    }

    /// <summary>An optional template border defining the native window's visible region.</summary>
    internal Border? Surface { get; private set; }

    protected override void OnApplyTemplate()
    {
        base.OnApplyTemplate();
        Surface = GetTemplateChild("PART_Surface") as Border;
    }

    public string Edge
    {
        get => (string)GetValue(EdgeProperty);
        set => SetValue(EdgeProperty, value);
    }

    public string Behaviour
    {
        get => (string)GetValue(BehaviourProperty);
        set => SetValue(BehaviourProperty, value);
    }

    public object? Start
    {
        get => GetValue(StartProperty);
        set => SetValue(StartProperty, value);
    }

    public object? Center
    {
        get => GetValue(CenterProperty);
        set => SetValue(CenterProperty, value);
    }

    public object? End
    {
        get => GetValue(EndProperty);
        set => SetValue(EndProperty, value);
    }
}

/// <summary>One zone of a panel (<c>start</c>, <c>center</c> or <c>end</c>); its items are contributions.</summary>
public sealed partial class WmZone : ItemsControl
{
    public WmZone()
    {
        DefaultStyleKey = typeof(WmZone);
        IsTabStop = false;
    }
}

/// <summary>The host frame around one placed contribution instance.</summary>
public sealed partial class WmContribution : ContentControl
{
    public WmContribution()
    {
        DefaultStyleKey = typeof(WmContribution);
        IsTabStop = false;
    }
}

/// <summary>
/// Stands in for a contribution whose plugin cannot show a view (I10). <see cref="Reason"/> names a
/// visual state in the <c>ReasonStates</c> group: <c>Missing</c>, <c>Disabled</c>, <c>Faulted</c>,
/// <c>Incompatible</c> or <c>Starting</c>.
/// </summary>
public sealed partial class WmPlaceholder : Control
{
    public const string ReasonStatesGroup = "ReasonStates";

    public static readonly DependencyProperty PluginNameProperty =
        DependencyProperty.Register(nameof(PluginName), typeof(string), typeof(WmPlaceholder), new PropertyMetadata(string.Empty));

    public static readonly DependencyProperty ReasonProperty =
        DependencyProperty.Register(nameof(Reason), typeof(string), typeof(WmPlaceholder),
            new PropertyMetadata("Missing", (d, _) => ((WmPlaceholder)d).UpdateState()));

    public static readonly DependencyProperty DetailProperty =
        DependencyProperty.Register(nameof(Detail), typeof(string), typeof(WmPlaceholder), new PropertyMetadata(string.Empty));

    public static readonly DependencyProperty RetryCommandProperty =
        DependencyProperty.Register(nameof(RetryCommand), typeof(ICommand), typeof(WmPlaceholder), new PropertyMetadata(null));

    public WmPlaceholder()
    {
        DefaultStyleKey = typeof(WmPlaceholder);
        IsTabStop = false;
    }

    public string PluginName
    {
        get => (string)GetValue(PluginNameProperty);
        set => SetValue(PluginNameProperty, value);
    }

    public string Reason
    {
        get => (string)GetValue(ReasonProperty);
        set => SetValue(ReasonProperty, value);
    }

    public string Detail
    {
        get => (string)GetValue(DetailProperty);
        set => SetValue(DetailProperty, value);
    }

    public ICommand? RetryCommand
    {
        get => (ICommand?)GetValue(RetryCommandProperty);
        set => SetValue(RetryCommandProperty, value);
    }

    protected override void OnApplyTemplate()
    {
        base.OnApplyTemplate();
        UpdateState();
    }

    private void UpdateState() => VisualStateManager.GoToState(this, Reason, useTransitions: false);
}

/// <summary>A <c>Text</c> element. Restyled through <c>Wm.Element.Text</c> and <c>Wm.Element.Text.&lt;class&gt;</c>.</summary>
public sealed partial class WmText : Control
{
    public static readonly DependencyProperty TextProperty =
        DependencyProperty.Register(nameof(Text), typeof(string), typeof(WmText), new PropertyMetadata(string.Empty));

    public static readonly DependencyProperty WrapProperty =
        DependencyProperty.Register(nameof(Wrap), typeof(bool), typeof(WmText), new PropertyMetadata(false));

    public WmText()
    {
        DefaultStyleKey = typeof(WmText);
        IsTabStop = false;
    }

    public string Text
    {
        get => (string)GetValue(TextProperty);
        set => SetValue(TextProperty, value);
    }

    public bool Wrap
    {
        get => (bool)GetValue(WrapProperty);
        set => SetValue(WrapProperty, value);
    }
}

/// <summary>
/// An <c>Icon</c> element. <see cref="Icon"/> carries the resolved image; until icon resolution
/// arrives with asset packs, <see cref="IconName"/> carries the named id so a theme can map it.
/// </summary>
public sealed partial class WmIcon : Control
{
    public static readonly DependencyProperty IconProperty =
        DependencyProperty.Register(nameof(Icon), typeof(Microsoft.UI.Xaml.Media.ImageSource), typeof(WmIcon), new PropertyMetadata(null));

    public static readonly DependencyProperty IconNameProperty =
        DependencyProperty.Register(nameof(IconName), typeof(string), typeof(WmIcon), new PropertyMetadata(string.Empty));

    public static readonly DependencyProperty SizeProperty =
        DependencyProperty.Register(nameof(Size), typeof(string), typeof(WmIcon), new PropertyMetadata("medium"));

    public WmIcon()
    {
        DefaultStyleKey = typeof(WmIcon);
        IsTabStop = false;
    }

    public Microsoft.UI.Xaml.Media.ImageSource? Icon
    {
        get => (Microsoft.UI.Xaml.Media.ImageSource?)GetValue(IconProperty);
        set => SetValue(IconProperty, value);
    }

    public string IconName
    {
        get => (string)GetValue(IconNameProperty);
        set => SetValue(IconNameProperty, value);
    }

    public string Size
    {
        get => (string)GetValue(SizeProperty);
        set => SetValue(SizeProperty, value);
    }
}

/// <summary>
/// A <c>Thumbnail</c> element. The host draws the live window over it with DWM when it can
/// (<see cref="Live"/>, visual state <c>Live</c>); otherwise the template shows the window's icon
/// and title (visual state <c>Card</c>). Its width and height come from the <c>Wm.Thumbnail.*</c> tokens.
/// </summary>
public sealed partial class WmThumbnail : Control
{
    public static readonly DependencyProperty TitleProperty =
        DependencyProperty.Register(nameof(Title), typeof(string), typeof(WmThumbnail), new PropertyMetadata(string.Empty));

    public static readonly DependencyProperty IconProperty =
        DependencyProperty.Register(nameof(Icon), typeof(Microsoft.UI.Xaml.Media.ImageSource), typeof(WmThumbnail), new PropertyMetadata(null));

    public static readonly DependencyProperty IconSizeProperty =
        DependencyProperty.Register(nameof(IconSize), typeof(double), typeof(WmThumbnail), new PropertyMetadata(double.NaN));

    public static readonly DependencyProperty LiveProperty =
        DependencyProperty.Register(nameof(Live), typeof(bool), typeof(WmThumbnail),
            new PropertyMetadata(false, (d, _) => ((WmThumbnail)d).UpdateState()));

    public static readonly DependencyProperty SizeProperty =
        DependencyProperty.Register(nameof(Size), typeof(string), typeof(WmThumbnail), new PropertyMetadata("medium"));

    public WmThumbnail()
    {
        DefaultStyleKey = typeof(WmThumbnail);
        IsTabStop = false;
    }

    /// <summary>The width the theme's size token asks for, in DIPs; the element is smaller when its slot is.</summary>
    public double PreferredWidth
    {
        get => _preferredWidth;
        set => Prefer(ref _preferredWidth, value);
    }

    /// <summary>The height the theme's size token asks for, in DIPs; the element is smaller when its slot is.</summary>
    public double PreferredHeight
    {
        get => _preferredHeight;
        set => Prefer(ref _preferredHeight, value);
    }

    public string Title
    {
        get => (string)GetValue(TitleProperty);
        set => SetValue(TitleProperty, value);
    }

    public Microsoft.UI.Xaml.Media.ImageSource? Icon
    {
        get => (Microsoft.UI.Xaml.Media.ImageSource?)GetValue(IconProperty);
        set => SetValue(IconProperty, value);
    }

    /// <summary>The card icon's edge in DIPs, from the <c>Wm.IconSize.*</c> tokens.</summary>
    public double IconSize
    {
        get => (double)GetValue(IconSizeProperty);
        set => SetValue(IconSizeProperty, value);
    }

    /// <summary>True while the live window is drawn over the element.</summary>
    public bool Live
    {
        get => (bool)GetValue(LiveProperty);
        set => SetValue(LiveProperty, value);
    }

    public string Size
    {
        get => (string)GetValue(SizeProperty);
        set => SetValue(SizeProperty, value);
    }

    protected override void OnApplyTemplate()
    {
        base.OnApplyTemplate();
        UpdateState();
    }

    /// <summary>The preferred size, shrunk with its aspect kept when the slot offered is smaller.</summary>
    protected override Windows.Foundation.Size MeasureOverride(Windows.Foundation.Size availableSize)
    {
        var (width, height) = ThumbnailPolicy.Fit(_preferredWidth, _preferredHeight, availableSize.Width, availableSize.Height);
        base.MeasureOverride(new Windows.Foundation.Size(width, height));
        return new Windows.Foundation.Size(width, height);
    }

    private void Prefer(ref double field, double value)
    {
        if (field != value)
        {
            field = value;
            InvalidateMeasure();
        }
    }

    private void UpdateState() => VisualStateManager.GoToState(this, Live ? "Live" : "Card", useTransitions: false);

    private double _preferredWidth;
    private double _preferredHeight;
}

/// <summary>
/// A <c>Stack</c> element. Its template must hold a <see cref="WmFitPanel"/> or <see cref="StackPanel"/> named <c>PART_Items</c>;
/// the children are placed there whenever the template is applied.
/// </summary>
public sealed partial class WmStack : Control
{
    public const string ItemsPart = "PART_Items";

    public static readonly DependencyProperty OrientationProperty =
        DependencyProperty.Register(nameof(Orientation), typeof(Orientation), typeof(WmStack),
            new PropertyMetadata(Orientation.Horizontal, (d, _) => ((WmStack)d).UpdateOrientation()));

    private Panel? _items;

    public WmStack()
    {
        DefaultStyleKey = typeof(WmStack);
        IsTabStop = false;
    }

    public Orientation Orientation
    {
        get => (Orientation)GetValue(OrientationProperty);
        set => SetValue(OrientationProperty, value);
    }

    public IList<UIElement> Children { get; } = [];

    protected override void OnApplyTemplate()
    {
        base.OnApplyTemplate();
        _items?.Children.Clear();
        _items = GetTemplateChild(ItemsPart) as Panel;
        if (_items is null)
        {
            return;
        }

        foreach (var child in Children)
        {
            _items.Children.Add(child);
        }

        UpdateOrientation();
    }

    private void UpdateOrientation()
    {
        switch (_items)
        {
            case WmFitPanel fit:
                fit.Orientation = Orientation;
                break;
            case StackPanel stack:
                stack.Orientation = Orientation;
                break;
        }
    }
}

/// <summary>
/// A <c>List</c> element: one element per item, in the items' order. Its template must hold a
/// <see cref="WmFitPanel"/> or <see cref="StackPanel"/> named <c>PART_Items</c>. <see cref="SetItems"/> moves the panel's children
/// into the given order, so an item element that is kept is not rebuilt.
/// </summary>
public sealed partial class WmList : Control
{
    public const string ItemsPart = "PART_Items";

    public static readonly DependencyProperty OrientationProperty =
        DependencyProperty.Register(nameof(Orientation), typeof(Orientation), typeof(WmList),
            new PropertyMetadata(Orientation.Horizontal, (d, _) => ((WmList)d).UpdateOrientation()));

    private readonly List<UIElement> _children = [];
    private Panel? _items;

    public WmList()
    {
        DefaultStyleKey = typeof(WmList);
        IsTabStop = false;
    }

    public Orientation Orientation
    {
        get => (Orientation)GetValue(OrientationProperty);
        set => SetValue(OrientationProperty, value);
    }

    /// <summary>The item elements, in order.</summary>
    public IReadOnlyList<UIElement> Children => _children;

    public void SetItems(IReadOnlyList<UIElement> children)
    {
        _children.Clear();
        _children.AddRange(children);
        Place();
    }

    protected override void OnApplyTemplate()
    {
        base.OnApplyTemplate();
        _items?.Children.Clear();
        _items = GetTemplateChild(ItemsPart) as Panel;
        Place();
        UpdateOrientation();
    }

    private void Place()
    {
        if (_items is null)
        {
            return;
        }

        for (var i = 0; i < _children.Count; i++)
        {
            var child = _children[i];
            var at = _items.Children.IndexOf(child);
            if (at == i)
            {
                continue;
            }

            if (at >= 0)
            {
                _items.Children.RemoveAt(at);
            }

            _items.Children.Insert(i, child);
        }

        while (_items.Children.Count > _children.Count)
        {
            _items.Children.RemoveAt(_items.Children.Count - 1);
        }
    }

    private void UpdateOrientation()
    {
        switch (_items)
        {
            case WmFitPanel fit:
                fit.Orientation = Orientation;
                break;
            case StackPanel stack:
                stack.Orientation = Orientation;
                break;
        }
    }
}

/// <summary>A <c>Spacer</c> element. <see cref="Flex"/> asks the template to take the free space.</summary>
public sealed partial class WmSpacer : Control
{
    public static readonly DependencyProperty FlexProperty =
        DependencyProperty.Register(nameof(Flex), typeof(bool), typeof(WmSpacer), new PropertyMetadata(false));

    public WmSpacer()
    {
        DefaultStyleKey = typeof(WmSpacer);
        IsTabStop = false;
    }

    public bool Flex
    {
        get => (bool)GetValue(FlexProperty);
        set => SetValue(FlexProperty, value);
    }
}

/// <summary>A <c>Separator</c> element.</summary>
public sealed partial class WmSeparator : Control
{
    public WmSeparator()
    {
        DefaultStyleKey = typeof(WmSeparator);
        IsTabStop = false;
    }
}

/// <summary>
/// A <c>Button</c> element. Besides <c>CommonStates</c> and <c>FocusStates</c>, the template gets
/// <c>ActiveStates</c> (<c>Inactive</c>, <c>Active</c>), <c>AttentionStates</c> (<c>Calm</c>,
/// <c>Attention</c>) and, as an item of a single-selection List, <c>SelectionStates</c>
/// (<c>Unselected</c>, <c>Selected</c>). Restyled through <c>Wm.Element.Button</c>.
/// </summary>
public sealed partial class WmButton : Button
{
    public static readonly DependencyProperty LabelProperty =
        DependencyProperty.Register(nameof(Label), typeof(string), typeof(WmButton), new PropertyMetadata(string.Empty));

    public static readonly DependencyProperty IconProperty =
        DependencyProperty.Register(nameof(Icon), typeof(Microsoft.UI.Xaml.Media.ImageSource), typeof(WmButton), new PropertyMetadata(null));

    public static readonly DependencyProperty IconNameProperty =
        DependencyProperty.Register(nameof(IconName), typeof(string), typeof(WmButton), new PropertyMetadata(string.Empty));

    public static readonly DependencyProperty ActiveProperty =
        DependencyProperty.Register(nameof(Active), typeof(bool), typeof(WmButton),
            new PropertyMetadata(false, (d, _) => ((WmButton)d).UpdateStates()));

    public static readonly DependencyProperty AttentionProperty =
        DependencyProperty.Register(nameof(Attention), typeof(bool), typeof(WmButton),
            new PropertyMetadata(false, (d, _) => ((WmButton)d).UpdateStates()));

    public static readonly DependencyProperty BadgeProperty =
        DependencyProperty.Register(nameof(Badge), typeof(string), typeof(WmButton), new PropertyMetadata(string.Empty));

    public static readonly DependencyProperty SelectedProperty =
        DependencyProperty.Register(nameof(Selected), typeof(bool), typeof(WmButton),
            new PropertyMetadata(false, (d, _) => ((WmButton)d).UpdateStates()));

    public WmButton() => DefaultStyleKey = typeof(WmButton);

    public string Label
    {
        get => (string)GetValue(LabelProperty);
        set => SetValue(LabelProperty, value);
    }

    public Microsoft.UI.Xaml.Media.ImageSource? Icon
    {
        get => (Microsoft.UI.Xaml.Media.ImageSource?)GetValue(IconProperty);
        set => SetValue(IconProperty, value);
    }

    public string IconName
    {
        get => (string)GetValue(IconNameProperty);
        set => SetValue(IconNameProperty, value);
    }

    public bool Active
    {
        get => (bool)GetValue(ActiveProperty);
        set => SetValue(ActiveProperty, value);
    }

    public bool Attention
    {
        get => (bool)GetValue(AttentionProperty);
        set => SetValue(AttentionProperty, value);
    }

    public string Badge
    {
        get => (string)GetValue(BadgeProperty);
        set => SetValue(BadgeProperty, value);
    }

    /// <summary>Whether this is the selected item of a single-selection List.</summary>
    public bool Selected
    {
        get => (bool)GetValue(SelectedProperty);
        set => SetValue(SelectedProperty, value);
    }

    protected override void OnApplyTemplate()
    {
        base.OnApplyTemplate();
        UpdateStates();
    }

    private void UpdateStates()
    {
        VisualStateManager.GoToState(this, Active ? "Active" : "Inactive", useTransitions: false);
        VisualStateManager.GoToState(this, Attention ? "Attention" : "Calm", useTransitions: false);
        VisualStateManager.GoToState(this, Selected ? "Selected" : "Unselected", useTransitions: false);
    }
}

/// <summary>
/// A <c>Toggle</c> element: a button whose <see cref="Checked"/> shows as the <c>Active</c> state. It
/// never flips itself; the plugin's state decides. Restyled through <c>Wm.Element.Toggle</c>.
/// </summary>
public sealed partial class WmToggle : Button
{
    public static readonly DependencyProperty LabelProperty =
        DependencyProperty.Register(nameof(Label), typeof(string), typeof(WmToggle), new PropertyMetadata(string.Empty));

    public static readonly DependencyProperty IconProperty =
        DependencyProperty.Register(nameof(Icon), typeof(Microsoft.UI.Xaml.Media.ImageSource), typeof(WmToggle), new PropertyMetadata(null));

    public static readonly DependencyProperty IconNameProperty =
        DependencyProperty.Register(nameof(IconName), typeof(string), typeof(WmToggle), new PropertyMetadata(string.Empty));

    public static readonly DependencyProperty CheckedProperty =
        DependencyProperty.Register(nameof(Checked), typeof(bool), typeof(WmToggle),
            new PropertyMetadata(false, (d, _) => ((WmToggle)d).UpdateStates()));

    public WmToggle() => DefaultStyleKey = typeof(WmToggle);

    public string Label
    {
        get => (string)GetValue(LabelProperty);
        set => SetValue(LabelProperty, value);
    }

    public Microsoft.UI.Xaml.Media.ImageSource? Icon
    {
        get => (Microsoft.UI.Xaml.Media.ImageSource?)GetValue(IconProperty);
        set => SetValue(IconProperty, value);
    }

    public string IconName
    {
        get => (string)GetValue(IconNameProperty);
        set => SetValue(IconNameProperty, value);
    }

    public bool Checked
    {
        get => (bool)GetValue(CheckedProperty);
        set => SetValue(CheckedProperty, value);
    }

    protected override void OnApplyTemplate()
    {
        base.OnApplyTemplate();
        UpdateStates();
    }

    private void UpdateStates()
    {
        VisualStateManager.GoToState(this, Checked ? "Active" : "Inactive", useTransitions: false);
        VisualStateManager.GoToState(this, "Calm", useTransitions: false);
    }
}

/// <summary>
/// A <c>Slider</c> element over 0..1. <see cref="Committed"/> fires with the value when the pointer lets
/// go, and when an arrow key, Home or End moves it (by <see cref="Step"/>). A value from the plugin's
/// state is shown through <see cref="Apply"/>, which never fires it and waits while a drag is under way.
/// Uses the platform slider template unless <c>Wm.Element.Slider</c> restyles it.
/// </summary>
public sealed partial class WmSlider : Slider
{
    public const double DefaultStep = 0.05;

    private bool _dragging;

    public WmSlider()
    {
        Minimum = 0;
        Maximum = 1;
        Step = DefaultStep;
        LargeChange = 0.1;
        IsThumbToolTipEnabled = false;
        // The slider marks its own pointer input handled, so these are heard even then.
        AddHandler(PointerPressedEvent, new Microsoft.UI.Xaml.Input.PointerEventHandler((_, _) => _dragging = true), handledEventsToo: true);
        AddHandler(PointerReleasedEvent, new Microsoft.UI.Xaml.Input.PointerEventHandler((_, _) => Release()), handledEventsToo: true);
        AddHandler(PointerCaptureLostEvent, new Microsoft.UI.Xaml.Input.PointerEventHandler((_, _) => Release()), handledEventsToo: true);
        PreviewKeyDown += OnPreviewKeyDown;
    }

    /// <summary>Raised with the value the user moved it to.</summary>
    public event EventHandler<double>? Committed;

    /// <summary>What an arrow key moves; anything outside (0, 1] is the default.</summary>
    public double Step
    {
        get => SmallChange;
        set
        {
            var step = value > 0 && value <= 1 ? value : DefaultStep;
            SmallChange = step;
            StepFrequency = step;
        }
    }

    public void Apply(double value)
    {
        if (!_dragging)
        {
            Value = Math.Clamp(value, 0, 1);
        }
    }

    private void Release()
    {
        if (_dragging)
        {
            _dragging = false;
            Committed?.Invoke(this, Value);
        }
    }

    private void OnPreviewKeyDown(object sender, Microsoft.UI.Xaml.Input.KeyRoutedEventArgs e)
    {
        double? next = e.Key switch
        {
            Windows.System.VirtualKey.Left or Windows.System.VirtualKey.Down => Value - Step,
            Windows.System.VirtualKey.Right or Windows.System.VirtualKey.Up => Value + Step,
            Windows.System.VirtualKey.Home => 0,
            Windows.System.VirtualKey.End => 1,
            _ => null,
        };
        if (next is not { } target)
        {
            return;
        }

        e.Handled = true;
        // Whole steps, so repeated presses land on the same values whatever the start.
        Value = Math.Clamp(Math.Round(target / Step) * Step, 0, 1);
        Committed?.Invoke(this, Value);
    }
}

/// <summary>
/// A <c>TextInput</c> element. An edit is reported through <see cref="Edited"/> once typing pauses for
/// <see cref="Debounce"/>. A value from the plugin's state is shown through <see cref="Apply"/> only
/// while no edit is pending, so it never overwrites what is being typed. Up and Down raise
/// <see cref="Navigate"/>; Enter raises <see cref="Submit"/>. Uses the platform text box template unless
/// <c>Wm.Element.TextInput</c> restyles it.
/// </summary>
public sealed partial class WmTextInput : TextBox
{
    public static readonly TimeSpan Debounce = TimeSpan.FromMilliseconds(150);

    private Microsoft.UI.Dispatching.DispatcherQueueTimer? _timer;
    private string _known = string.Empty;

    public WmTextInput()
    {
        TextChanged += (_, _) => OnTextChanged();
        PreviewKeyDown += OnPreviewKeyDown;
    }

    /// <summary>Raised with the text once typing pauses.</summary>
    public event EventHandler<string>? Edited;

    /// <summary>Raised with -1 for Up and +1 for Down.</summary>
    public event EventHandler<int>? Navigate;

    public event EventHandler? Submit;

    /// <summary>When <see cref="Edited"/> last fired, in Unix milliseconds; for timing checks.</summary>
    public long EditedAtUtcMs { get; private set; }

    /// <summary>Shows <paramref name="text"/> unless an edit is still pending or the text is already shown.</summary>
    public void Apply(string text)
    {
        if (_timer?.IsRunning == true || text == Text)
        {
            _known = Text;
            return;
        }

        _known = text;
        Text = text;
        SelectionStart = text.Length;
    }

    private void OnTextChanged()
    {
        // TextChanged arrives after the fact, so a value set through Apply is recognised by its text.
        if (Text == _known && _timer?.IsRunning != true)
        {
            return;
        }

        _timer ??= CreateTimer();
        _timer.Stop();
        _timer.Start();
    }

    private Microsoft.UI.Dispatching.DispatcherQueueTimer CreateTimer()
    {
        var timer = DispatcherQueue.CreateTimer();
        timer.Interval = Debounce;
        timer.IsRepeating = false;
        timer.Tick += (_, _) => Flush();
        return timer;
    }

    private void Flush()
    {
        _timer?.Stop();
        if (Text == _known)
        {
            return;
        }

        _known = Text;
        EditedAtUtcMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        Edited?.Invoke(this, Text);
    }

    private void OnPreviewKeyDown(object sender, Microsoft.UI.Xaml.Input.KeyRoutedEventArgs e)
    {
        switch (e.Key)
        {
            case Windows.System.VirtualKey.Up:
                Navigate?.Invoke(this, -1);
                e.Handled = true;
                break;
            case Windows.System.VirtualKey.Down:
                Navigate?.Invoke(this, 1);
                e.Handled = true;
                break;
            case Windows.System.VirtualKey.Enter:
                Submit?.Invoke(this, EventArgs.Empty);
                e.Handled = true;
                break;
        }
    }
}

/// <summary>
/// The frame of a popup window around a plugin's popup view. <c>OpenStates</c>: <c>Opening</c>,
/// <c>Open</c>, <c>Closing</c>. Restyled through <c>Wm.Popup</c>.
/// </summary>
public sealed partial class WmPopup : ContentControl
{
    public WmPopup()
    {
        DefaultStyleKey = typeof(WmPopup);
        IsTabStop = false;
    }

    protected override void OnApplyTemplate()
    {
        base.OnApplyTemplate();
        VisualStateManager.GoToState(this, "Open", useTransitions: false);
    }
}

/// <summary>A short message shown next to an element when its action fails. Restyled through <c>Wm.Notice</c>.</summary>
public sealed partial class WmNotice : Control
{
    public static readonly DependencyProperty MessageProperty =
        DependencyProperty.Register(nameof(Message), typeof(string), typeof(WmNotice), new PropertyMetadata(string.Empty));

    public WmNotice()
    {
        DefaultStyleKey = typeof(WmNotice);
        IsTabStop = false;
    }

    public string Message
    {
        get => (string)GetValue(MessageProperty);
        set => SetValue(MessageProperty, value);
    }
}
