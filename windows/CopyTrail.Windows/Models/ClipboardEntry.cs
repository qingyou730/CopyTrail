using System.Text.Json.Serialization;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace CopyTrail.Windows.Models;

public sealed class ClipboardEntry
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public ClipboardContentKind Kind { get; set; } = ClipboardContentKind.Text;
    public string Content { get; set; } = "";
    public byte[]? PayloadData { get; set; }
    public List<string> FilePaths { get; set; } = [];
    public string? DataFormat { get; set; }
    public List<string> FormatNames { get; set; } = [];
    public List<string> Tags { get; set; } = [];
    public bool IsPinned { get; set; }
    public DateTimeOffset CreatedAt { get; set; } = DateTimeOffset.Now;
    public DateTimeOffset UpdatedAt { get; set; } = DateTimeOffset.Now;
    public int CopyCount { get; set; } = 1;

    [JsonIgnore]
    public string Preview
    {
        get
        {
            var text = Kind switch
            {
                ClipboardContentKind.Image => string.IsNullOrWhiteSpace(Content) ? "Clipboard image" : Content,
                ClipboardContentKind.File => string.IsNullOrWhiteSpace(Content) ? $"{FilePaths.Count} files" : Content,
                ClipboardContentKind.RichText => string.IsNullOrWhiteSpace(Content) ? "Rich text" : Content,
                ClipboardContentKind.Html => string.IsNullOrWhiteSpace(Content) ? "HTML content" : Content,
                ClipboardContentKind.Other => string.IsNullOrWhiteSpace(Content) ? DataFormat ?? "Clipboard data" : Content,
                _ => Content
            };

            return text.Replace("\r", " ").Replace("\n", " ").Replace("\t", " ").Trim();
        }
    }

    [JsonIgnore]
    public string ByteCountText
    {
        get
        {
            var bytes = PayloadData?.Length
                ?? (FilePaths.Count > 0 ? string.Join("\n", FilePaths).Length : Content.Length);
            return FormatBytes(bytes);
        }
    }

    [JsonIgnore]
    public string SearchableText =>
        string.Join(" ", new[] { Content, DataFormat ?? "", Kind.ToString() }
            .Concat(FilePaths)
            .Concat(Tags));

    [JsonIgnore]
    public ImageSource? Thumbnail
    {
        get
        {
            if (Kind != ClipboardContentKind.Image || PayloadData is null)
            {
                return null;
            }

            try
            {
                using var stream = new MemoryStream(PayloadData);
                var bitmap = new BitmapImage();
                bitmap.BeginInit();
                bitmap.CacheOption = BitmapCacheOption.OnLoad;
                bitmap.StreamSource = stream;
                bitmap.EndInit();
                bitmap.Freeze();
                return bitmap;
            }
            catch
            {
                return null;
            }
        }
    }

    public bool HasSamePayload(ClipboardEntry other)
    {
        return Kind == other.Kind
            && Content == other.Content
            && DataFormat == other.DataFormat
            && FilePaths.SequenceEqual(other.FilePaths)
            && BytesEqual(PayloadData, other.PayloadData);
    }

    private static bool BytesEqual(byte[]? left, byte[]? right)
    {
        if (left is null || right is null)
        {
            return left is null && right is null;
        }

        return left.SequenceEqual(right);
    }

    private static string FormatBytes(int byteCount)
    {
        string[] units = ["B", "KB", "MB", "GB"];
        double size = byteCount;
        var unit = 0;
        while (size >= 1024 && unit < units.Length - 1)
        {
            size /= 1024;
            unit++;
        }

        return unit == 0 ? $"{byteCount} B" : $"{size:0.#} {units[unit]}";
    }
}
