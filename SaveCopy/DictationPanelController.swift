import AppKit
import Observation
import SwiftUI

@MainActor
final class DictationPanelController {
    private let store: ClipboardStore
    private let hotKeyManager: HotKeyManager
    let modelManager: TinyASRModelManager
    let dictation: VoiceDictationManager

    private let state = DictationPanelState()
    private var panel: GlassPanel?
    private var previousApp: NSRunningApplication?
    private var localKeyMonitor: Any?
    private var visibilityGeneration: Int = 0
    private var downloadObserverTask: Task<Void, Never>?

    private let outerPadding: CGFloat = 28
    private let maxCardSize = NSSize(width: 384, height: 470)
    private var panelSize: NSSize {
        NSSize(width: maxCardSize.width + outerPadding * 2, height: maxCardSize.height + outerPadding * 2)
    }

    init(
        store: ClipboardStore,
        hotKeyManager: HotKeyManager,
        modelManager: TinyASRModelManager,
        dictation: VoiceDictationManager
    ) {
        self.store = store
        self.hotKeyManager = hotKeyManager
        self.modelManager = modelManager
        self.dictation = dictation
    }

    var isVisible: Bool {
        (panel?.isVisible ?? false) && state.isPresented
    }

    /// Invoked by the Voice Dictation global shortcut.
    func handleVoiceShortcut() {
        if dictation.phase == .listening || dictation.phase == .loadingModel {
            finishAndOutput(autoPaste: true)
            return
        }

        if isVisible && state.mode == .dictation {
            if modelManager.isSelectedModelReady {
                startDictationFlow()
            } else {
                hide()
            }
            return
        }

        showDictation(autoStart: true)
    }

    func showDictation(autoStart: Bool = true) {
        capturePreviousApp()
        state.statusFeedback = nil
        state.mode = .dictation
        showPanel()

        if autoStart && modelManager.isSelectedModelReady {
            startDictationFlow()
        } else if autoStart && !modelManager.isSelectedModelReady {
            watchForDownloadCompletion()
        }
    }

    func showModelsManager() {
        capturePreviousApp()
        state.statusFeedback = nil
        state.searchText = ""
        state.mode = .models
        showPanel()
    }

    func hide(animated: Bool = true) {
        downloadObserverTask?.cancel()
        downloadObserverTask = nil
        removeMonitors()

        guard let panel, panel.isVisible else {
            state.isPresented = false
            return
        }

        visibilityGeneration += 1
        let expectedGen = visibilityGeneration

        guard animated else {
            state.isPresented = false
            panel.orderOut(nil)
            return
        }

        withAnimation(.easeIn(duration: 0.13)) {
            state.isPresented = false
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            guard let self, self.visibilityGeneration == expectedGen else { return }
            self.panel?.orderOut(nil)
        }
    }

    func cancelAndHide() {
        dictation.cancelDictation()
        state.autoStartAfterDownload = false
        hide()
    }

    private func startDictationFlow() {
        state.statusFeedback = nil
        state.autoStartAfterDownload = false
        Task { [weak self] in
            guard let self else { return }
            _ = await self.dictation.startDictation()
        }
    }

    private func finishAndOutput(autoPaste: Bool) {
        let targetApp = previousApp
        Task { [weak self] in
            guard let self else { return }
            let finalText = await self.dictation.finishDictation()
            guard !finalText.isEmpty else {
                self.hide()
                return
            }

            // Always copy to clipboard + record in SaveCopy history so ⌘V works anywhere.
            self.store.saveAndCopyText(finalText)

            if autoPaste && PasteService.isAccessibilityTrusted {
                self.state.statusFeedback = "Pasted & Copied"
                try? await Task.sleep(nanoseconds: 160_000_000)
                self.hide(animated: true)
                NSApp.deactivate()
                PasteService.pasteIntoPreviousApp(targetApp)
            } else {
                self.state.statusFeedback = "Copied to Clipboard (⌘V)"
                try? await Task.sleep(nanoseconds: 550_000_000)
                self.hide(animated: true)
                targetApp?.activate(options: [])
            }
        }
    }

    private func watchForDownloadCompletion() {
        downloadObserverTask?.cancel()
        downloadObserverTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard let self else { return }
                if self.state.autoStartAfterDownload && self.modelManager.isSelectedModelReady && self.isVisible {
                    self.state.autoStartAfterDownload = false
                    self.state.mode = .dictation
                    self.startDictationFlow()
                    return
                }
            }
        }
    }

    private func capturePreviousApp() {
        let frontApp = NSWorkspace.shared.frontmostApplication
        if frontApp?.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = frontApp
        }
    }

    private func showPanel() {
        visibilityGeneration += 1
        let panel = ensurePanel()
        let origin = computePanelOrigin()
        panel.setFrame(NSRect(origin: origin, size: panelSize), display: true)

        state.isPresented = false
        panel.orderFrontRegardless()
        panel.makeKey()

        DispatchQueue.main.async { [weak self] in
            withAnimation(.spring(response: 0.26, dampingFraction: 0.8)) {
                self?.state.isPresented = true
            }
        }

        installMonitors()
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

        let rootView = DictationHUDView(
            dictation: dictation,
            modelManager: modelManager,
            state: state,
            outerPadding: outerPadding,
            shortcutLabel: { [weak self] in self?.hotKeyManager.voicePreset.label ?? "⌥D" },
            onFinishAndPaste: { [weak self] in self?.finishAndOutput(autoPaste: true) },
            onCopyOnly: { [weak self] in self?.finishAndOutput(autoPaste: false) },
            onCancel: { [weak self] in self?.cancelAndHide() },
            onStartDictation: { [weak self] in self?.startDictationFlow() }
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
        let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        // Position centered horizontally in the lower-middle of the active screen so it never obscures typing.
        let x = visible.midX - panelSize.width / 2
        let y = visible.minY + max(48, (visible.height - panelSize.height) * 0.25)
        return NSPoint(x: x, y: y)
    }

    private func installMonitors() {
        removeMonitors()
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            switch event.keyCode {
            case 53: // Escape
                if self.state.mode == .models && self.dictation.phase.isActive {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        self.state.mode = .dictation
                    }
                } else {
                    self.cancelAndHide()
                }
                return nil
            case 36, 76: // Return / Enter
                if self.state.mode == .dictation && self.dictation.phase == .listening {
                    self.finishAndOutput(autoPaste: true)
                    return nil
                }
                return event
            default:
                return event
            }
        }
    }

    private func removeMonitors() {
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}
