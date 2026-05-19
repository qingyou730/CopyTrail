import AppKit
import Foundation

@MainActor
final class ClipboardStore: ObservableObject {
    static let shared = ClipboardStore()
    static let capacity = 1000
    private static let maxStoredPayloadBytes = 20 * 1024 * 1024

    @Published var items: [ClipboardEntry] = []
    @Published var searchText = ""
    @Published var selectedTag: String?
    @Published var selectedItemID: UUID?
    @Published var isMonitoring = true
    @Published var lastSavedAt: Date?

    private var timer: Timer?
    private var lastChangeCount = NSPasteboard.general.changeCount
    private let storageURL: URL

    init() {
        storageURL = Self.makeStorageURL()
        load()
        selectedItemID = sortedItems.first?.id
        startMonitoring()
    }

    var sortedItems: [ClipboardEntry] {
        items.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    var filteredItems: [ClipboardEntry] {
        sortedItems.filter { item in
            let matchesTag: Bool
            if let selectedTag {
                if selectedTag == ClipboardTag.uncategorized {
                    matchesTag = item.tags.isEmpty
                } else {
                    matchesTag = item.tags.contains(selectedTag)
                }
            } else {
                matchesTag = true
            }

            guard matchesTag else { return false }

            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty else { return true }

            return item.searchableText.localizedCaseInsensitiveContains(query)
                || item.tags.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    var allTags: [String] {
        Array(Set(items.flatMap(\.tags))).sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
    }

    var selectedItem: ClipboardEntry? {
        guard let selectedItemID else { return nil }
        return items.first { $0.id == selectedItemID }
    }

    var storagePathText: String {
        storageURL.path
    }

    func startMonitoring() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollPasteboard()
            }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func toggleMonitoring() {
        isMonitoring.toggle()
    }

    func pollPasteboard() {
        guard isMonitoring else { return }

        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount

        guard let entry = Self.makeEntry(from: pasteboard) else { return }
        record(entry)
    }

    func record(_ text: String) {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { return }

        record(ClipboardEntry(kind: .text, content: text))
    }

    func record(_ entry: ClipboardEntry) {
        let now = Date()
        var newEntry = entry
        newEntry.updatedAt = now

        for tag in Self.inferTags(for: newEntry) where !newEntry.tags.contains(tag) {
            newEntry.tags.append(tag)
        }
        newEntry.tags.sort {
            $0.localizedStandardCompare($1) == .orderedAscending
        }

        if let existingIndex = items.firstIndex(where: { $0.hasSamePayload(as: newEntry) }) {
            items[existingIndex].updatedAt = now
            items[existingIndex].copyCount += 1
            selectedItemID = items[existingIndex].id
        } else {
            items.append(newEntry)
            selectedItemID = newEntry.id
        }

        trimToCapacity()
        save()
    }

    func copy(_ item: ClipboardEntry) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        switch item.kind {
        case .text:
            pasteboard.setString(item.content, forType: .string)
        case .image:
            if let payloadData = item.payloadData {
                if let image = NSImage(data: payloadData) {
                    pasteboard.writeObjects([image])
                }
                pasteboard.setData(payloadData, forType: .pngData)
            } else {
                pasteboard.setString(item.content, forType: .string)
            }
        case .file:
            let urls = item.fileURLs.map { URL(fileURLWithPath: $0) }
            if urls.isEmpty || !pasteboard.writeObjects(urls as [NSURL]) {
                pasteboard.setString(item.content, forType: .string)
            }
        case .richText:
            if let payloadData = item.payloadData {
                pasteboard.setData(payloadData, forType: .rtfData)
            }
            pasteboard.setString(item.content, forType: .string)
        case .pdf:
            if let payloadData = item.payloadData {
                pasteboard.setData(payloadData, forType: .pdfData)
            } else {
                pasteboard.setString(item.content, forType: .string)
            }
        case .html:
            if let payloadData = item.payloadData {
                pasteboard.setData(payloadData, forType: .htmlData)
            }
            pasteboard.setString(item.content, forType: .string)
        case .other:
            if let payloadData = item.payloadData, let pasteboardType = item.pasteboardType {
                pasteboard.setData(payloadData, forType: NSPasteboard.PasteboardType(pasteboardType))
            } else {
                pasteboard.setString(item.content, forType: .string)
            }
        }

        lastChangeCount = pasteboard.changeCount

        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].updatedAt = Date()
            items[index].copyCount += 1
            save()
        }
    }

    func copySelectedItem() {
        guard let selectedItem else { return }
        copy(selectedItem)
    }

    func togglePin(_ item: ClipboardEntry) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].isPinned.toggle()
        items[index].updatedAt = Date()
        save()
    }

    func delete(_ item: ClipboardEntry) {
        items.removeAll { $0.id == item.id }
        if selectedItemID == item.id {
            selectedItemID = filteredItems.first?.id ?? sortedItems.first?.id
        }
        save()
    }

    func deleteSelectedItem() {
        guard let selectedItem else { return }
        delete(selectedItem)
    }

    func addTag(_ tag: String, to item: ClipboardEntry) {
        let cleanTag = Self.cleanTag(tag)
        guard !cleanTag.isEmpty else { return }
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        guard !items[index].tags.contains(cleanTag) else { return }

        items[index].tags.append(cleanTag)
        items[index].tags.sort {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
        items[index].updatedAt = Date()
        save()
    }

    func removeTag(_ tag: String, from item: ClipboardEntry) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].tags.removeAll { $0 == tag }
        items[index].updatedAt = Date()
        if selectedTag == tag && !items.contains(where: { $0.tags.contains(tag) }) {
            selectedTag = nil
        }
        save()
    }

    func selectTag(_ tag: String?) {
        selectedTag = tag
        selectedItemID = filteredItems.first?.id
    }

    func clearSearch() {
        searchText = ""
        selectedItemID = filteredItems.first?.id ?? sortedItems.first?.id
    }

    private func load() {
        do {
            let sourceURL = Self.existingStorageURL(primaryURL: storageURL)
            let data = try Data(contentsOf: sourceURL)
            let archive = try JSONDecoder.clipboard.decode(ClipboardArchive.self, from: data)
            items = archive.items
            trimToCapacity()
        } catch CocoaError.fileReadNoSuchFile {
            items = []
        } catch {
            items = []
            NSLog("CopyTrail load failed: \(error.localizedDescription)")
        }
    }

    private func save() {
        do {
            try Foundation.FileManager().createDirectory(
                at: storageURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let archive = ClipboardArchive(version: 1, items: items)
            let data = try JSONEncoder.clipboard.encode(archive)
            try data.write(to: storageURL, options: [.atomic])
            lastSavedAt = Date()
        } catch {
            NSLog("CopyTrail save failed: \(error.localizedDescription)")
        }
    }

    private func trimToCapacity() {
        guard items.count > Self.capacity else { return }

        let pinned = items.filter(\.isPinned)
        let unpinned = items
            .filter { !$0.isPinned }
            .sorted { $0.updatedAt > $1.updatedAt }

        var kept = pinned + unpinned
        kept.sort {
            if $0.isPinned != $1.isPinned {
                return $0.isPinned && !$1.isPinned
            }
            return $0.updatedAt > $1.updatedAt
        }
        items = Array(kept.prefix(Self.capacity))
    }

    private static func makeStorageURL() -> URL {
        let fileManager = Foundation.FileManager()
        let base = fileManager.urls(for: Foundation.FileManager.SearchPathDirectory.applicationSupportDirectory, in: Foundation.FileManager.SearchPathDomainMask.userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser
        return base
            .appendingPathComponent("CopyTrail", isDirectory: true)
            .appendingPathComponent("history.json", isDirectory: false)
    }

    private static func existingStorageURL(primaryURL: URL) -> URL {
        let fileManager = Foundation.FileManager()
        if fileManager.fileExists(atPath: primaryURL.path) {
            return primaryURL
        }

        let legacyURL = makeLegacyStorageURL()
        if fileManager.fileExists(atPath: legacyURL.path) {
            return legacyURL
        }

        return primaryURL
    }

    private static func makeLegacyStorageURL() -> URL {
        let fileManager = Foundation.FileManager()
        let base = fileManager.urls(for: Foundation.FileManager.SearchPathDirectory.applicationSupportDirectory, in: Foundation.FileManager.SearchPathDomainMask.userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser
        return base
            .appendingPathComponent("MacCopyTag", isDirectory: true)
            .appendingPathComponent("history.json", isDirectory: false)
    }

    private static func inferTags(for entry: ClipboardEntry) -> [String] {
        var tags: [String] = []
        let text = entry.content
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        if entry.kind != .text {
            tags.append(entry.kind.label)
        }

        if trimmed.range(of: #"^https?://"#, options: .regularExpression) != nil {
            tags.append("链接")
        }

        if trimmed.contains("@"),
           trimmed.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil {
            tags.append("邮箱")
        }

        if trimmed.range(of: #"[{};]|(func|class|struct|const|let|var|import)\s"#, options: .regularExpression) != nil {
            tags.append("代码")
        }

        if trimmed.count > 220 {
            tags.append("长文本")
        }

        if entry.payloadData == nil && entry.kind != .text && entry.kind != .file {
            tags.append("仅摘要")
        }

        return Array(Set(tags)).sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
    }

    private static func makeEntry(from pasteboard: NSPasteboard) -> ClipboardEntry? {
        let typeNames = pasteboard.types?.map(\.rawValue) ?? []

        if let fileEntry = makeFileEntry(from: pasteboard, typeNames: typeNames) {
            return fileEntry
        }

        if let rawPDFData = pasteboard.data(forType: .pdfData) {
            return ClipboardEntry(
                kind: .pdf,
                content: limitedData(rawPDFData) == nil ? "PDF 文档（超过 20 MB，仅保存摘要）" : "PDF 文档",
                payloadData: limitedData(rawPDFData),
                pasteboardType: NSPasteboard.PasteboardType.pdfData.rawValue,
                typeNames: typeNames
            )
        }

        if let imageEntry = makeImageEntry(from: pasteboard, typeNames: typeNames) {
            return imageEntry
        }

        if let rawRTFData = pasteboard.data(forType: .rtfData) {
            let text = attributedString(fromRTF: rawRTFData) ?? pasteboard.string(forType: .string) ?? "富文本内容"
            return ClipboardEntry(
                kind: .richText,
                content: text,
                payloadData: limitedData(rawRTFData),
                pasteboardType: NSPasteboard.PasteboardType.rtfData.rawValue,
                typeNames: typeNames
            )
        }

        if let rawHTMLData = pasteboard.data(forType: .htmlData) {
            let text = pasteboard.string(forType: .string)
                ?? readableHTML(from: rawHTMLData)
                ?? "网页内容"
            return ClipboardEntry(
                kind: .html,
                content: text,
                payloadData: limitedData(rawHTMLData),
                pasteboardType: NSPasteboard.PasteboardType.htmlData.rawValue,
                typeNames: typeNames
            )
        }

        if let text = pasteboard.string(forType: .string) {
            let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normalized.isEmpty else { return nil }
            return ClipboardEntry(kind: .text, content: text, typeNames: typeNames)
        }

        return makeGenericEntry(from: pasteboard, typeNames: typeNames)
    }

    private static func makeFileEntry(from pasteboard: NSPasteboard, typeNames: [String]) -> ClipboardEntry? {
        guard let objects = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ), !objects.isEmpty else {
            return nil
        }

        let urls = objects.compactMap { object -> URL? in
            if let url = object as? URL {
                return url
            }
            if let nsURL = object as? NSURL {
                return nsURL as URL
            }
            return nil
        }
        .filter(\.isFileURL)

        guard !urls.isEmpty else { return nil }

        let paths = urls.map(\.path)
        let names = urls.map(\.lastPathComponent).filter { !$0.isEmpty }
        let content: String
        if names.count <= 3 {
            content = names.joined(separator: ", ")
        } else {
            content = names.prefix(3).joined(separator: ", ") + " 等 \(names.count) 个文件"
        }

        return ClipboardEntry(
            kind: .file,
            content: content,
            fileURLs: paths,
            pasteboardType: NSPasteboard.PasteboardType.fileURLData.rawValue,
            typeNames: typeNames
        )
    }

    private static func makeImageEntry(from pasteboard: NSPasteboard, typeNames: [String]) -> ClipboardEntry? {
        if let rawPNGData = pasteboard.data(forType: .pngData) {
            return ClipboardEntry(
                kind: .image,
                content: limitedData(rawPNGData) == nil ? "剪贴板图片（超过 20 MB，仅保存摘要）" : "剪贴板图片",
                payloadData: limitedData(rawPNGData),
                pasteboardType: NSPasteboard.PasteboardType.pngData.rawValue,
                typeNames: typeNames
            )
        }

        if let rawTIFFData = pasteboard.data(forType: .tiffData) {
            let imageData = pngData(fromTIFFData: rawTIFFData) ?? rawTIFFData
            return ClipboardEntry(
                kind: .image,
                content: limitedData(imageData) == nil ? "剪贴板图片（超过 20 MB，仅保存摘要）" : "剪贴板图片",
                payloadData: limitedData(imageData),
                pasteboardType: NSPasteboard.PasteboardType.pngData.rawValue,
                typeNames: typeNames
            )
        }

        guard let image = NSImage(pasteboard: pasteboard),
              let imageData = pngData(from: image) else {
            return nil
        }

        return ClipboardEntry(
            kind: .image,
            content: limitedData(imageData) == nil ? "剪贴板图片（超过 20 MB，仅保存摘要）" : "剪贴板图片",
            payloadData: limitedData(imageData),
            pasteboardType: NSPasteboard.PasteboardType.pngData.rawValue,
            typeNames: typeNames
        )
    }

    private static func makeGenericEntry(from pasteboard: NSPasteboard, typeNames: [String]) -> ClipboardEntry? {
        let ignoredTypes: Set<String> = [
            NSPasteboard.PasteboardType.string.rawValue,
            NSPasteboard.PasteboardType.fileURLData.rawValue,
            NSPasteboard.PasteboardType.pngData.rawValue,
            NSPasteboard.PasteboardType.tiffData.rawValue,
            NSPasteboard.PasteboardType.pdfData.rawValue,
            NSPasteboard.PasteboardType.rtfData.rawValue,
            NSPasteboard.PasteboardType.htmlData.rawValue
        ]

        for type in pasteboard.types ?? [] where !ignoredTypes.contains(type.rawValue) {
            guard let data = limitedData(pasteboard.data(forType: type)) else { continue }
            return ClipboardEntry(
                kind: .other,
                content: type.rawValue,
                payloadData: data,
                pasteboardType: type.rawValue,
                typeNames: typeNames
            )
        }

        return nil
    }

    private static func limitedData(_ data: Data?) -> Data? {
        guard let data, data.count <= maxStoredPayloadBytes else { return nil }
        return data
    }

    private static func pngData(from image: NSImage) -> Data? {
        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            return nil
        }

        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        return bitmap.representation(using: .png, properties: [:])
    }

    private static func pngData(fromTIFFData data: Data) -> Data? {
        guard let bitmap = NSBitmapImageRep(data: data) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    private static func attributedString(fromRTF data: Data) -> String? {
        let attributed = try? NSAttributedString(
            data: data,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        )
        let text = attributed?.string.trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }

    private static func readableHTML(from data: Data) -> String? {
        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .unicode) else {
            return nil
        }

        let text = html
            .replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private static func cleanTag(_ tag: String) -> String {
        tag
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
    }
}

private extension NSPasteboard.PasteboardType {
    static let pngData = NSPasteboard.PasteboardType("public.png")
    static let tiffData = NSPasteboard.PasteboardType("public.tiff")
    static let pdfData = NSPasteboard.PasteboardType("com.adobe.pdf")
    static let rtfData = NSPasteboard.PasteboardType("public.rtf")
    static let htmlData = NSPasteboard.PasteboardType("public.html")
    static let fileURLData = NSPasteboard.PasteboardType("public.file-url")
}

enum ClipboardTag {
    static let uncategorized = "__uncategorized__"
}

private extension JSONEncoder {
    static var clipboard: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

private extension JSONDecoder {
    static var clipboard: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
