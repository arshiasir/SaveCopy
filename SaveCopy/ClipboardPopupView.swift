import SwiftUI

struct ClipboardPopupView: View {
    let store: ClipboardStore
    let updateManager: UpdateManager
    @Bindable var state: PopupState
    let cardSize: NSSize
    let outerPadding: CGFloat
    let shortcutLabel: () -> String
    let onSelect: (ClipboardItem) -> Void
    let onStartVoice: () -> Void
    let onClose: () -> Void

    @State private var hoveredID: UUID?
    @Namespace private var highlightNamespace
    @Namespace private var filterGlassNamespace

    private let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    private var visibleItems: [ClipboardItem] {
        state.visibleItems(from: store)
    }

    private var pinnedVisible: [ClipboardItem] {
        visibleItems.filter(\.isPinned)
    }

    private var recentVisible: [ClipboardItem] {
        visibleItems.filter { !$0.isPinned }
    }

    private func shortcutNumber(for item: ClipboardItem) -> Int? {
        guard let idx = visibleItems.firstIndex(where: { $0.id == item.id }), idx < 9 else {
            return nil
        }
        return idx + 1
    }

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            VStack(spacing: 0) {
                headerBar
                filterBar

                if !state.isAccessibilityTrusted {
                    accessibilityBanner
                }

                if let release = updateManager.status.availableRelease {
                    updateBanner(for: release)
                }

                Divider()
                    .opacity(0.18)

                if visibleItems.isEmpty {
                    emptyState
                } else {
                    itemsList
                }

                Divider()
                    .opacity(0.18)

                footerBar
            }
            .frame(width: cardSize.width, height: cardSize.height)
            .glassEffect(.regular, in: cardShape)
            .shadow(color: .black.opacity(0.22), radius: 22, x: 0, y: 10)
        }
        .scaleEffect(state.isPresented ? 1.0 : 0.92)
        .offset(y: state.isPresented ? 0 : -10)
        .opacity(state.isPresented ? 1.0 : 0.0)
        .padding(outerPadding)
        .background(Color.clear)
        .onChange(of: state.searchText) { _, _ in
            withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                state.selectedItemID = state.visibleItems(from: store).first?.id
            }
        }
        .onChange(of: state.filter) { _, _ in
            withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                state.selectedItemID = state.visibleItems(from: store).first?.id
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)

            TextField("Search clipboard...", text: $state.searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 13))

            if !state.searchText.isEmpty {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        state.searchText = ""
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Button {
                onStartVoice()
            } label: {
                Image(systemName: "mic.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Offline Voice Dictation")

            Text(shortcutLabel())
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .glassEffect(.regular, in: Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var filterBar: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(ClipboardFilter.allCases) { tab in
                    let isActive = (state.filter == tab)
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                            state.filter = tab
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 10, weight: .semibold))
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                        }
                        .foregroundStyle(isActive ? .primary : .secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .frame(maxWidth: .infinity)
                        .background {
                            if isActive {
                                Capsule()
                                    .fill(.clear)
                                    .glassEffect(.regular.interactive(), in: Capsule())
                                    .glassEffectID("activeFilterPill", in: filterGlassNamespace)
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(.primary.opacity(0.05), in: Capsule())
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 9)
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 11))
                .foregroundStyle(.orange)

            Text("Enable Accessibility for auto-paste")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.85))
                .lineLimit(1)

            Spacer(minLength: 4)

            Button("Enable") {
                PasteService.requestAccessibilityPermission()
                PasteService.openAccessibilitySettings()
                onClose()
            }
            .font(.system(size: 11, weight: .semibold))
            .buttonStyle(.plain)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .glassEffect(.regular.tint(.orange).interactive(), in: Capsule())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.orange.opacity(0.09))
    }

    private func updateBanner(for release: GitHubReleaseInfo) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(.blue)

            Text("SaveCopy v\(release.version) available")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.primary.opacity(0.88))
                .lineLimit(1)

            Spacer(minLength: 4)

            Button("Update") {
                onClose()
                updateManager.promptForAvailableUpdate()
            }
            .font(.system(size: 11, weight: .semibold))
            .buttonStyle(.plain)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .glassEffect(.regular.tint(.blue).interactive(), in: Capsule())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.blue.opacity(0.09))
    }

    private var itemsList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if state.filter == .all {
                        if !pinnedVisible.isEmpty {
                            sectionLabel("Pinned", systemImage: "pin.fill")
                            ForEach(pinnedVisible) { item in
                                row(for: item)
                            }
                        }

                        if !pinnedVisible.isEmpty && !recentVisible.isEmpty {
                            sectionLabel("Recent", systemImage: "clock")
                                .padding(.top, 6)
                        }

                        ForEach(recentVisible) { item in
                            row(for: item)
                        }
                    } else {
                        ForEach(visibleItems) { item in
                            row(for: item)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .animation(.spring(response: 0.28, dampingFraction: 0.82), value: visibleItems)
            }
            .scrollIndicators(.hidden)
            .onChange(of: state.selectedItemID) { _, newID in
                if let newID {
                    withAnimation(.easeOut(duration: 0.14)) {
                        proxy.scrollTo(newID, anchor: .center)
                    }
                }
            }
        }
    }

    private func sectionLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.top, 2)
            .padding(.bottom, 2)
    }

    private func row(for item: ClipboardItem) -> some View {
        ClipboardRowView(
            item: item,
            thumbnail: item.isImage ? store.thumbnail(for: item) : nil,
            shortcutIndex: shortcutNumber(for: item),
            timestampText: Self.shortTimestamp(for: item.createdAt, reference: state.openedAt),
            isSelected: state.selectedItemID == item.id,
            isHovered: hoveredID == item.id,
            isPasting: state.pastingItemID == item.id,
            highlightNamespace: highlightNamespace,
            onSelect: { onSelect(item) },
            onTogglePin: {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                    store.togglePin(item)
                }
            },
            onDelete: {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                    store.delete(item)
                }
            }
        )
        .id(item.id)
        .onHover { hovering in
            withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                if hovering {
                    hoveredID = item.id
                    state.selectedItemID = item.id
                } else if hoveredID == item.id {
                    hoveredID = nil
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: emptyStateIcon)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.secondary)
            Text(emptyStateTitle)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            if state.searchText.isEmpty && state.filter == .all {
                Text("Copy any text or image and it will stay saved here.")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyStateIcon: String {
        if !state.searchText.isEmpty { return "magnifyingglass" }
        switch state.filter {
        case .all: return "doc.on.clipboard"
        case .pinned: return "pin.slash"
        case .images: return "photo"
        }
    }

    private var emptyStateTitle: String {
        if !state.searchText.isEmpty { return "No matches" }
        switch state.filter {
        case .all: return "No copied items yet"
        case .pinned: return "No pinned items"
        case .images: return "No saved images yet"
        }
    }

    private var footerBar: some View {
        HStack {
            Text("\(visibleItems.count) items")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Spacer()

            Text("⌘1–9")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
                .padding(.trailing, 6)

            if !store.recentItems.isEmpty {
                Button("Clear Unpinned") {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        store.clearUnpinned()
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private static func shortTimestamp(for date: Date, reference: Date) -> String {
        let elapsed = max(0, reference.timeIntervalSince(date))
        if elapsed < 60 { return "Just now" }
        if elapsed < 3600 { return "\(Int(elapsed / 60))m" }
        if elapsed < 86400 { return "\(Int(elapsed / 3600))h" }
        if elapsed < 172800 { return "Yesterday" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}

private struct ClipboardRowView: View {
    let item: ClipboardItem
    let thumbnail: NSImage?
    let shortcutIndex: Int?
    let timestampText: String
    let isSelected: Bool
    let isHovered: Bool
    let isPasting: Bool
    let highlightNamespace: Namespace.ID
    let onSelect: () -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void

    private var previewText: String {
        item.content
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            if item.isImage {
                imageContent
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text(previewText)
                        .font(.system(size: 13))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Text(timestampText)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 4) {
                if isPasting {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    if let shortcutIndex, !(isHovered || isSelected) {
                        Text("⌘\(shortcutIndex)")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }

                    if item.isPinned || isHovered || isSelected {
                        Button {
                            onTogglePin()
                        } label: {
                            Image(systemName: item.isPinned ? "pin.fill" : "pin")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(item.isPinned ? Color.orange : Color.secondary)
                                .frame(width: 24, height: 24)
                                .contentShape(Circle())
                                .glassEffect(
                                    item.isPinned ? .regular.tint(.orange).interactive() : .regular.interactive(),
                                    in: Circle()
                                )
                        }
                        .buttonStyle(.plain)
                        .help(item.isPinned ? "Unpin" : "Pin")
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }

                    if isHovered || isSelected {
                        Button {
                            onDelete()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .contentShape(Circle())
                                .glassEffect(.regular.interactive(), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Delete")
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            if isPasting {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.green.opacity(0.18))
            } else if isSelected {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.clear)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .matchedGeometryEffect(id: "rowSelection", in: highlightNamespace)
            }
        }
        .scaleEffect(isPasting ? 0.97 : (isHovered ? 1.01 : 1.0))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture {
            onSelect()
        }
    }

    private var imageContent: some View {
        HStack(spacing: 10) {
            Group {
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        Color.primary.opacity(0.08)
                        Image(systemName: "photo")
                            .font(.system(size: 18))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 84, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.white.opacity(0.24), lineWidth: 0.7)
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: "photo.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Text(item.content)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    if let w = item.imageWidth, let h = item.imageHeight {
                        Text("\(w)×\(h)")
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    Text(timestampText)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
