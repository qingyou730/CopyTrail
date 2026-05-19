using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using CopyTrail.Windows.Models;
using CopyTrail.Windows.Services;

namespace CopyTrail.Windows.Views;

public partial class PopupWindow : Window
{
    private readonly ClipboardStore _store;
    private readonly AppSettings _settings;
    private bool _showsSettings;

    public PopupWindow(ClipboardStore store, AppSettings settings)
    {
        InitializeComponent();
        _store = store;
        _settings = settings;

        _store.ItemsChanged += (_, _) => RefreshList();
        _settings.PropertyChanged += Settings_PropertyChanged;

        RefreshTexts();
        RefreshFilters();
        RefreshList();
    }

    private AppLanguage Language => _settings.Language;

    private string L(string key) => AppText.T(Language, key);

    private void Settings_PropertyChanged(object? sender, PropertyChangedEventArgs e)
    {
        RefreshTexts();
        RefreshFilters();
        RefreshList();
    }

    private void RefreshTexts()
    {
        StatusText.Text = $"{_store.Items.Count}/{ClipboardStore.Capacity} · {(_store.IsMonitoring ? L("autoRecording") : L("paused"))}";
        SearchBox.Tag = L("search");
        SearchBox.ToolTip = L("search");
        if (string.IsNullOrWhiteSpace(SearchBox.Text))
        {
            SearchBox.Text = "";
        }

        MonitorButton.Content = _store.IsMonitoring ? "Ⅱ" : "▶";
        MonitorButton.ToolTip = _store.IsMonitoring ? L("pause") : L("resume");
        SettingsButton.ToolTip = L("settings");
        CloseButton.ToolTip = L("close");
        AppearanceLabel.Text = L("appearance");
        LanguageLabel.Text = L("language");
        EmptyTitle.Text = L("empty");
        EmptySubtitle.Text = L("emptySubtitle");
        GroupChatButton.Content = L("groupChat");
        RewardButton.Content = L("reward");
        HintText.Text = L("clickToCopy");
        QuitButton.Content = L("quit");

        RefreshSettingButtons();
    }

    private void RefreshSettingButtons()
    {
        ThemeButtons.Children.Clear();
        foreach (var theme in Enum.GetValues<AppTheme>())
        {
            var button = ChipButton(_settings.ThemeLabel(theme), _settings.Theme == theme);
            button.Tag = theme;
            button.Click += (_, _) =>
            {
                _settings.Theme = (AppTheme)button.Tag;
                RefreshSettingButtons();
            };
            ThemeButtons.Children.Add(button);
        }

        LanguageButtons.Children.Clear();
        foreach (var language in Enum.GetValues<AppLanguage>())
        {
            var button = ChipButton(_settings.LanguageLabel(language), _settings.Language == language);
            button.Tag = language;
            button.Click += (_, _) =>
            {
                _settings.Language = (AppLanguage)button.Tag;
                RefreshSettingButtons();
            };
            LanguageButtons.Children.Add(button);
        }
    }

    private void RefreshFilters()
    {
        FilterButtons.Children.Clear();
        AddFilterButton(L("all"), "all");
        AddFilterButton(L("pinned"), "pinned");
        AddFilterButton(AppText.Kind(Language, ClipboardContentKind.Text), ClipboardContentKind.Text);
        AddFilterButton(AppText.Kind(Language, ClipboardContentKind.Image), ClipboardContentKind.Image);
        AddFilterButton(AppText.Kind(Language, ClipboardContentKind.File), ClipboardContentKind.File);

        foreach (var tag in _store.AllTags.Take(12))
        {
            AddFilterButton("#" + tag, tag);
        }
    }

    private object? _activeFilter;

    private void AddFilterButton(string title, object filter)
    {
        var selected = Equals(_activeFilter, filter) || (_activeFilter is null && Equals(filter, "all"));
        var button = ChipButton(title, selected);
        button.Tag = filter;
        button.Click += (_, _) =>
        {
            _activeFilter = Equals(filter, "all") ? null : filter;
            RefreshFilters();
            RefreshList();
        };
        FilterButtons.Children.Add(button);
    }

    private Button ChipButton(string title, bool selected)
    {
        return new Button
        {
            Content = title,
            Height = 28,
            MinWidth = 48,
            Margin = new Thickness(0, 0, 7, 0),
            Padding = new Thickness(10, 0, 10, 0),
            BorderThickness = new Thickness(0),
            FontWeight = FontWeights.SemiBold,
            Foreground = selected ? Brushes.White : (Brush)FindResource("TextBrush"),
            Background = selected ? (Brush)FindResource("AccentBrush") : (Brush)FindResource("ChipBackgroundBrush")
        };
    }

    private void RefreshList()
    {
        var query = SearchBox.Text.Trim();
        var rows = _store.SortedItems.Where(item =>
        {
            if (_activeFilter is string filter)
            {
                if (filter == "pinned" && !item.IsPinned)
                {
                    return false;
                }

                if (filter != "pinned" && !item.Tags.Contains(filter))
                {
                    return false;
                }
            }
            else if (_activeFilter is ClipboardContentKind kind && item.Kind != kind)
            {
                return false;
            }

            return string.IsNullOrWhiteSpace(query)
                || item.SearchableText.Contains(query, StringComparison.CurrentCultureIgnoreCase);
        })
        .Take(80)
        .Select(item => new EntryRow(item, Language))
        .ToList();

        HistoryList.ItemsSource = rows;
        EmptyState.Visibility = rows.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        StatusText.Text = $"{_store.Items.Count}/{ClipboardStore.Capacity} · {(_store.IsMonitoring ? L("autoRecording") : L("paused"))}";
    }

    private void MonitorButton_Click(object sender, RoutedEventArgs e)
    {
        _store.IsMonitoring = !_store.IsMonitoring;
        RefreshTexts();
    }

    private void SettingsButton_Click(object sender, RoutedEventArgs e)
    {
        _showsSettings = !_showsSettings;
        SettingsPanel.Visibility = _showsSettings ? Visibility.Visible : Visibility.Collapsed;
    }

    private void CloseButton_Click(object sender, RoutedEventArgs e) => Hide();

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e) => RefreshList();

    private void ClearSearchButton_Click(object sender, RoutedEventArgs e)
    {
        SearchBox.Text = "";
    }

    private void HistoryRow_MouseLeftButtonUp(object sender, MouseButtonEventArgs e)
    {
        if ((sender as FrameworkElement)?.DataContext is EntryRow row)
        {
            _store.Copy(row.Entry);
            Hide();
        }
    }

    private void PinButton_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if ((sender as FrameworkElement)?.DataContext is EntryRow row)
        {
            _store.TogglePin(row.Entry);
            RefreshList();
        }
    }

    private void DeleteButton_Click(object sender, RoutedEventArgs e)
    {
        e.Handled = true;
        if ((sender as FrameworkElement)?.DataContext is EntryRow row)
        {
            _store.Delete(row.Entry);
            RefreshList();
        }
    }

    private void GroupChatButton_Click(object sender, RoutedEventArgs e)
    {
        ShowQr("groupChat", "groupChatSubtitle", "GroupChat.jpg");
    }

    private void RewardButton_Click(object sender, RoutedEventArgs e)
    {
        ShowQr("reward", "rewardSubtitle", "Reward.jpg");
    }

    private void ShowQr(string titleKey, string subtitleKey, string imageName)
    {
        QrTitle.Text = L(titleKey);
        QrSubtitle.Text = L(subtitleKey);
        QrImage.Source = new BitmapImage(new Uri($"pack://application:,,,/Assets/{imageName}"));
        QrOverlay.Visibility = Visibility.Visible;
    }

    private void CloseQrButton_Click(object sender, RoutedEventArgs e) => QrOverlay.Visibility = Visibility.Collapsed;

    private void QrOverlay_MouseLeftButtonUp(object sender, MouseButtonEventArgs e) => QrOverlay.Visibility = Visibility.Collapsed;

    private void QrCard_MouseLeftButtonUp(object sender, MouseButtonEventArgs e) => e.Handled = true;

    private void QuitButton_Click(object sender, RoutedEventArgs e) => Application.Current.Shutdown();

    private void Window_Deactivated(object sender, EventArgs e)
    {
        QrOverlay.Visibility = Visibility.Collapsed;
        Hide();
    }
}

public sealed class EntryRow
{
    public EntryRow(ClipboardEntry entry, AppLanguage language)
    {
        Entry = entry;
        KindText = AppText.Kind(language, entry.Kind);
        Preview = string.IsNullOrWhiteSpace(entry.Preview)
            ? AppText.T(language, "emptyContent")
            : entry.Preview;
        RelativeTime = Relative(entry.UpdatedAt, language);
        TagLine = string.Join("  ", entry.Tags.Take(3));
        PinButtonText = entry.IsPinned ? "−" : "+";
        IconText = entry.Kind switch
        {
            ClipboardContentKind.Image => "□",
            ClipboardContentKind.File => "F",
            ClipboardContentKind.RichText => "R",
            ClipboardContentKind.Html => "H",
            ClipboardContentKind.Other => "D",
            _ => "T"
        };
    }

    public ClipboardEntry Entry { get; }
    public string KindText { get; }
    public string Preview { get; }
    public string RelativeTime { get; }
    public string TagLine { get; }
    public string PinButtonText { get; }
    public string IconText { get; }
    public ImageSource? Thumbnail => Entry.Thumbnail;
    public Visibility ThumbnailVisibility => Thumbnail is null ? Visibility.Collapsed : Visibility.Visible;
    public Visibility IconVisibility => Thumbnail is null ? Visibility.Visible : Visibility.Collapsed;

    private static string Relative(DateTimeOffset date, AppLanguage language)
    {
        var span = DateTimeOffset.Now - date;
        if (span.TotalMinutes < 1) return language == AppLanguage.Zh ? "刚刚" : "Now";
        if (span.TotalHours < 1) return language == AppLanguage.Zh ? $"{(int)span.TotalMinutes} 分钟" : $"{(int)span.TotalMinutes}m";
        if (span.TotalDays < 1) return language == AppLanguage.Zh ? $"{(int)span.TotalHours} 小时" : $"{(int)span.TotalHours}h";
        return language == AppLanguage.Zh ? $"{(int)span.TotalDays} 天" : $"{(int)span.TotalDays}d";
    }
}
