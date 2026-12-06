import SwiftUI

struct ClipboardPopupView: View {
    let store: ClipboardStore
    @Bindable var state: PopupState
    let cardSize: NSSize
    let outerPadding: CGFloat
    let shortcutLabel: () -> String
    let onSelect: (ClipboardItem) -> Void
    let onClose: () -> Void

    @State private var hoveredID: UUID?
    @Namespace private var highlightNamespace

    private let cardShape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    private var filteredItems: [ClipboardItem] {
        store.filteredItems(matching: state.searchText)
    }

    private var pinnedFiltered: [ClipboardItem] {
        filteredItems.filter(\.isPinned)
    }

    private var recentFiltered: [ClipboardItem] {
        filteredItems.filter { !$0.isPinned }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            if !state.isAccessibilityTrusted {
                accessibilityBanner
            }

            Divider()
                .opacity(0.2)

            if filteredItems.isEmpty {
                emptyState
            } else {
                itemsList
            }

            Divider()
                .opacity(0.2)

            footerBar
        }
        .frame(width: cardSize.width, height: cardSize.height)
        .clipShape(cardShape)
        .glassEffect(.regular, in: cardShape)
        .overlay(
            cardShape
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.35), .white.opacity(0.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.8
                )
        )
        .shadow(color: .black.opacity(0.24), radius: 20, x: 0, y: 10)
        .scaleEffect(state.isPresented ? 1.0 : 0.92)
        .offset(y: state.isPresented ? 0 : -10)
        .opacity(state.isPresented ? 1.0 : 0.0)
        .padding(outerPadding)
        .background(Color.clear)
        .onChange(of: state.searchText) { _, newValue in
            withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                state.selectedItemID = store.filteredItems(matching: newValue).first?.id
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

            Text(shortcutLabel())
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(.primary.opacity(0.08), in: Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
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
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.orange.opacity(0.2), in: Capsule())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.orange.opacity(0.1))
    }

    private var itemsList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if !pinnedFiltered.isEmpty {
                        sectionLabel("Pinned", systemImage: "pin.fill")
                        ForEach(pinnedFiltered) { item in
                            row(for: item)
                        }
                    }

                    if !pinnedFiltered.isEmpty && !recentFiltered.isEmpty {
                        sectionLabel("Recent", systemImage: "clock")
                            .padding(.top, 6)
                    }

                    ForEach(recentFiltered) { item in
                        row(for: item)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
                .animation(.spring(response: 0.28, dampingFraction: 0.82), value: store.items)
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
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.secondary)
            Text(state.searchText.isEmpty ? "No copied items yet" : "No matches")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            if state.searchText.isEmpty {
                Text("Copy any text with ⌘C and it will stay saved here.")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footerBar: some View {
        HStack {
            Text("\(store.items.count) saved")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Spacer()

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
}

private struct ClipboardRowView: View {
    let item: ClipboardItem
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
            VStack(alignment: .leading, spacing: 2) {
                Text(previewText)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Text(item.createdAt, style: .relative)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 4) {
                if isPasting {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    if item.isPinned || isHovered || isSelected {
                        Button {
                            onTogglePin()
                        } label: {
                            Image(systemName: item.isPinned ? "pin.fill" : "pin")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(item.isPinned ? Color.orange : Color.secondary)
                                .frame(width: 24, height: 24)
                                .background(
                                    (item.isPinned ? Color.orange.opacity(0.16) : Color.primary.opacity(0.07)),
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
                                .background(.primary.opacity(0.07), in: Circle())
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
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.green.opacity(0.18))
            } else if isSelected {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.primary.opacity(0.11))
                    .matchedGeometryEffect(id: "rowSelection", in: highlightNamespace)
            }
        }
        .scaleEffect(isPasting ? 0.97 : (isHovered ? 1.01 : 1.0))
        .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .onTapGesture {
            onSelect()
        }
    }
}
