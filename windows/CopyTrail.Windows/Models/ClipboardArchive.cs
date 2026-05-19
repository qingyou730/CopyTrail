namespace CopyTrail.Windows.Models;

public sealed class ClipboardArchive
{
    public int Version { get; set; } = 1;
    public List<ClipboardEntry> Items { get; set; } = [];
}
