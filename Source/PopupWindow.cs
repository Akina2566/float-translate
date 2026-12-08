using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Shell;
using Forms = System.Windows.Forms;

namespace FloatTranslate
{
    public sealed class PopupWindow : Window
    {
        private readonly Settings settings;
        private readonly string original;
        private byte[] image;
        private readonly ApiClient api;
        private CancellationTokenSource cancellation;
        private readonly Border frame, originalPanel, askPanel;
        private readonly TextBox output, askInput;
        private readonly TextBlock status, askError;
        private readonly ProgressBar progress;
        private readonly Button copy, retry, pin, close, showOriginal, autoSize, askToggle, askSend;
        private readonly ScrollViewer askScroll;
        private readonly StackPanel askTurns;
        private readonly List<ChatTurn> turns = new List<ChatTurn>();
        private CancellationTokenSource askCancellation;
        private bool closed, originalExpanded, userSized, asking;
        private HwndSource nativeSource;
        public event Action<HistoryEntry> Completed;

        public PopupWindow(Settings config, string text, byte[] screenshot, ApiClient client, Action showSettings)
        {
            settings = config.Copy(); original = text; image = screenshot; api = client;
            Title = "浮译"; Width = screenshot == null ? 400 : 440; Height = 220; MinWidth = 340; MinHeight = 200;
            WindowStyle = WindowStyle.None; ResizeMode = ResizeMode.CanResize; Topmost = true;
            ShowInTaskbar = false; ShowActivated = false;
            FontFamily = new FontFamily("Segoe UI, Microsoft YaHei UI"); Foreground = Brush("#202431"); Background = Brushes.White;
            // Native caption hit testing covers blank space as well as title text.
            WindowChrome.SetWindowChrome(this, new WindowChrome { CaptionHeight = 50,
                ResizeBorderThickness = new Thickness(6), GlassFrameThickness = new Thickness(0),
                CornerRadius = new CornerRadius(18), UseAeroCaptionButtons = false });
            frame = new Border { BorderBrush = Brush("#D9FFFFFF"), BorderThickness = new Thickness(1),
                Padding = new Thickness(18, 16, 18, 16), CornerRadius = new CornerRadius(18) }; Content = frame;
            var grid = new Grid(); frame.Child = grid;
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); grid.RowDefinitions.Add(new RowDefinition());
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            var header = new Grid { Height = 30, Margin = new Thickness(0, 0, 0, 14), Background = Brushes.Transparent, ToolTip = "拖动标题栏移动浮窗" };
            header.ColumnDefinitions.Add(new ColumnDefinition()); header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); grid.Children.Add(header);
            var brand = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center }; header.Children.Add(brand);
            var badge = new Border { Width = 26, Height = 26, CornerRadius = new CornerRadius(8), Background = Brush("#1F232C") };
            badge.Child = new TextBlock { Text = "译", Foreground = Brushes.White, FontSize = 14, FontWeight = FontWeights.SemiBold, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center }; brand.Children.Add(badge);
            var names = new StackPanel { Margin = new Thickness(9, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center };
            names.Children.Add(new TextBlock { Text = "浮译", FontSize = 12, FontWeight = FontWeights.SemiBold, Foreground = Brush("#202431") });
            names.Children.Add(new TextBlock { Text = screenshot == null ? "划词翻译" : "截图翻译", FontSize = 9, Foreground = Brush("#8794AA"), Margin = new Thickness(0, 1, 0, 0) }); brand.Children.Add(names);
            pin = IconButton("M4,2 L12,2 L11,8 L13,10 L3,10 L5,8 Z M8,10 L8,15", "取消置顶");
            pin.Foreground = Brush("#1F232C"); pin.Background = Brush("#121F232C"); pin.Margin = new Thickness(0, 0, 4, 0); Grid.SetColumn(pin, 1); header.Children.Add(pin);
            pin.Click += delegate { Topmost = !Topmost; pin.Foreground = Brush(Topmost ? "#1F232C" : "#8391A7"); pin.Background = Topmost ? Brush("#121F232C") : Brushes.Transparent; pin.ToolTip = Topmost ? "取消置顶" : "置顶"; };
            close = IconButton("M4,4 L12,12 M12,4 L4,12", "关闭"); close.Click += delegate { Close(); }; Grid.SetColumn(close, 2); header.Children.Add(close);
            WindowChrome.SetIsHitTestVisibleInChrome(pin, true); WindowChrome.SetIsHitTestVisibleInChrome(close, true);
            output = new TextBox { IsReadOnly = true, TextWrapping = TextWrapping.Wrap, AcceptsReturn = true, BorderThickness = new Thickness(0),
                Background = Brushes.Transparent, Padding = new Thickness(0), FontSize = 17, Foreground = Brush("#202431"),
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Margin = new Thickness(0, 0, 0, 10) }; Grid.SetRow(output, 1); grid.Children.Add(output);
            originalPanel = new Border { Background = Brush("#72F0F6FF"), CornerRadius = new CornerRadius(10), Padding = new Thickness(10), Margin = new Thickness(0, 0, 0, 12), Visibility = Visibility.Collapsed };
            originalPanel.Child = new TextBox { Text = text, IsReadOnly = true, TextWrapping = TextWrapping.Wrap, MaxHeight = 80,
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto, BorderThickness = new Thickness(0), Padding = new Thickness(0),
                Background = Brushes.Transparent, FontSize = 12, Foreground = Brush("#7C8595") }; Grid.SetRow(originalPanel, 2); grid.Children.Add(originalPanel);
            var footer = new StackPanel(); Grid.SetRow(footer, 3); grid.Children.Add(footer);
            askPanel = new Border { Margin = new Thickness(0, 0, 0, 10), Visibility = Visibility.Collapsed };
            var askStack = new StackPanel(); askPanel.Child = askStack;
            askScroll = new ScrollViewer { MaxHeight = 240, Visibility = Visibility.Collapsed, Margin = new Thickness(0, 0, 0, 8), VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            askTurns = new StackPanel(); askScroll.Content = askTurns; askStack.Children.Add(askScroll);
            var askRow = new Grid(); askRow.ColumnDefinitions.Add(new ColumnDefinition()); askRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var askField = new Grid(); Grid.SetColumn(askField, 0); askRow.Children.Add(askField);
            askInput = new TextBox { FontSize = 13, Height = 34, Padding = new Thickness(10, 6, 10, 6), VerticalContentAlignment = VerticalAlignment.Center, BorderBrush = Brush("#DCE4F0") };
            var askPlaceholder = new TextBlock { Text = "追问这句话的含义、语法或用词…", FontSize = 12, Foreground = Brush("#9AA6B8"), Margin = new Thickness(11, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false };
            askInput.TextChanged += delegate { askPlaceholder.Visibility = askInput.Text.Length == 0 ? Visibility.Visible : Visibility.Collapsed; };
            askInput.KeyDown += async delegate(object sender, KeyEventArgs e) {
                if (e.Key == Key.Enter) { e.Handled = true; await SendQuestion(); }
                else if (e.Key == Key.Escape) { e.Handled = true; ToggleAsk(); }
            };
            askField.Children.Add(askInput); askField.Children.Add(askPlaceholder);
            askSend = new Button { Style = (Style)Application.Current.FindResource("PopupPrimaryButton"), Content = ButtonLabel("发送", 11), Height = 34, MinWidth = 64, Padding = new Thickness(15, 0, 15, 0), Margin = new Thickness(8, 0, 0, 0) };
            askSend.Click += async delegate { await SendQuestion(); }; Grid.SetColumn(askSend, 1); askRow.Children.Add(askSend);
            askStack.Children.Add(askRow);
            askError = new TextBlock { Foreground = Brush("#B04A3A"), FontSize = 12, Margin = new Thickness(0, 8, 0, 0), Visibility = Visibility.Collapsed };
            askStack.Children.Add(askError);
            footer.Children.Add(askPanel);
            progress = new ProgressBar { Height = 2, IsIndeterminate = true, Foreground = Brush("#1F232C"), Background = Brush("#E3E6EB"), Margin = new Thickness(0, 0, 0, 7) }; footer.Children.Add(progress);
            status = new TextBlock { Text = "正在翻译…", FontSize = 10, Foreground = Brush("#8B98AB"), Margin = new Thickness(0, 0, 0, 8),
                TextTrimming = TextTrimming.CharacterEllipsis, TextWrapping = TextWrapping.NoWrap }; footer.Children.Add(status);
            var buttons = new Grid(); buttons.ColumnDefinitions.Add(new ColumnDefinition()); buttons.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            buttons.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto }); footer.Children.Add(buttons);
            var left = new StackPanel { Orientation = Orientation.Horizontal, VerticalAlignment = VerticalAlignment.Center }; buttons.Children.Add(left);
            showOriginal = TextButton("原文 ⌄"); showOriginal.Foreground = Brush("#7C8595"); showOriginal.Margin = new Thickness(0, 0, 14, 0); showOriginal.Visibility = screenshot == null ? Visibility.Visible : Visibility.Collapsed;
            showOriginal.Click += delegate { originalExpanded = !originalExpanded; originalPanel.Visibility = originalExpanded ? Visibility.Visible : Visibility.Collapsed;
                ((TextBlock)showOriginal.Content).Text = originalExpanded ? "原文 ⌃" : "原文 ⌄"; FitContent(); }; left.Children.Add(showOriginal);
            askToggle = TextButton("追问"); askToggle.Margin = new Thickness(0, 0, 14, 0); askToggle.Visibility = Visibility.Collapsed;
            askToggle.ToolTip = "针对这句话向模型追问"; askToggle.Click += delegate { ToggleAsk(); }; left.Children.Add(askToggle);
            var main = TextButton("设置"); main.Click += delegate { showSettings(); }; left.Children.Add(main);
            autoSize = TextButton("自适应"); autoSize.Margin = new Thickness(14, 0, 0, 0); autoSize.Visibility = Visibility.Collapsed;
            autoSize.ToolTip = "恢复按文本长度自动调整窗口大小";
            autoSize.Click += delegate { RestoreAutomaticSize(); }; left.Children.Add(autoSize);
            retry = TextButton("重试"); retry.Margin = new Thickness(0, 0, 12, 0); retry.Visibility = Visibility.Collapsed;
            retry.Click += async delegate { await Translate(); }; Grid.SetColumn(retry, 1); buttons.Children.Add(retry);
            copy = new Button { Style = (Style)Application.Current.FindResource("PopupPrimaryButton"), Content = ButtonLabel("复制译文", 11), Height = 30, Padding = new Thickness(13, 0, 13, 0), IsEnabled = false };
            copy.Click += delegate { try { Clipboard.SetText(output.Text); status.Text = "已复制"; } catch { status.Text = "剪贴板正忙，请稍后重试。"; } }; Grid.SetColumn(copy, 2); buttons.Children.Add(copy);
            var grip = new ResizeGrip { Width = 16, Height = 16, HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, -10, -10),
                Style = (Style)Application.Current.FindResource("PopupResizeGrip"), Cursor = Cursors.SizeNWSE,
                ToolTip = "拖动这里或窗口边缘调整大小" };
            WindowChrome.SetResizeGripDirection(grip, ResizeGripDirection.BottomRight); Grid.SetRowSpan(grip, 4); grid.Children.Add(grip);
            KeyDown += delegate(object sender, KeyEventArgs e) { if (e.Key == Key.Escape) Close(); };
            ApplyAppearance(settings); FitContent(); SourceInitialized += delegate {
                nativeSource = HwndSource.FromHwnd(new WindowInteropHelper(this).Handle); nativeSource.AddHook(SizeHook);
                ApplyAppearance(settings); FitContent(); PlaceNearCursor();
            };
            Loaded += delegate { ApplyAppearance(settings); Native.RoundWindow(this); Native.POINT mouse; Native.GetCursorPos(out mouse);
                var work = Forms.Screen.FromPoint(new System.Drawing.Point(mouse.X, mouse.Y)).WorkingArea;
                Native.RECT bounds; Native.GetWindowRect(new WindowInteropHelper(this).Handle, out bounds); int width = bounds.Right - bounds.Left, height = bounds.Bottom - bounds.Top;
                int x = Math.Max(work.Left, Math.Min(mouse.X + 18, work.Right - width)); int y = Math.Max(work.Top, Math.Min(mouse.Y + 20, work.Bottom - height));
                Native.SetWindowPos(new WindowInteropHelper(this).Handle, new IntPtr(-1), x, y, 0, 0, 0x0001 | 0x0010); FitContent(); };
            Closed += delegate { closed = true; if (nativeSource != null) nativeSource.RemoveHook(SizeHook); if (cancellation != null) cancellation.Cancel(); if (askCancellation != null) askCancellation.Cancel(); image = null; };
        }
        private static SolidColorBrush Brush(string value) { return (SolidColorBrush)new BrushConverter().ConvertFromString(value); }
        private static TextBlock ButtonLabel(string text, double size)
        {
            var label = new TextBlock { Text = text, FontSize = size, VerticalAlignment = VerticalAlignment.Center };
            label.SetBinding(TextBlock.ForegroundProperty, new System.Windows.Data.Binding("Foreground") { RelativeSource = new System.Windows.Data.RelativeSource(System.Windows.Data.RelativeSourceMode.FindAncestor, typeof(Button), 1) }); return label;
        }
        private static Button IconButton(string geometry, string hint)
        {
            var icon = new Path { Data = Geometry.Parse(geometry), Width = 14, Height = 14, Stretch = Stretch.Uniform, StrokeThickness = 1.4,
                StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round, StrokeLineJoin = PenLineJoin.Round };
            icon.SetBinding(Path.StrokeProperty, new System.Windows.Data.Binding("Foreground") { RelativeSource = new System.Windows.Data.RelativeSource(System.Windows.Data.RelativeSourceMode.FindAncestor, typeof(Button), 1) });
            return new Button { Content = icon, Width = 28, Height = 28, Padding = new Thickness(0), Foreground = Brush("#8794A8"), Style = (Style)Application.Current.FindResource("PopupIconButton"), ToolTip = hint };
        }
        private static Button TextButton(string text) { return new Button { Content = ButtonLabel(text, 11), Style = (Style)Application.Current.FindResource("PopupTextButton"), Height = 28, Padding = new Thickness(0), Foreground = Brush("#1F232C") }; }
        private IntPtr SizeHook(IntPtr hwnd, int message, IntPtr wParam, IntPtr lParam, ref bool handled)
        {
            if (message == 0x0214) { userSized = true; autoSize.Visibility = Visibility.Visible; }
            if (message == 0x0232 || message == 0x02E0 || message == 0x007E)
                Dispatcher.BeginInvoke(new Action(delegate { if (!closed) FitContent(); }));
            return IntPtr.Zero;
        }
        public void RestoreAutomaticSize() { userSized = false; autoSize.Visibility = Visibility.Collapsed; FitContent(); }
        public async Task Translate()
        {
            if (closed) return;
            if (cancellation != null) { cancellation.Cancel(); cancellation.Dispose(); } cancellation = new CancellationTokenSource();
            ResetConversation();
            copy.IsEnabled = false; retry.Visibility = Visibility.Collapsed; progress.Visibility = Visibility.Visible; output.Text = ""; output.FontSize = 17; status.Text = "正在翻译为" + settings.TargetLanguage + "…"; FitContent();
            var watch = Stopwatch.StartNew();
            try { string result = await api.TranslateAsync(settings, original, image, cancellation.Token); if (closed) return;
                output.Text = result; copy.IsEnabled = true; askToggle.Visibility = Visibility.Visible; string model = image != null && !string.IsNullOrWhiteSpace(settings.VisionModel) ? settings.VisionModel : settings.Model;
                status.Text = settings.TargetLanguage + " · " + watch.Elapsed.TotalSeconds.ToString("0.0") + " 秒";
                if (Completed != null) Completed(new HistoryEntry { Source = original, Translation = result, Model = model, Target = settings.TargetLanguage, Time = DateTime.Now }); }
            catch (OperationCanceledException) { if (!closed) status.Text = "翻译已取消"; }
            catch (Exception error) { if (!closed) { status.Text = "翻译未完成"; output.Text = error.Message; output.FontSize = 14; retry.Visibility = Visibility.Visible; } }
            finally { if (!closed) { progress.Visibility = Visibility.Collapsed; FitContent(); } }
        }
        public void ApplyAppearance(Settings config)
        {
            bool initialized = new WindowInteropHelper(this).Handle != IntPtr.Zero;
            bool acrylic = initialized ? Native.SetAcrylic(this, config.GlassEffect) : config.GlassEffect;
            // A bright local tint keeps the popup readable over dark desktops.
            double transparency = Math.Max(15, Math.Min(70, config.GlassTransparency));
            byte alpha = acrylic ? (byte)Math.Round(255 * (0.96 - transparency * 0.0018)) : (byte)255;
            var surface = new LinearGradientBrush(); surface.StartPoint = new Point(0, 0); surface.EndPoint = new Point(1, 1);
            surface.GradientStops.Add(new GradientStop(Color.FromArgb(alpha, 255, 255, 255), 0)); surface.GradientStops.Add(new GradientStop(Color.FromArgb(alpha, 245, 250, 255), 1)); frame.Background = surface;
        }
        private void FitContent()
        {
            Size available = AvailableSize();
            MinWidth = Math.Min(340, available.Width); MinHeight = Math.Min(200, available.Height);
            MaxWidth = available.Width; MaxHeight = available.Height;
            if (!userSized) {
                string visibleText = string.IsNullOrEmpty(output.Text) ? (image == null ? original : "") : output.Text;
                double desiredWidth = Math.Max(PreferredWidth(original), PreferredWidth(visibleText));
                if (image != null) desiredWidth = Math.Max(440, desiredWidth);
                Width = Math.Max(MinWidth, Math.Min(available.Width, desiredWidth));
                var text = new TextBlock { Text = visibleText, FontFamily = output.FontFamily, FontSize = output.FontSize, TextWrapping = TextWrapping.Wrap };
                // Match the text viewport, including room for a scrollbar, and
                // measure paragraphs rather than guessing height from raw count.
                text.Measure(new Size(Math.Max(1, Width - 56), double.PositiveInfinity));
                if (originalExpanded) originalPanel.Measure(new Size(Math.Max(1, Width - 38), double.PositiveInfinity));
                double askHeight = 0;
                if (askPanel.Visibility == Visibility.Visible) { askPanel.Measure(new Size(Math.Max(1, Width - 36), double.PositiveInfinity)); askHeight = askPanel.DesiredSize.Height + askPanel.Margin.Bottom; }
                double desiredHeight = text.DesiredSize.Height + 158 + askHeight + (originalExpanded ? originalPanel.DesiredSize.Height : 0);
                Height = Math.Max(Math.Min(220, available.Height), Math.Min(Math.Min(820, available.Height), desiredHeight));
            }
            if (new WindowInteropHelper(this).Handle != IntPtr.Zero) Dispatcher.BeginInvoke(new Action(delegate { if (closed) return;
                IntPtr handle = new WindowInteropHelper(this).Handle; Native.RECT rect; Native.GetWindowRect(handle, out rect);
                var work = Forms.Screen.FromRectangle(new System.Drawing.Rectangle(rect.Left, rect.Top, rect.Right - rect.Left, rect.Bottom - rect.Top)).WorkingArea;
                int x = Math.Max(work.Left, Math.Min(rect.Left, work.Right - (rect.Right - rect.Left))); int y = Math.Max(work.Top, Math.Min(rect.Top, work.Bottom - (rect.Bottom - rect.Top)));
                Native.SetWindowPos(handle, IntPtr.Zero, x, y, 0, 0, 0x0001 | 0x0004 | 0x0010); }));
        }
        private void ResetConversation()
        {
            turns.Clear(); askTurns.Children.Clear(); askScroll.Visibility = Visibility.Collapsed;
            askPanel.Visibility = Visibility.Collapsed; askToggle.Visibility = Visibility.Collapsed;
            ((TextBlock)askToggle.Content).Text = "追问";
            askError.Visibility = Visibility.Collapsed; askError.Text = "";
            askInput.Clear();
        }
        private void ToggleAsk()
        {
            bool show = askPanel.Visibility != Visibility.Visible;
            askPanel.Visibility = show ? Visibility.Visible : Visibility.Collapsed;
            ((TextBlock)askToggle.Content).Text = show ? "收起" : "追问";
            FitContent();
            if (show) askInput.Focus();
        }
        private async Task SendQuestion()
        {
            if (asking || closed) return;
            string question = askInput.Text.Trim();
            if (question.Length == 0) { askInput.Focus(); return; }
            if (question.Length > 2000) { askError.Text = "问题太长，请精简到 2000 字以内。"; askError.Visibility = Visibility.Visible; FitContent(); return; }
            asking = true; askInput.IsEnabled = false; askSend.IsEnabled = false; askSend.Content = ButtonLabel("思考中…", 11);
            askError.Visibility = Visibility.Collapsed; askError.Text = "";
            askCancellation = new CancellationTokenSource();
            try
            {
                string answer = await api.AskAsync(settings, original, output.Text, image, turns, question, askCancellation.Token);
                if (closed) return;
                turns.Add(new ChatTurn { Question = question, Answer = answer });
                if (turns.Count > 30) turns.RemoveAt(0);
                AddTurnVisual(question, answer);
                askScroll.Visibility = Visibility.Visible; askInput.Clear(); ScrollToEnd(); FitContent();
            }
            catch (OperationCanceledException) { if (!closed) { askError.Text = "追问已取消。"; askError.Visibility = Visibility.Visible; askInput.Text = question; FitContent(); } }
            catch (Exception error) { if (!closed) { askError.Text = error.Message; askError.Visibility = Visibility.Visible; askInput.Text = question; FitContent(); } }
            finally
            {
                if (askCancellation != null) { askCancellation.Dispose(); askCancellation = null; }
                asking = false;
                if (!closed) { askInput.IsEnabled = true; askSend.IsEnabled = true; askSend.Content = ButtonLabel("发送", 11); if (askPanel.Visibility == Visibility.Visible) askInput.Focus(); }
            }
        }
        private void AddTurnVisual(string question, string answer)
        {
            var block = new StackPanel { Margin = new Thickness(0, 0, 0, 12) };
            block.Children.Add(new Border { Background = Brush("#141F232C"), CornerRadius = new CornerRadius(8), Padding = new Thickness(9, 6, 9, 6),
                HorizontalAlignment = HorizontalAlignment.Right, Child = new TextBlock { Text = question, FontSize = 12.5, Foreground = Brush("#37404D"), TextWrapping = TextWrapping.Wrap } });
            block.Children.Add(new TextBox { Text = answer, IsReadOnly = true, AcceptsReturn = true, BorderThickness = new Thickness(0),
                Background = Brushes.Transparent, Padding = new Thickness(0), FontSize = 14, Foreground = Brush("#2B2F38"), TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(2, 7, 0, 0), VerticalScrollBarVisibility = ScrollBarVisibility.Disabled });
            askTurns.Children.Add(block);
        }
        private void ScrollToEnd()
        {
            Dispatcher.BeginInvoke(new Action(delegate { if (!closed) askScroll.ScrollToEnd(); }));
        }
        private void PlaceNearCursor()
        {
            IntPtr handle = new WindowInteropHelper(this).Handle;
            if (handle == IntPtr.Zero) return;
            Native.POINT mouse; Native.GetCursorPos(out mouse);
            var work = Forms.Screen.FromPoint(new System.Drawing.Point(mouse.X, mouse.Y)).WorkingArea;
            double scale = Native.DisplayScale(IntPtr.Zero, mouse);
            int width = (int)Math.Ceiling(Width * scale), height = (int)Math.Ceiling(Height * scale);
            int x = Math.Max(work.Left, Math.Min(mouse.X + 18, work.Right - width));
            int y = Math.Max(work.Top, Math.Min(mouse.Y + 20, work.Bottom - height));
            Native.SetWindowPos(handle, new IntPtr(-1), x, y, 0, 0, 0x0001 | 0x0010);
        }
        public static double PreferredWidth(string value)
        {
            double units = 0;
            foreach (char character in value ?? "") units += character == '\n' ? 16 : (character <= 0x7f ? .55 : 1);
            return units <= 80 ? 400 : units <= 300 ? 500 : units <= 900 ? 620 : 740;
        }
        private Size AvailableSize()
        {
            IntPtr handle = new WindowInteropHelper(this).Handle; Native.POINT mouse; Native.GetCursorPos(out mouse);
            var screen = handle == IntPtr.Zero ? Forms.Screen.FromPoint(new System.Drawing.Point(mouse.X, mouse.Y)) : Forms.Screen.FromHandle(handle);
            double scale = Native.DisplayScale(handle, mouse);
            return new Size(Math.Max(240, screen.WorkingArea.Width / scale - 32), Math.Max(160, screen.WorkingArea.Height / scale - 32));
        }
        public int NativeHitTest(Point point) { Point screen = PointToScreen(point); int packed = ((int)screen.X & 0xffff) | (((int)screen.Y & 0xffff) << 16); return Native.SendMessage(new WindowInteropHelper(this).Handle, 0x0084, IntPtr.Zero, new IntPtr(packed)).ToInt32(); }
        public Point CloseButtonCenter() { return close.TranslatePoint(new Point(close.ActualWidth / 2, close.ActualHeight / 2), this); }
        public void ShowNotice(string message) { originalPanel.Visibility = Visibility.Collapsed; showOriginal.Visibility = Visibility.Collapsed; askToggle.Visibility = Visibility.Collapsed; askPanel.Visibility = Visibility.Collapsed; output.Text = message; output.FontSize = 14; progress.Visibility = Visibility.Collapsed; status.Text = "需要设置"; copy.Visibility = Visibility.Collapsed; FitContent(); }
        public void PreviewResult(string result) { output.Text = result; copy.IsEnabled = true; askToggle.Visibility = Visibility.Visible; progress.Visibility = Visibility.Collapsed; status.Text = "界面预览 · 示例译文"; FitContent(); }
        public void PreviewFollowUp(string question, string answer)
        {
            askToggle.Visibility = Visibility.Visible; askPanel.Visibility = Visibility.Visible;
            ((TextBlock)askToggle.Content).Text = "收起";
            AddTurnVisual(question, answer); askScroll.Visibility = Visibility.Visible; FitContent();
        }
    }
}
