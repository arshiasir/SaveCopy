import AppKit
import Observation
import ServiceManagement

@MainActor
@Observable
final class AppController {
    let store: ClipboardStore
    let hotKeyManager: HotKeyManager
    let panelController: FloatingPanelController
    let modelManager: TinyASRModelManager
    let dictationManager: VoiceDictationManager
    let dictationController: DictationPanelController
    let updateManager: UpdateManager

    var launchAtLogin: Bool {
        didSet {
            updateLaunchAtLogin(enabled: launchAtLogin)
        }
    }

    init() {
        let store = ClipboardStore()
        let hotKeyManager = HotKeyManager()
        let updateManager = UpdateManager()
        let panelController = FloatingPanelController(store: store, hotKeyManager: hotKeyManager, updateManager: updateManager)
        let modelManager = TinyASRModelManager()
        let dictationManager = VoiceDictationManager(modelManager: modelManager)
        let dictationController = DictationPanelController(
            store: store,
            hotKeyManager: hotKeyManager,
            modelManager: modelManager,
            dictation: dictationManager
        )

        self.store = store
        self.hotKeyManager = hotKeyManager
        self.panelController = panelController
        self.modelManager = modelManager
        self.dictationManager = dictationManager
        self.dictationController = dictationController
        self.updateManager = updateManager
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)

        panelController.onRequestVoiceDictation = { [weak dictationController] in
            dictationController?.showDictation(autoStart: true)
        }

        hotKeyManager.onHotKeyPressed = { [weak panelController, weak dictationController] in
            if dictationController?.isVisible == true && dictationManager.phase == .idle {
                dictationController?.hide(animated: false)
            }
            panelController?.toggle()
        }

        hotKeyManager.onVoiceHotKeyPressed = { [weak panelController, weak dictationController] in
            if panelController?.isVisible == true {
                panelController?.hide(animated: false)
            }
            dictationController?.handleVoiceShortcut()
        }
    }

    func togglePopup() {
        panelController.toggle()
    }

    func toggleVoiceDictation() {
        if panelController.isVisible {
            panelController.hide(animated: false)
        }
        dictationController.handleVoiceShortcut()
    }

    func openVoiceModels() {
        if panelController.isVisible {
            panelController.hide(animated: false)
        }
        dictationController.showModelsManager()
    }

    private func updateLaunchAtLogin(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Revert if macOS refuses registration (e.g., unsigned local debug build).
            let actual = (SMAppService.mainApp.status == .enabled)
            if actual != launchAtLogin {
                launchAtLogin = actual
            }
        }
    }
}
