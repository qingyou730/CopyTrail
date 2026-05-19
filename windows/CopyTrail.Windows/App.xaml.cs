using System.Windows;
using CopyTrail.Windows.Services;

namespace CopyTrail.Windows;

public partial class App : Application
{
    private ClipboardStore? _store;
    private AppSettings? _settings;
    private ClipboardWatcher? _watcher;
    private TrayService? _tray;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        _settings = AppSettings.Load();
        _settings.ApplyTheme();

        _store = ClipboardStore.Load();
        _watcher = new ClipboardWatcher(_store);
        _watcher.Start();

        _tray = new TrayService(_store, _settings);
        _tray.Start();

        DeviceReporter.Shared.ReportIfNeeded("app_launch", _settings);
    }

    protected override void OnExit(ExitEventArgs e)
    {
        _watcher?.Dispose();
        _tray?.Dispose();
        base.OnExit(e);
    }
}
