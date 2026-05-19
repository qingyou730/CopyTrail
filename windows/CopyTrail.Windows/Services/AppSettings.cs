using System.ComponentModel;
using System.IO;
using System.Text.Json;
using System.Windows;
using Microsoft.Win32;

namespace CopyTrail.Windows.Services;

public enum AppTheme
{
    System,
    Light,
    Dark
}

public enum AppLanguage
{
    Zh,
    En
}

public sealed class AppSettings : INotifyPropertyChanged
{
    private const string FileName = "settings.json";
    private AppTheme _theme = AppTheme.System;
    private AppLanguage _language = AppLanguage.Zh;

    public event PropertyChangedEventHandler? PropertyChanged;

    public AppTheme Theme
    {
        get => _theme;
        set
        {
            if (_theme == value) return;
            _theme = value;
            Save();
            ApplyTheme();
            DeviceReporter.Shared.ReportIfNeeded("theme_changed", this);
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(Theme)));
        }
    }

    public AppLanguage Language
    {
        get => _language;
        set
        {
            if (_language == value) return;
            _language = value;
            Save();
            DeviceReporter.Shared.ReportIfNeeded("language_changed", this);
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(Language)));
        }
    }

    public static string AppDataDirectory =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "CopyTrail");

    private static string SettingsPath => Path.Combine(AppDataDirectory, FileName);

    public static AppSettings Load()
    {
        try
        {
            if (!File.Exists(SettingsPath))
            {
                return new AppSettings();
            }

            var data = JsonSerializer.Deserialize<SettingsData>(File.ReadAllText(SettingsPath));
            return new AppSettings
            {
                _theme = data?.Theme ?? AppTheme.System,
                _language = data?.Language ?? AppLanguage.Zh
            };
        }
        catch
        {
            return new AppSettings();
        }
    }

    public void Save()
    {
        Directory.CreateDirectory(AppDataDirectory);
        var json = JsonSerializer.Serialize(
            new SettingsData { Theme = Theme, Language = Language },
            new JsonSerializerOptions { WriteIndented = true });
        File.WriteAllText(SettingsPath, json);
    }

    public void ApplyTheme()
    {
        var theme = Theme == AppTheme.System ? DetectSystemTheme() : Theme;
        var uri = theme == AppTheme.Dark ? "Themes/Dark.xaml" : "Themes/Light.xaml";

        var dictionary = new ResourceDictionary { Source = new Uri(uri, UriKind.Relative) };
        Application.Current.Resources.MergedDictionaries.Clear();
        Application.Current.Resources.MergedDictionaries.Add(dictionary);
    }

    public string ThemeLabel(AppTheme theme) => theme switch
    {
        AppTheme.System => AppText.T(Language, "system"),
        AppTheme.Light => AppText.T(Language, "light"),
        AppTheme.Dark => AppText.T(Language, "dark"),
        _ => theme.ToString()
    };

    public string LanguageLabel(AppLanguage language) => language == AppLanguage.Zh ? "中文" : "English";

    private static AppTheme DetectSystemTheme()
    {
        try
        {
            var value = Registry.CurrentUser
                .OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize")
                ?.GetValue("AppsUseLightTheme");
            return Convert.ToInt32(value) == 0 ? AppTheme.Dark : AppTheme.Light;
        }
        catch
        {
            return AppTheme.Light;
        }
    }

    private sealed class SettingsData
    {
        public AppTheme Theme { get; set; } = AppTheme.System;
        public AppLanguage Language { get; set; } = AppLanguage.Zh;
    }
}
