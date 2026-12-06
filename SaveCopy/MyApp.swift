import SwiftUI

@main
struct SaveCopyApp: App {
    @State private var controller = AppController()

    var body: some Scene {
        MenuBarExtra("SaveCopy", systemImage: "doc.on.clipboard") {
            Button("Open Clipboard (\(controller.hotKeyManager.preset.label))") {
                controller.togglePopup()
            }

            Divider()

            Menu("Shortcut: \(controller.hotKeyManager.preset.label)") {
                ForEach(HotKeyPreset.allCases) { preset in
                    Button {
                        controller.hotKeyManager.preset = preset
                    } label: {
                        if controller.hotKeyManager.preset == preset {
                            Label(preset.label, systemImage: "checkmark")
                        } else {
                            Text(preset.label)
                        }
                    }
                }
            }

            Toggle("Launch at Login", isOn: $controller.launchAtLogin)

            Button(PasteService.isAccessibilityTrusted ? "Accessibility: Enabled ✓" : "Enable Auto-Paste (Accessibility)...") {
                PasteService.requestAccessibilityPermission()
                PasteService.openAccessibilitySettings()
            }

            Divider()

            Button("Clear Unpinned History") {
                controller.store.clearUnpinned()
            }
            .disabled(controller.store.recentItems.isEmpty)

            Divider()

            Button("Quit SaveCopy") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
