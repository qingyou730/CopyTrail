import AppKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: ClipboardStore

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(nsColor: .windowBackgroundColor),
                    Color.accentColor.opacity(0.10),
                    Color(nsColor: .controlBackgroundColor)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            HStack(spacing: 0) {
                SidebarView()
                    .frame(width: 244)

                Divider().opacity(0.45)

                ClipboardListView()
                    .frame(minWidth: 360)

                Divider().opacity(0.45)

                DetailView()
                    .frame(minWidth: 360)
            }
        }
        .foregroundStyle(.primary)
        .onChange(of: store.filteredItems) { _, items in
            guard let selectedID = store.selectedItemID else {
                store.selectedItemID = items.first?.id
                return
            }
            if !items.contains(where: { $0.id == selectedID }) {
                store.selectedItemID = items.first?.id
            }
        }
    }
}

private struct SidebarView: View {
    @EnvironmentObject private var store: ClipboardStore

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.accentColor.gradient)
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("CopyTrail")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                        Text("多类型剪贴板历史")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                CapacityMeter(count: store.items.count, capacity: ClipboardStore.capacity)
                    .padding(.top, 12)
            }

            VStack(alignment: .leading, spacing: 8) {
                SidebarHeader(title: "分类")

                TagButton(
                    title: "全部",
                    count: store.items.count,
                    systemImage: "tray.full",
                    isSelected: store.selectedTag == nil
                ) {
                    store.selectTag(nil)
                }

                TagButton(
                    title: "未分类",
                    count: store.items.filter(\.tags.isEmpty).count,
                    systemImage: "tag.slash",
                    isSelected: store.selectedTag == ClipboardTag.uncategorized
                ) {
                    store.selectTag(ClipboardTag.uncategorized)
                }

                ForEach(store.allTags, id: \.self) { tag in
                    TagButton(
                        title: tag,
                        count: store.items.filter { $0.tags.contains(tag) }.count,
                        systemImage: "number",
                        isSelected: store.selectedTag == tag
                    ) {
                        store.selectTag(tag)
                    }
                }
            }

            Spacer(minLength: 16)

            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: $store.isMonitoring) {
                    Label("自动记录", systemImage: store.isMonitoring ? "dot.radiowaves.left.and.right" : "pause.circle")
                }
                .toggleStyle(.switch)

                Text(store.storagePathText)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }
        }
        .padding(.top, 30)
        .padding(.horizontal, 18)
        .padding(.bottom, 18)
        .background(VisualEffectView(material: .sidebar, blendingMode: .behindWindow))
    }
}

private struct ClipboardListView: View {
    @EnvironmentObject private var store: ClipboardStore

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    SearchField(text: $store.searchText)

                    Button {
                        store.clearSearch()
                    } label: {
                        Image(systemName: "xmark")
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .opacity(store.searchText.isEmpty ? 0.35 : 1)
                    .disabled(store.searchText.isEmpty)
                    .help("清空搜索")
                }

                HStack {
                    Text("\(store.filteredItems.count) 条记录")
                        .font(.headline)
                    Spacer()
                    Text("最多 \(ClipboardStore.capacity) 条")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 28)
            .padding(.horizontal, 20)
            .padding(.bottom, 14)

            if store.filteredItems.isEmpty {
                EmptyListView()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(store.filteredItems) { item in
                            ClipboardRow(
                                item: item,
                                isSelected: store.selectedItemID == item.id
                            )
                            .onTapGesture {
                                store.selectedItemID = item.id
                            }
                            .contextMenu {
                                Button("复制") { store.copy(item) }
                                Button(item.isPinned ? "取消置顶" : "置顶") { store.togglePin(item) }
                                Divider()
                                Button("删除", role: .destructive) { store.delete(item) }
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.38))
    }
}

private struct DetailView: View {
    @EnvironmentObject private var store: ClipboardStore
    @State private var tagDraft = ""

    var body: some View {
        VStack(spacing: 0) {
            if let item = store.selectedItem {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.isPinned ? "置顶记录" : "记录详情")
                                .font(.title3.bold())
                            Text("\(item.kind.label) · \(item.updatedAt.detailText) · \(item.byteCountText) · \(item.copyCount) 次")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            store.togglePin(item)
                        } label: {
                            Image(systemName: item.isPinned ? "pin.fill" : "pin")
                                .frame(width: 32, height: 32)
                        }
                        .buttonStyle(.plain)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .help(item.isPinned ? "取消置顶" : "置顶")

                        Button {
                            store.copy(item)
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                                .frame(height: 32)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)

                        Button(role: .destructive) {
                            store.delete(item)
                        } label: {
                            Image(systemName: "trash")
                                .frame(width: 32, height: 32)
                        }
                        .buttonStyle(.plain)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .help("删除")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SidebarHeader(title: "Tag")

                        FlowLayout(spacing: 8) {
                            ForEach(item.tags, id: \.self) { tag in
                                TagChip(title: tag) {
                                    store.removeTag(tag, from: item)
                                }
                            }

                            HStack(spacing: 8) {
                                TextField("新增 tag", text: $tagDraft)
                                    .textFieldStyle(.plain)
                                    .frame(minWidth: 82, maxWidth: 140)
                                    .onSubmit {
                                        addTag(to: item)
                                    }

                                Button {
                                    addTag(to: item)
                                } label: {
                                    Image(systemName: "plus")
                                }
                                .buttonStyle(.plain)
                                .disabled(tagDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                .help("添加 tag")
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SidebarHeader(title: "内容")

                        PayloadPreviewView(item: item)
                    }
                }
                .padding(.top, 28)
                .padding(.horizontal, 22)
                .padding(.bottom, 22)
            } else {
                EmptyDetailView()
            }
        }
        .background(VisualEffectView(material: .contentBackground, blendingMode: .behindWindow))
    }

    private func addTag(to item: ClipboardEntry) {
        store.addTag(tagDraft, to: item)
        tagDraft = ""
    }
}

private struct ClipboardRow: View {
    @EnvironmentObject private var store: ClipboardStore
    let item: ClipboardEntry
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(item.isPinned ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12))
                    Image(systemName: item.isPinned ? "pin.fill" : item.kind.systemImageName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(item.isPinned ? Color.accentColor : .secondary)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 6) {
                    Text(item.preview.isEmpty ? "空白文本" : item.preview)
                        .font(.system(size: 14, weight: .medium))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Text(item.kind.label)
                        Text(item.updatedAt.relativeText)
                        Text(item.byteCountText)
                        if item.copyCount > 1 {
                            Text("\(item.copyCount) 次")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Button {
                    store.copy(item)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .opacity(isSelected ? 1 : 0.72)
                .help("复制")
            }

            if !item.tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(item.tags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color(nsColor: .windowBackgroundColor).opacity(0.72))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isSelected ? Color.accentColor.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 1)
        }
        .contentShape(Rectangle())
    }
}

private struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("搜索内容或 tag", text: $text)
                .textFieldStyle(.plain)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Color(nsColor: .textBackgroundColor).opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.quaternary, lineWidth: 1)
        }
    }
}

private struct CapacityMeter: View {
    let count: Int
    let capacity: Int

    private var progress: Double {
        min(Double(count) / Double(capacity), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(count)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text("/ \(capacity)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("本地存储")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.quaternary)
                    Capsule()
                        .fill(Color.accentColor.gradient)
                        .frame(width: proxy.size.width * progress)
                }
            }
            .frame(height: 6)
        }
    }
}

private struct SidebarHeader: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}

private struct TagButton: View {
    let title: String
    let count: Int
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 18)
                Text(title)
                    .lineLimit(1)
                Spacer()
                Text("\(count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: Capsule())
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(isSelected ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .foregroundStyle(isSelected ? Color.accentColor : .primary)
        }
        .buttonStyle(.plain)
    }
}

private struct TagChip: View {
    let title: String
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.caption.weight(.medium))
            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
            }
            .buttonStyle(.plain)
            .help("移除 tag")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.14), in: Capsule())
        .foregroundStyle(Color.accentColor)
    }
}

private struct EmptyListView: View {
    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(.secondary)
            Text("没有匹配记录")
                .font(.headline)
            Text("复制文本、图片、文件或 PDF 后会自动出现在这里")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

private struct PayloadPreviewView: View {
    let item: ClipboardEntry

    var body: some View {
        Group {
            switch item.kind {
            case .image:
                ImagePayloadPreview(item: item)
            case .file:
                FilePayloadPreview(item: item)
            case .pdf, .other:
                BinaryPayloadPreview(item: item)
            case .text, .richText, .html:
                TextPayloadPreview(item: item)
            }
        }
    }
}

private struct ImagePayloadPreview: View {
    let item: ClipboardEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let payloadData = item.payloadData, let image = NSImage(data: payloadData) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 360)
                    .padding(14)
                    .background(Color(nsColor: .textBackgroundColor).opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(.quaternary, lineWidth: 1)
                    }
            } else {
                BinaryPayloadPreview(item: item)
            }

            MetadataLine(title: "类型", value: item.pasteboardType ?? item.kind.label)
        }
    }
}

private struct FilePayloadPreview: View {
    let item: ClipboardEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(item.fileURLs, id: \.self) { path in
                    HStack(spacing: 10) {
                        Image(systemName: "doc")
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(URL(fileURLWithPath: path).lastPathComponent)
                                .font(.system(size: 14, weight: .medium))
                                .lineLimit(1)
                            Text(path)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: 8)
                    }
                    .padding(12)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .padding(14)
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.quaternary, lineWidth: 1)
        }
    }
}

private struct TextPayloadPreview: View {
    let item: ClipboardEntry

    var body: some View {
        ScrollView {
            Text(item.content)
                .font(.system(size: 14, design: item.kind == .text ? .monospaced : .default))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(16)
        }
        .background(Color(nsColor: .textBackgroundColor).opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.quaternary, lineWidth: 1)
        }
    }
}

private struct BinaryPayloadPreview: View {
    let item: ClipboardEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                    Image(systemName: item.kind.systemImageName)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.preview)
                        .font(.headline)
                        .lineLimit(2)
                    Text(item.payloadData == nil ? "保存了摘要，可用时会复制回剪贴板" : "已保存原始剪贴板数据")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            MetadataLine(title: "内容类型", value: item.kind.label)
            MetadataLine(title: "剪贴板类型", value: item.pasteboardType ?? "未知")
            if !item.typeNames.isEmpty {
                MetadataLine(title: "可用类型", value: item.typeNames.prefix(4).joined(separator: ", "))
            }
        }
        .padding(16)
        .background(Color(nsColor: .textBackgroundColor).opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.quaternary, lineWidth: 1)
        }
    }
}

private struct MetadataLine: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(.caption)
                .textSelection(.enabled)
                .lineLimit(3)
            Spacer(minLength: 0)
        }
    }
}

private struct EmptyDetailView: View {
    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "sidebar.right")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(.secondary)
            Text("选择一条记录")
                .font(.headline)
            Text("可复制、删除、置顶或编辑 tag")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return layout(sizes: sizes, proposalWidth: proposal.width ?? 0).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let placements = layout(sizes: sizes, proposalWidth: bounds.width).placements

        for index in subviews.indices {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + placements[index].x, y: bounds.minY + placements[index].y),
                proposal: ProposedViewSize(sizes[index])
            )
        }
    }

    private func layout(sizes: [CGSize], proposalWidth: CGFloat) -> (size: CGSize, placements: [CGPoint]) {
        guard !sizes.isEmpty else { return (.zero, []) }
        let maxWidth = proposalWidth > 0 ? proposalWidth : sizes.map(\.width).max() ?? 0

        var placements: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for size in sizes {
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }

            placements.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }

        return (CGSize(width: maxWidth, height: y + rowHeight), placements)
    }
}
