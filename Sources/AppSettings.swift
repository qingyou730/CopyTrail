import AppKit
import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case zh
    case en

    var id: String { rawValue }
}

enum LocalizedTextKey {
    case all
    case appearance
    case autoRecording
    case closeQRCode
    case chinese
    case clickToCopy
    case close
    case groupChat
    case groupChatSubtitle
    case copy
    case copySelectedRecord
    case dark
    case delete
    case deleteSelectedRecord
    case emptyContent
    case english
    case file
    case image
    case language
    case light
    case monitoringPaused
    case noMatches
    case pauseRecording
    case pdf
    case pinned
    case quit
    case reward
    case rewardSubtitle
    case recordMenu
    case resumeRecording
    case searchPlaceholder
    case system
    case text
    case emptySubtitle
    case unpin
    case pin
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var theme: AppTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: Self.themeKey)
            applyAppearance()
            DeviceReporter.shared.reportIfNeeded(reason: "theme_changed", settings: self)
        }
    }

    @Published var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.languageKey)
            DeviceReporter.shared.reportIfNeeded(reason: "language_changed", settings: self)
        }
    }

    private static let themeKey = "app.theme"
    private static let languageKey = "app.language"

    private init() {
        let savedTheme = UserDefaults.standard.string(forKey: Self.themeKey)
        theme = AppTheme(rawValue: savedTheme ?? "") ?? .system

        let savedLanguage = UserDefaults.standard.string(forKey: Self.languageKey)
        language = AppLanguage(rawValue: savedLanguage ?? "") ?? .zh
    }

    func applyAppearance() {
        NSApp.appearance = theme.nsAppearance
    }

    func text(_ key: LocalizedTextKey) -> String {
        switch language {
        case .zh:
            switch key {
            case .all: "全部"
            case .appearance: "外观"
            case .autoRecording: "自动记录中"
            case .closeQRCode: "关闭二维码"
            case .chinese: "中文"
            case .clickToCopy: "点击记录即可复制"
            case .close: "收起"
            case .groupChat: "进入群聊"
            case .groupChatSubtitle: "扫码加入 CopyTrail 群聊"
            case .copy: "复制"
            case .copySelectedRecord: "复制选中记录"
            case .dark: "深色"
            case .delete: "删除"
            case .deleteSelectedRecord: "删除选中记录"
            case .emptyContent: "空白内容"
            case .english: "English"
            case .file: "文件"
            case .image: "图片"
            case .language: "语言"
            case .light: "浅色"
            case .monitoringPaused: "已暂停"
            case .noMatches: "暂无匹配记录"
            case .pauseRecording: "暂停记录"
            case .pdf: "PDF"
            case .pinned: "置顶"
            case .quit: "退出"
            case .reward: "打赏"
            case .rewardSubtitle: "感谢支持，扫码打赏"
            case .recordMenu: "记录"
            case .resumeRecording: "继续记录"
            case .searchPlaceholder: "搜索剪贴板历史"
            case .system: "系统"
            case .text: "文本"
            case .emptySubtitle: "复制文本、图片或文件后会出现在这里"
            case .unpin: "取消置顶"
            case .pin: "置顶"
            }
        case .en:
            switch key {
            case .all: "All"
            case .appearance: "Theme"
            case .autoRecording: "Recording"
            case .closeQRCode: "Close QR code"
            case .chinese: "中文"
            case .clickToCopy: "Click an item to copy"
            case .close: "Close"
            case .groupChat: "Join Chat"
            case .groupChatSubtitle: "Scan to join the CopyTrail group"
            case .copy: "Copy"
            case .copySelectedRecord: "Copy Selected"
            case .dark: "Dark"
            case .delete: "Delete"
            case .deleteSelectedRecord: "Delete Selected"
            case .emptyContent: "Empty content"
            case .english: "English"
            case .file: "Files"
            case .image: "Images"
            case .language: "Language"
            case .light: "Light"
            case .monitoringPaused: "Paused"
            case .noMatches: "No matches"
            case .pauseRecording: "Pause recording"
            case .pdf: "PDF"
            case .pinned: "Pinned"
            case .quit: "Quit"
            case .reward: "Tip"
            case .rewardSubtitle: "Scan to support the project"
            case .recordMenu: "History"
            case .resumeRecording: "Resume recording"
            case .searchPlaceholder: "Search clipboard history"
            case .system: "System"
            case .text: "Text"
            case .emptySubtitle: "Copied text, images, and files will appear here"
            case .unpin: "Unpin"
            case .pin: "Pin"
            }
        }
    }

    func kindLabel(_ kind: ClipboardContentKind) -> String {
        switch language {
        case .zh:
            kind.label
        case .en:
            switch kind {
            case .text: "Text"
            case .image: "Image"
            case .file: "File"
            case .richText: "Rich Text"
            case .pdf: "PDF"
            case .html: "HTML"
            case .other: "Data"
            }
        }
    }

    func themeLabel(_ theme: AppTheme) -> String {
        switch theme {
        case .system: text(.system)
        case .light: text(.light)
        case .dark: text(.dark)
        }
    }

    func languageLabel(_ language: AppLanguage) -> String {
        switch language {
        case .zh: text(.chinese)
        case .en: text(.english)
        }
    }
}
