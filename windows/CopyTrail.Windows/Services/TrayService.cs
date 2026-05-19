using System.Drawing;
using System.Windows;
using CopyTrail.Windows.Views;
using Forms = System.Windows.Forms;

namespace CopyTrail.Windows.Services;

public sealed class TrayService : IDisposable
{
    private readonly ClipboardStore _store;
    private readonly AppSettings _settings;
    private readonly Forms.NotifyIcon _notifyIcon;
    private PopupWindow? _popup;

    public TrayService(ClipboardStore store, AppSettings settings)
    {
        _store = store;
        _settings = settings;
        _notifyIcon = new Forms.NotifyIcon
        {
            Text = "CopyTrail",
            Visible = false,
            Icon = LoadIcon()
        };
        _notifyIcon.MouseUp += OnTrayMouseUp;
    }

    public void Start()
    {
        _notifyIcon.Visible = true;
    }

    public void Dispose()
    {
        _notifyIcon.MouseUp -= OnTrayMouseUp;
        _notifyIcon.Visible = false;
        _notifyIcon.Dispose();
        _popup?.Close();
    }

    private void OnTrayMouseUp(object? sender, Forms.MouseEventArgs e)
    {
        if (e.Button is Forms.MouseButtons.Left or Forms.MouseButtons.Right)
        {
            TogglePopup();
        }
    }

    private void TogglePopup()
    {
        if (_popup?.IsVisible == true)
        {
            _popup.Hide();
            return;
        }

        _popup ??= new PopupWindow(_store, _settings);
        PositionPopup(_popup);
        _popup.Show();
        _popup.Activate();
    }

    private static void PositionPopup(Window popup)
    {
        var cursor = Forms.Cursor.Position;
        var screen = Forms.Screen.FromPoint(cursor);
        var area = screen.WorkingArea;

        popup.Left = Math.Max(area.Left + 12, area.Right - popup.Width - 12);
        popup.Top = Math.Max(area.Top + 12, area.Bottom - popup.Height - 12);
    }

    private static Icon LoadIcon()
    {
        var uri = new Uri("pack://application:,,,/Assets/AppIcon.ico");
        var resource = Application.GetResourceStream(uri);
        if (resource is not null)
        {
            return new Icon(resource.Stream);
        }

        return SystemIcons.Application;
    }
}
