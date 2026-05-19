import Foundation

enum ClipboardContentKind: String, Codable, CaseIterable {
    case text
    case image
    case file
    case richText
    case pdf
    case html
    case other

    var label: String {
        switch self {
        case .text: "文本"
        case .image: "图片"
        case .file: "文件"
        case .richText: "富文本"
        case .pdf: "PDF"
        case .html: "网页"
        case .other: "数据"
        }
    }

    var systemImageName: String {
        switch self {
        case .text: "text.alignleft"
        case .image: "photo"
        case .file: "doc"
        case .richText: "textformat"
        case .pdf: "doc.richtext"
        case .html: "globe"
        case .other: "shippingbox"
        }
    }
}

struct ClipboardEntry: Identifiable, Codable, Equatable {
    var id: UUID
    var kind: ClipboardContentKind
    var content: String
    var payloadData: Data?
    var fileURLs: [String]
    var pasteboardType: String?
    var typeNames: [String]
    var tags: [String]
    var isPinned: Bool
    var createdAt: Date
    var updatedAt: Date
    var copyCount: Int

    init(
        id: UUID = UUID(),
        kind: ClipboardContentKind = .text,
        content: String,
        payloadData: Data? = nil,
        fileURLs: [String] = [],
        pasteboardType: String? = nil,
        typeNames: [String] = [],
        tags: [String] = [],
        isPinned: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        copyCount: Int = 1
    ) {
        self.id = id
        self.kind = kind
        self.content = content
        self.payloadData = payloadData
        self.fileURLs = fileURLs
        self.pasteboardType = pasteboardType
        self.typeNames = typeNames
        self.tags = tags
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.copyCount = copyCount
    }

    var preview: String {
        let text: String
        switch kind {
        case .image:
            text = content.isEmpty ? "剪贴板图片" : content
        case .file:
            text = content.isEmpty ? "\(fileURLs.count) 个文件" : content
        case .pdf:
            text = content.isEmpty ? "PDF 文档" : content
        case .richText:
            text = content.isEmpty ? "富文本内容" : content
        case .html:
            text = content.isEmpty ? "网页内容" : content
        case .other:
            text = content.isEmpty ? pasteboardType ?? "剪贴板数据" : content
        case .text:
            text = content
        }

        return text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var byteCountText: String {
        let byteCount: Int
        if let payloadData {
            byteCount = payloadData.count
        } else if !fileURLs.isEmpty {
            byteCount = fileURLs.joined(separator: "\n").utf8.count
        } else {
            byteCount = content.utf8.count
        }

        return ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
    }

    var searchableText: String {
        ([content] + fileURLs + tags + [kind.label, pasteboardType ?? ""])
            .joined(separator: " ")
    }

    var canRenderImagePreview: Bool {
        kind == .image && payloadData != nil
    }

    func hasSamePayload(as other: ClipboardEntry) -> Bool {
        kind == other.kind
            && content == other.content
            && payloadData == other.payloadData
            && fileURLs == other.fileURLs
            && pasteboardType == other.pasteboardType
    }

    enum CodingKeys: String, CodingKey {
        case id
        case kind
        case content
        case payloadData
        case fileURLs
        case pasteboardType
        case typeNames
        case tags
        case isPinned
        case createdAt
        case updatedAt
        case copyCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        kind = try container.decodeIfPresent(ClipboardContentKind.self, forKey: .kind) ?? .text
        content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
        payloadData = try container.decodeIfPresent(Data.self, forKey: .payloadData)
        fileURLs = try container.decodeIfPresent([String].self, forKey: .fileURLs) ?? []
        pasteboardType = try container.decodeIfPresent(String.self, forKey: .pasteboardType)
        typeNames = try container.decodeIfPresent([String].self, forKey: .typeNames) ?? []
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        copyCount = try container.decodeIfPresent(Int.self, forKey: .copyCount) ?? 1
    }
}

struct ClipboardArchive: Codable {
    var version: Int
    var items: [ClipboardEntry]
}
