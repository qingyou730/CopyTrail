import AppKit
import SwiftUI

private enum SupportPanel: Identifiable, Equatable {
    case groupChat
    case reward

    var id: String {
        switch self {
        case .groupChat: "groupChat"
        case .reward: "reward"
        }
    }

    var titleKey: LocalizedTextKey {
        switch self {
        case .groupChat: .groupChat
        case .reward: .reward
        }
    }

    var subtitleKey: LocalizedTextKey {
        switch self {
        case .groupChat: .groupChatSubtitle
        case .reward: .rewardSubtitle
        }
    }

    var imageName: String {
        switch self {
        case .groupChat: "GroupChat"
        case .reward: "Reward"
        }
    }

    var systemImage: String {
        switch self {
        case .groupChat: "bubble.left.and.bubble.right"
        case .reward: "heart"
        }
    }
}

struct CompactPopoverView: View {
    @EnvironmentObject private var store: ClipboardStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @State private var query = ""
    @State private var selectedKind: ClipboardContentKind?
    @State private var selectedTag: String?
    @State private var pinnedOnly = false
    @State private var showsSettings = false
    @State private var activeSupportPanel: SupportPanel?

    let onClose: () -> Void

    private var filteredItems: [ClipboardEntry] {
        store.sortedItems.filter { item in
            if pinnedOnly && !item.isPinned {
                return false
            }

            if let selectedKind, item.kind != selectedKind {
                return false
            }

            if let selectedTag, !item.tags.contains(selectedTag) {
                return false
            }

            let cleanQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanQuery.isEmpty else { return true }

            return item.searchableText.localizedCaseInsensitiveContains(cleanQuery)
        }
    }

    var body: some View {
        ZStack {
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()

            popoverTint
                .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                searchBar
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                if showsSettings {
                    preferenceControls
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                filterRail
                    .padding(.top, 12)

                Divider()
                    .padding(.top, 12)
                    .opacity(0.45)

                if filteredItems.isEmpty {
                    compactEmptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(filteredItems.prefix(80)) { item in
                                CompactHistoryRow(item: item) {
                                    store.copy(item)
                                    onClose()
                                } onPin: {
                                    store.togglePin(item)
                                } onDelete: {
                                    store.delete(item)
                                }
                            }
                        }
                        .padding(14)
                    }
                    .frame(maxHeight: .infinity)
                }

                footer
            }

            if let activeSupportPanel {
                QRCodeOverlay(panel: activeSupportPanel) {
                    self.activeSupportPanel = nil
                }
                .transition(.scale(scale: 0.96).combined(with: .opacity))
                .zIndex(10)
            }
        }
        .preferredColorScheme(settings.theme.colorScheme)
        .animation(.spring(response: 0.24, dampingFraction: 0.88), value: showsSettings)
        .animation(.spring(response: 0.25, dampingFraction: 0.9), value: activeSupportPanel)
        .frame(width: 392, height: 612)
    }

    private var popoverTint: some View {
        LinearGradient(
            colors: colorScheme == .dark
                ? [
                    Color(red: 0.05, green: 0.07, blue: 0.10).opacity(0.72),
                    Color(red: 0.04, green: 0.18, blue: 0.17).opacity(0.32),
                    Color.black.opacity(0.24)
                ]
                : [
                    Color.white.opacity(0.56),
                    Color(red: 0.90, green: 0.97, blue: 0.98).opacity(0.46),
                    Color(red: 0.94, green: 0.95, blue: 0.98).opacity(0.38)
                ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var header: some View {
        HStack(spacing: 10) {
            AppIconBadge()

            VStack(alignment: .leading, spacing: 2) {
                Text("CopyTrail")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                Text("\(store.items.count)/\(ClipboardStore.capacity) · \(store.isMonitoring ? settings.text(.autoRecording) : settings.text(.monitoringPaused))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                store.isMonitoring.toggle()
            } label: {
                Image(systemName: store.isMonitoring ? "pause.fill" : "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .help(store.isMonitoring ? settings.text(.pauseRecording) : settings.text(.resumeRecording))

            Button {
                showsSettings.toggle()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .foregroundStyle(showsSettings ? Color.accentColor : Color.primary)
            .background(showsSettings ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .help(settings.text(.appearance) + " / " + settings.text(.language))

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .help(settings.text(.close))
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(headerFill)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(colorScheme == .dark ? 0.10 : 0.55), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.08), radius: 12, x: 0, y: 8)
        .padding(.top, 12)
        .padding(.horizontal, 14)
    }

    private var headerFill: some ShapeStyle {
        LinearGradient(
            colors: colorScheme == .dark
                ? [Color.white.opacity(0.08), Color.white.opacity(0.035)]
                : [Color.white.opacity(0.88), Color.white.opacity(0.54)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var searchBar: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField(settings.text(.searchPlaceholder), text: $query)
                .textFieldStyle(.plain)

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 36)
        .background(Color(nsColor: .textBackgroundColor).opacity(colorScheme == .dark ? 0.42 : 0.78), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(colorScheme == .dark ? 0.09 : 0.45), lineWidth: 1)
        }
    }

    private var preferenceControls: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                CompactPreferenceLabel(title: settings.text(.appearance), systemImage: "circle.lefthalf.filled")
                Spacer(minLength: 4)
                ForEach(AppTheme.allCases) { theme in
                    CompactPreferenceChip(
                        title: settings.themeLabel(theme),
                        isSelected: settings.theme == theme
                    ) {
                        settings.theme = theme
                    }
                }
            }

            HStack(spacing: 8) {
                CompactPreferenceLabel(title: settings.text(.language), systemImage: "globe")
                Spacer(minLength: 4)
                ForEach(AppLanguage.allCases) { language in
                    CompactPreferenceChip(
                        title: settings.languageLabel(language),
                        isSelected: settings.language == language
                    ) {
                        settings.language = language
                    }
                }
            }
        }
        .padding(10)
        .background(Color(nsColor: .textBackgroundColor).opacity(colorScheme == .dark ? 0.30 : 0.56), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(colorScheme == .dark ? 0.08 : 0.36), lineWidth: 1)
        }
    }

    private var filterRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                CompactFilterChip(title: settings.text(.all), systemImage: "tray.full", isSelected: !pinnedOnly && selectedKind == nil && selectedTag == nil) {
                    pinnedOnly = false
                    selectedKind = nil
                    selectedTag = nil
                }

                CompactFilterChip(title: settings.text(.pinned), systemImage: "pin.fill", isSelected: pinnedOnly) {
                    pinnedOnly.toggle()
                }

                ForEach([ClipboardContentKind.text, .image, .file, .pdf], id: \.self) { kind in
                    CompactFilterChip(title: settings.kindLabel(kind), systemImage: kind.systemImageName, isSelected: selectedKind == kind) {
                        selectedKind = selectedKind == kind ? nil : kind
                        selectedTag = nil
                    }
                }

                ForEach(store.allTags.prefix(12), id: \.self) { tag in
                    CompactFilterChip(title: tag, systemImage: "number", isSelected: selectedTag == tag) {
                        selectedTag = selectedTag == tag ? nil : tag
                        selectedKind = nil
                    }
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private var compactEmptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(.secondary)
            Text(settings.text(.noMatches))
                .font(.headline)
            Text(settings.text(.emptySubtitle))
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var footer: some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                SupportActionButton(
                    title: settings.text(.groupChat),
                    systemImage: "bubble.left.and.bubble.right"
                ) {
                    activeSupportPanel = .groupChat
                }

                SupportActionButton(
                    title: settings.text(.reward),
                    systemImage: "heart"
                ) {
                    activeSupportPanel = .reward
                }
            }

            HStack(spacing: 8) {
                Label(settings.text(.clickToCopy), systemImage: "cursorarrow.click.2")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(settings.text(.quit)) {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(nsColor: .textBackgroundColor).opacity(colorScheme == .dark ? 0.20 : 0.38))
    }
}

private struct QRCodeOverlay: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme

    let panel: SupportPanel
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(colorScheme == .dark ? 0.44 : 0.22)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.accentColor.opacity(0.15))
                        Image(systemName: panel.systemImage)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .frame(width: 34, height: 34)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(settings.text(panel.titleKey))
                            .font(.headline)
                        Text(settings.text(panel.subtitleKey))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .help(settings.text(.closeQRCode))
                }

                qrImage
            }
            .padding(14)
            .frame(width: 350, height: 548)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(colorScheme == .dark ? 0.10 : 0.55), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.42 : 0.18), radius: 26, x: 0, y: 18)
        }
    }

    private var cardFill: some ShapeStyle {
        LinearGradient(
            colors: colorScheme == .dark
                ? [Color(red: 0.13, green: 0.15, blue: 0.18), Color(red: 0.08, green: 0.10, blue: 0.12)]
                : [Color.white, Color(red: 0.95, green: 0.98, blue: 0.99)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    @ViewBuilder
    private var qrImage: some View {
        if let image = Self.loadImage(named: panel.imageName) {
            ScrollView(showsIndicators: false) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 310)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.black.opacity(0.06), lineWidth: 1)
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "photo")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(.secondary)
                Text(panel.imageName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private static func loadImage(named name: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "jpg") {
            return NSImage(contentsOf: url)
        }
        return NSImage(named: name)
    }
}

private struct SupportActionButton: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .bold))
                Text(title)
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .foregroundStyle(Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor).opacity(colorScheme == .dark ? 0.30 : 0.66))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(colorScheme == .dark ? 0.08 : 0.38), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

private struct CompactHistoryRow: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovering = false

    let item: ClipboardEntry
    let onCopy: () -> Void
    let onPin: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onCopy) {
            HStack(alignment: .top, spacing: 10) {
                thumbnail

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(settings.kindLabel(item.kind))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())

                        if item.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(Color.accentColor)
                        }

                        Spacer(minLength: 4)

                        Text(item.updatedAt.relativeText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    Text(item.preview.isEmpty ? settings.text(.emptyContent) : item.preview)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if !item.tags.isEmpty {
                        HStack(spacing: 5) {
                            ForEach(item.tags.prefix(3), id: \.self) { tag in
                                Text(tag)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }

                VStack(spacing: 5) {
                    miniButton(systemImage: item.isPinned ? "pin.slash" : "pin", action: onPin, help: item.isPinned ? settings.text(.unpin) : settings.text(.pin))
                    miniButton(systemImage: "trash", action: onDelete, help: settings.text(.delete))
                }
                .opacity(isHovering || item.isPinned ? 1 : 0.22)
            }
            .padding(10)
            .background(rowBackground)
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(rowStroke, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(isHovering ? (colorScheme == .dark ? 0.22 : 0.10) : 0), radius: 10, x: 0, y: 6)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .contextMenu {
            Button(settings.text(.copy)) { onCopy() }
            Button(item.isPinned ? settings.text(.unpin) : settings.text(.pin)) { onPin() }
            Divider()
            Button(settings.text(.delete), role: .destructive) { onDelete() }
        }
    }

    private var rowBackground: some ShapeStyle {
        LinearGradient(
            colors: colorScheme == .dark
                ? [
                    Color.white.opacity(isHovering ? 0.095 : 0.065),
                    Color.white.opacity(isHovering ? 0.055 : 0.032)
                ]
                : [
                    Color.white.opacity(isHovering ? 0.94 : 0.80),
                    Color(nsColor: .controlBackgroundColor).opacity(isHovering ? 0.82 : 0.62)
                ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var rowStroke: Color {
        if item.isPinned {
            return Color.accentColor.opacity(0.38)
        }
        if isHovering {
            return Color.accentColor.opacity(0.20)
        }
        return Color.white.opacity(colorScheme == .dark ? 0.08 : 0.32)
    }

    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(item.isPinned ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.11))

            if item.kind == .image,
               let data = item.payloadData,
               let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 42, height: 42)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                Image(systemName: item.isPinned ? "pin.fill" : item.kind.systemImageName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(item.isPinned ? Color.accentColor : .secondary)
            }
        }
        .frame(width: 42, height: 42)
    }

    private func miniButton(systemImage: String, action: @escaping () -> Void, help: String) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.plain)
        .background(Color.secondary.opacity(colorScheme == .dark ? 0.16 : 0.10), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .help(help)
    }
}

private struct CompactFilterChip: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor : Color(nsColor: .textBackgroundColor).opacity(colorScheme == .dark ? 0.32 : 0.64))
            )
        }
        .buttonStyle(.plain)
    }
}

private struct CompactPreferenceLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
            Text(title)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(.secondary)
        .frame(width: 64, alignment: .leading)
    }
}

private struct CompactPreferenceChip: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 9)
                .frame(height: 25)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isSelected ? Color.accentColor : Color.secondary.opacity(colorScheme == .dark ? 0.16 : 0.10))
                )
        }
        .buttonStyle(.plain)
    }
}

private struct AppIconBadge: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.08, green: 0.16, blue: 0.32), Color(red: 0.04, green: 0.72, blue: 0.61)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: 36, height: 36)
        .shadow(color: Color.accentColor.opacity(0.22), radius: 8, x: 0, y: 3)
    }
}
