import AppKit
import Observation
import ServiceManagement

@MainActor
@Observable
final class AppController {
    let store: ClipboardStore
    let hotKeyManager: HotKeyManager
    let panelController: FloatingPanelController

    var launchAtLogin: Bool {
        didSet {
            updateLaunchAtLogin(enabled: launchAtLogin)
        }
    }

    init() {
        let store = ClipboardStore()
        let hotKeyManager = HotKeyManager()
        let panelController = FloatingPanelController(store: store, hotKeyManager: hotKeyManager)

        self.store = store
        self.hotKeyManager = hotKeyManager
        self.panelController = panelController
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)

        hotKeyManager.onHotKeyPressed = { [weak panelController] in
            panelController?.toggle()
        }
    }

    func togglePopup() {
        panelController.toggle()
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
