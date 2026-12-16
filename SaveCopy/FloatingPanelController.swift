import AppKit
import Observation
import SwiftUI

enum ClipboardFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case pinned = "Pinned"
    case images = "Images"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .all: return "tray.full"
        case .pinned: return "pin.fill"
        case .images: return "photo"
        }
    }
}

final class GlassPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
@Observable
final class PopupState {
    var searchText: String = ""
    var filter: ClipboardFilter = .all
    var selectedItemID: UUID?
    var pastingItemID: UUID?
    var isPresented: Bool = false
    var openedAt: Date = Date()
    var isAccessibilityTrusted: Bool = PasteService.isAccessibilityTrusted

    func visibleItems(from store: ClipboardStore) -> [ClipboardItem] {
        let base = store.filteredItems(matching: searchText)
        switch filter {
        case .all:
            return base
        case .pinned:
            return base.filter(\.isPinned)
        case .images:
            return base.filter(\.isImage)
        }
    }
}

@MainActor
final class FloatingPanelController {
    private let store: ClipboardStore
    private let hotKeyManager: HotKeyManager
    private let updateManager: UpdateManager
    private let state = PopupState()
    var onRequestVoiceDictation: (() -> Void)?

    private var panel: GlassPanel?
    private var previousApp: NSRunningApplication?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var visibilityGeneration: Int = 0
    private var isPasting: Bool = false

    // Extra transparent padding around the card so SwiftUI's rounded shadow
    // and spring scale animations never clip and never show a square window edge.
    private let cardSize = NSSize(width: 356, height: 460)
    private let outerPadding: CGFloat = 28
    private var panelSize: NSSize {
        NSSize(width: cardSize.width + outerPadding * 2, height: cardSize.height + outerPadding * 2)
    }

    init(store: ClipboardStore, hotKeyManager: HotKeyManager, updateManager: UpdateManager) {
        self.store = store
        self.hotKeyManager = hotKeyManager
        self.updateManager = updateManager
    }

    var isVisible: Bool {
        (panel?.isVisible ?? false) && state.isPresented
    }

    func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show() {
        visibilityGeneration += 1
        isPasting = false

        let frontApp = NSWorkspace.shared.frontmostApplication
        if frontApp?.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = frontApp
        }

        state.searchText = ""
        state.filter = .all
        state.pastingItemID = nil
        state.openedAt = Date()
        state.isAccessibilityTrusted = PasteService.isAccessibilityTrusted
        state.selectedItemID = state.visibleItems(from: store).first?.id
        state.isPresented = false

        let panel = ensurePanel()
        let origin = computePanelOrigin()
        panel.setFrame(NSRect(origin: origin, size: panelSize), display: true)

        panel.orderFrontRegardless()
        panel.makeKey()

        DispatchQueue.main.async { [weak self] in
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                self?.state.isPresented = true
            }
        }

        installMonitors()
    }

    func hide(animated: Bool = true) {
        removeMonitors()
        guard let panel, panel.isVisible else {
            state.isPresented = false
            return
        }

        visibilityGeneration += 1
        let expectedGeneration = visibilityGeneration

        guard animated else {
            state.isPresented = false
            panel.orderOut(nil)
            return
        }

        withAnimation(.easeIn(duration: 0.13)) {
            state.isPresented = false
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            guard let self, self.visibilityGeneration == expectedGeneration else { return }
            self.panel?.orderOut(nil)
        }
    }

    func selectAndPaste(_ item: ClipboardItem) {
        guard !isPasting else { return }
        isPasting = true
        removeMonitors()

        store.writeToPasteboard(item)

        withAnimation(.spring(response: 0.22, dampingFraction: 0.7)) {
            state.selectedItemID = item.id
            state.pastingItemID = item.id
        }

        let targetApp = previousApp
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self else { return }
            self.hide(animated: true)
            NSApp.deactivate()
            PasteService.pasteIntoPreviousApp(targetApp)
            self.isPasting = false
        }
    }

    private func ensurePanel() -> GlassPanel {
        if let panel { return panel }

        let panel = GlassPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true

        let rootView = ClipboardPopupView(
            store: store,
            updateManager: updateManager,
            state: state,
            cardSize: cardSize,
            outerPadding: outerPadding,
            shortcutLabel: { [weak self] in self?.hotKeyManager.preset.label ?? "⌥V" },
            onSelect: { [weak self] item in self?.selectAndPaste(item) },
            onStartVoice: { [weak self] in
                self?.hide(animated: true)
                self?.onRequestVoiceDictation?()
            },
            onClose: { [weak self] in self?.hide() }
        )

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.isOpaque = false
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView

        self.panel = panel
        return panel
    }

    private func computePanelOrigin() -> NSPoint {
        let anchor = PasteService.caretScreenPoint() ?? NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(anchor) }) ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let edgeMargin: CGFloat = 12

        var cardX = anchor.x - 24
        var cardY = anchor.y - cardSize.height - 8

        if cardY < visible.minY + edgeMargin {
            cardY = anchor.y + 24
        }

        cardX = min(max(cardX, visible.minX + edgeMargin), visible.maxX - cardSize.width - edgeMargin)
        cardY = min(max(cardY, visible.minY + edgeMargin), visible.maxY - cardSize.height - edgeMargin)

        return NSPoint(x: cardX - outerPadding, y: cardY - outerPadding)
    }

    private func installMonitors() {
        removeMonitors()

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let panel = self.panel, self.isVisible else { return }
                let cardFrame = panel.frame.insetBy(dx: self.outerPadding, dy: self.outerPadding)
                if !cardFrame.contains(NSEvent.mouseLocation) {
                    self.hide()
                }
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }

            // Quick paste with ⌘1 ... ⌘9
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
               let chars = event.charactersIgnoringModifiers,
               let digit = Int(chars), (1...9).contains(digit) {
                let items = self.state.visibleItems(from: self.store)
                let index = digit - 1
                if index < items.count {
                    self.selectAndPaste(items[index])
                    return nil
                }
            }

            switch event.keyCode {
            case 53: // Escape
                self.hide()
                return nil
            case 125: // Down Arrow
                self.moveSelection(by: 1)
                return nil
            case 126: // Up Arrow
                self.moveSelection(by: -1)
                return nil
            case 36, 76: // Return / Enter
                let items = self.state.visibleItems(from: self.store)
                if let selectedID = self.state.selectedItemID,
                   let match = items.first(where: { $0.id == selectedID }) {
                    self.selectAndPaste(match)
                    return nil
                } else if let first = items.first {
                    self.selectAndPaste(first)
                    return nil
                }
                return event
            default:
                return event
            }
        }
    }

    private func removeMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }

    private func moveSelection(by delta: Int) {
        let items = state.visibleItems(from: store)
        guard !items.isEmpty else {
            state.selectedItemID = nil
            return
        }
        guard let currentID = state.selectedItemID,
              let currentIndex = items.firstIndex(where: { $0.id == currentID }) else {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                state.selectedItemID = items.first?.id
            }
            return
        }
        let nextIndex = max(0, min(items.count - 1, currentIndex + delta))
        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
            state.selectedItemID = items[nextIndex].id
        }
    }
}
