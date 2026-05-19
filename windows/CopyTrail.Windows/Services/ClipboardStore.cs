using System.Collections.ObjectModel;
using System.Collections.Specialized;
using System.ComponentModel;
using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Windows;
using System.Windows.Media.Imaging;
using CopyTrail.Windows.Models;

namespace CopyTrail.Windows.Services;

public sealed class ClipboardStore : INotifyPropertyChanged
{
    public const int Capacity = 1000;
    private const int MaxStoredPayloadBytes = 20 * 1024 * 1024;
    private readonly JsonSerializerOptions _jsonOptions = new()
    {
        WriteIndented = true,
        Converters = { new JsonStringEnumConverter() }
    };

    private bool _suppressNextClipboardUpdate;
    private DateTimeOffset _suppressUntil = DateTimeOffset.MinValue;

    public event PropertyChangedEventHandler? PropertyChanged;
    public event EventHandler? ItemsChanged;

    public ObservableCollection<ClipboardEntry> Items { get; } = [];

    public bool IsMonitoring { get; set; } = true;

    public IEnumerable<ClipboardEntry> SortedItems =>
        Items.OrderByDescending(item => item.IsPinned)
            .ThenByDescending(item => item.UpdatedAt);

    public IEnumerable<string> AllTags =>
        Items.SelectMany(item => item.Tags)
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .OrderBy(tag => tag, StringComparer.CurrentCultureIgnoreCase);

    public string StoragePath => StorageFilePath;

    private static string StorageFilePath =>
        Path.Combine(AppSettings.AppDataDirectory, "history.json");

    private static string LegacyStorageFilePath =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "MacCopyTag", "history.json");

    public static ClipboardStore Load()
    {
        var store = new ClipboardStore();
        store.LoadFromDisk();
        return store;
    }

    public bool ConsumeSuppressedClipboardUpdate()
    {
        if (!_suppressNextClipboardUpdate || DateTimeOffset.Now > _suppressUntil)
        {
            _suppressNextClipboardUpdate = false;
            return false;
        }

        _suppressNextClipboardUpdate = false;
        return true;
    }

    public void RecordCurrentClipboard()
    {
        if (!IsMonitoring || ConsumeSuppressedClipboardUpdate())
        {
            return;
        }

        var entry = TryCreateEntryFromClipboard();
        if (entry is not null)
        {
            Record(entry);
        }
    }

    public void Record(ClipboardEntry entry)
    {
        var now = DateTimeOffset.Now;
        entry.UpdatedAt = now;
        entry.Tags = InferTags(entry).Union(entry.Tags).Distinct().OrderBy(tag => tag).ToList();

        var existing = Items.FirstOrDefault(item => item.HasSamePayload(entry));
        if (existing is not null)
        {
            existing.UpdatedAt = now;
            existing.CopyCount++;
        }
        else
        {
            Items.Add(entry);
        }

        TrimToCapacity();
        Save();
        NotifyChanged();
    }

    public void Copy(ClipboardEntry entry)
    {
        try
        {
            var data = new DataObject();
            switch (entry.Kind)
            {
                case ClipboardContentKind.Text:
                    data.SetText(entry.Content, TextDataFormat.UnicodeText);
                    break;
                case ClipboardContentKind.Image:
                    if (entry.PayloadData is not null)
                    {
                        data.SetImage(DecodeBitmap(entry.PayloadData));
                    }
                    else
                    {
                        data.SetText(entry.Content);
                    }
                    break;
                case ClipboardContentKind.File:
                    var files = new StringCollection();
                    foreach (var file in entry.FilePaths.Where(path => File.Exists(path) || Directory.Exists(path)))
                    {
                        files.Add(file);
                    }
                    if (files.Count > 0)
                    {
                        data.SetFileDropList(files);
                    }
                    else
                    {
                        data.SetText(entry.Content);
                    }
                    break;
                case ClipboardContentKind.RichText:
                    if (entry.PayloadData is not null)
                    {
                        data.SetData(DataFormats.Rtf, TextFromBytes(entry.PayloadData));
                    }
                    data.SetText(entry.Content);
                    break;
                case ClipboardContentKind.Html:
                    if (entry.PayloadData is not null)
                    {
                        data.SetData(DataFormats.Html, TextFromBytes(entry.PayloadData));
                    }
                    data.SetText(entry.Content);
                    break;
                default:
                    if (entry.PayloadData is not null && entry.DataFormat is not null)
                    {
                        data.SetData(entry.DataFormat, entry.PayloadData);
                    }
                    else
                    {
                        data.SetText(entry.Content);
                    }
                    break;
            }

            Clipboard.SetDataObject(data, true);
            _suppressNextClipboardUpdate = true;
            _suppressUntil = DateTimeOffset.Now.AddSeconds(2);

            entry.UpdatedAt = DateTimeOffset.Now;
            entry.CopyCount++;
            Save();
            NotifyChanged();
        }
        catch
        {
            // Clipboard can be temporarily locked by another app. Ignore and let the user click again.
        }
    }

    public void TogglePin(ClipboardEntry entry)
    {
        entry.IsPinned = !entry.IsPinned;
        entry.UpdatedAt = DateTimeOffset.Now;
        Save();
        NotifyChanged();
    }

    public void Delete(ClipboardEntry entry)
    {
        Items.Remove(entry);
        Save();
        NotifyChanged();
    }

    private void NotifyChanged()
    {
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(Items)));
        ItemsChanged?.Invoke(this, EventArgs.Empty);
    }

    private void LoadFromDisk()
    {
        try
        {
            var path = File.Exists(StorageFilePath) ? StorageFilePath : LegacyStorageFilePath;
            if (!File.Exists(path))
            {
                return;
            }

            var archive = JsonSerializer.Deserialize<ClipboardArchive>(File.ReadAllText(path), _jsonOptions);
            if (archive?.Items is null)
            {
                return;
            }

            foreach (var item in archive.Items.Take(Capacity))
            {
                Items.Add(item);
            }
        }
        catch
        {
            Items.Clear();
        }
    }

    private void Save()
    {
        Directory.CreateDirectory(AppSettings.AppDataDirectory);
        var archive = new ClipboardArchive { Items = Items.ToList() };
        File.WriteAllText(StorageFilePath, JsonSerializer.Serialize(archive, _jsonOptions));
    }

    private void TrimToCapacity()
    {
        var kept = SortedItems.Take(Capacity).ToHashSet();
        for (var index = Items.Count - 1; index >= 0; index--)
        {
            if (!kept.Contains(Items[index]))
            {
                Items.RemoveAt(index);
            }
        }
    }

    private static ClipboardEntry? TryCreateEntryFromClipboard()
    {
        try
        {
            var formats = Clipboard.GetDataObject()?.GetFormats().ToList() ?? [];

            if (Clipboard.ContainsFileDropList())
            {
                var paths = Clipboard.GetFileDropList().Cast<string>().ToList();
                if (paths.Count > 0)
                {
                    return new ClipboardEntry
                    {
                        Kind = ClipboardContentKind.File,
                        Content = paths.Count <= 3
                            ? string.Join(", ", paths.Select(Path.GetFileName))
                            : $"{string.Join(", ", paths.Take(3).Select(Path.GetFileName))} and {paths.Count - 3} more",
                        FilePaths = paths,
                        DataFormat = DataFormats.FileDrop,
                        FormatNames = formats
                    };
                }
            }

            if (Clipboard.ContainsImage())
            {
                var bitmap = Clipboard.GetImage();
                var payload = EncodeBitmap(bitmap);
                return new ClipboardEntry
                {
                    Kind = ClipboardContentKind.Image,
                    Content = payload is null ? "Clipboard image summary" : "Clipboard image",
                    PayloadData = LimitBytes(payload),
                    DataFormat = DataFormats.Bitmap,
                    FormatNames = formats
                };
            }

            if (Clipboard.ContainsData(DataFormats.Rtf))
            {
                var rtf = Clipboard.GetData(DataFormats.Rtf)?.ToString() ?? "";
                return new ClipboardEntry
                {
                    Kind = ClipboardContentKind.RichText,
                    Content = Clipboard.ContainsText() ? Clipboard.GetText() : "Rich text",
                    PayloadData = LimitBytes(BytesFromText(rtf)),
                    DataFormat = DataFormats.Rtf,
                    FormatNames = formats
                };
            }

            if (Clipboard.ContainsData(DataFormats.Html))
            {
                var html = Clipboard.GetData(DataFormats.Html)?.ToString() ?? "";
                return new ClipboardEntry
                {
                    Kind = ClipboardContentKind.Html,
                    Content = Clipboard.ContainsText() ? Clipboard.GetText() : StripHtml(html),
                    PayloadData = LimitBytes(BytesFromText(html)),
                    DataFormat = DataFormats.Html,
                    FormatNames = formats
                };
            }

            if (Clipboard.ContainsText())
            {
                var text = Clipboard.GetText(TextDataFormat.UnicodeText);
                if (string.IsNullOrWhiteSpace(text))
                {
                    return null;
                }

                return new ClipboardEntry
                {
                    Kind = ClipboardContentKind.Text,
                    Content = text,
                    DataFormat = DataFormats.UnicodeText,
                    FormatNames = formats
                };
            }

            return TryCreateGenericEntry(formats);
        }
        catch
        {
            return null;
        }
    }

    private static ClipboardEntry? TryCreateGenericEntry(List<string> formats)
    {
        var dataObject = Clipboard.GetDataObject();
        if (dataObject is null)
        {
            return null;
        }

        foreach (var format in formats)
        {
            var data = dataObject.GetData(format);
            var bytes = data switch
            {
                byte[] raw => raw,
                MemoryStream stream => stream.ToArray(),
                string text => BytesFromText(text),
                _ => null
            };

            if (LimitBytes(bytes) is { } payload)
            {
                return new ClipboardEntry
                {
                    Kind = ClipboardContentKind.Other,
                    Content = format,
                    PayloadData = payload,
                    DataFormat = format,
                    FormatNames = formats
                };
            }
        }

        return null;
    }

    private static IEnumerable<string> InferTags(ClipboardEntry entry)
    {
        var tags = new HashSet<string>();
        if (entry.Kind != ClipboardContentKind.Text)
        {
            tags.Add(entry.Kind switch
            {
                ClipboardContentKind.Image => "图片",
                ClipboardContentKind.File => "文件",
                ClipboardContentKind.RichText => "富文本",
                ClipboardContentKind.Html => "网页",
                _ => "数据"
            });
        }

        var text = entry.Content.Trim();
        if (text.StartsWith("http://", StringComparison.OrdinalIgnoreCase)
            || text.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
        {
            tags.Add("链接");
        }

        if (text.Contains('@') && text.Contains('.'))
        {
            tags.Add("邮箱");
        }

        if (text.Contains('{') || text.Contains(';') || text.Contains("func ") || text.Contains("class "))
        {
            tags.Add("代码");
        }

        if (text.Length > 220)
        {
            tags.Add("长文本");
        }

        return tags;
    }

    private static byte[]? LimitBytes(byte[]? bytes) =>
        bytes is not null && bytes.Length <= MaxStoredPayloadBytes ? bytes : null;

    private static byte[] BytesFromText(string text) => System.Text.Encoding.UTF8.GetBytes(text);

    private static string TextFromBytes(byte[] bytes) => System.Text.Encoding.UTF8.GetString(bytes);

    private static byte[]? EncodeBitmap(BitmapSource source)
    {
        try
        {
            var encoder = new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(source));
            using var stream = new MemoryStream();
            encoder.Save(stream);
            return stream.ToArray();
        }
        catch
        {
            return null;
        }
    }

    private static BitmapSource DecodeBitmap(byte[] data)
    {
        using var stream = new MemoryStream(data);
        var bitmap = new BitmapImage();
        bitmap.BeginInit();
        bitmap.CacheOption = BitmapCacheOption.OnLoad;
        bitmap.StreamSource = stream;
        bitmap.EndInit();
        bitmap.Freeze();
        return bitmap;
    }

    private static string StripHtml(string html)
    {
        return System.Text.RegularExpressions.Regex
            .Replace(html, "<[^>]+>", " ")
            .Replace("\r", " ")
            .Replace("\n", " ")
            .Trim();
    }
}
