using CopyTrail.Windows.Models;

namespace CopyTrail.Windows.Services;

public static class AppText
{
    public static string T(AppLanguage language, string key)
    {
        return language == AppLanguage.Zh ? Zh(key) : En(key);
    }

    public static string Kind(AppLanguage language, ClipboardContentKind kind)
    {
        return language == AppLanguage.Zh
            ? kind switch
            {
                ClipboardContentKind.Text => "文本",
                ClipboardContentKind.Image => "图片",
                ClipboardContentKind.File => "文件",
                ClipboardContentKind.RichText => "富文本",
                ClipboardContentKind.Html => "网页",
                _ => "数据"
            }
            : kind switch
            {
                ClipboardContentKind.Text => "Text",
                ClipboardContentKind.Image => "Image",
                ClipboardContentKind.File => "File",
                ClipboardContentKind.RichText => "Rich Text",
                ClipboardContentKind.Html => "HTML",
                _ => "Data"
            };
    }

    private static string Zh(string key) => key switch
    {
        "all" => "全部",
        "appearance" => "外观",
        "autoRecording" => "自动记录中",
        "clickToCopy" => "点击记录即可复制",
        "close" => "收起",
        "copy" => "复制",
        "dark" => "深色",
        "delete" => "删除",
        "empty" => "暂无匹配记录",
        "emptyContent" => "空白内容",
        "emptySubtitle" => "复制文本、图片或文件后会出现在这里",
        "groupChat" => "进入群聊",
        "groupChatSubtitle" => "扫码加入 CopyTrail 群聊",
        "language" => "语言",
        "light" => "浅色",
        "paused" => "已暂停",
        "pause" => "暂停记录",
        "pin" => "置顶",
        "pinned" => "置顶",
        "quit" => "退出",
        "reward" => "打赏",
        "rewardSubtitle" => "感谢支持，扫码打赏",
        "resume" => "继续记录",
        "search" => "搜索剪贴板历史",
        "settings" => "设置",
        "system" => "系统",
        "unpin" => "取消置顶",
        _ => key
    };

    private static string En(string key) => key switch
    {
        "all" => "All",
        "appearance" => "Theme",
        "autoRecording" => "Recording",
        "clickToCopy" => "Click an item to copy",
        "close" => "Close",
        "copy" => "Copy",
        "dark" => "Dark",
        "delete" => "Delete",
        "empty" => "No matches",
        "emptyContent" => "Empty content",
        "emptySubtitle" => "Copied text, images, and files will appear here",
        "groupChat" => "Join Chat",
        "groupChatSubtitle" => "Scan to join the CopyTrail group",
        "language" => "Language",
        "light" => "Light",
        "paused" => "Paused",
        "pause" => "Pause recording",
        "pin" => "Pin",
        "pinned" => "Pinned",
        "quit" => "Quit",
        "reward" => "Tip",
        "rewardSubtitle" => "Scan to support the project",
        "resume" => "Resume recording",
        "search" => "Search clipboard history",
        "settings" => "Settings",
        "system" => "System",
        "unpin" => "Unpin",
        _ => key
    };
}
