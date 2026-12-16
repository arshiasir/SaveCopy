import SwiftUI

@main
struct SaveCopyApp: App {
    @State private var controller = AppController()

    var body: some Scene {
        MenuBarExtra(
            "SaveCopy",
            systemImage: controller.dictationManager.isListening ? "mic.fill" : "doc.on.clipboard"
        ) {
            updateMenuSection

            Button("Open Clipboard (\(controller.hotKeyManager.preset.label))") {
                controller.togglePopup()
            }

            Button(
                controller.dictationManager.isListening
                    ? "Stop & Paste Voice (\(controller.hotKeyManager.voicePreset.label))"
                    : "Voice Dictation (\(controller.hotKeyManager.voicePreset.label))"
            ) {
                controller.toggleVoiceDictation()
            }

            Button("Voice Language: \(controller.modelManager.selectedLanguageDisplayName)...") {
                controller.openVoiceModels()
            }

            Divider()

            Menu("Clipboard Shortcut: \(controller.hotKeyManager.preset.label)") {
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

            Menu("Voice Shortcut: \(controller.hotKeyManager.voicePreset.label)") {
                ForEach(VoiceHotKeyPreset.allCases) { preset in
                    Button {
                        controller.hotKeyManager.voicePreset = preset
                    } label: {
                        if controller.hotKeyManager.voicePreset == preset {
                            Label(preset.label, systemImage: "checkmark")
                        } else {
                            Text(preset.label)
                        }
                    }
                }
            }

            Toggle("Launch at Login", isOn: $controller.launchAtLogin)
            Toggle(
                "Check for Updates Automatically",
                isOn: Binding(
                    get: { controller.updateManager.autoCheckEnabled },
                    set: { controller.updateManager.autoCheckEnabled = $0 }
                )
            )

            Button("Check for Updates... (v\(controller.updateManager.currentVersion))") {
                controller.updateManager.checkForUpdates(userInitiated: true)
            }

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

    @ViewBuilder
    private var updateMenuSection: some View {
        switch controller.updateManager.status {
        case .available(let release):
            Button("Update Available: v\(release.version) — Download...") {
                controller.updateManager.promptForAvailableUpdate()
            }
            Divider()
        case .downloading(let version, let progress):
            let pct = Int((progress * 100).rounded())
            Button("Downloading SaveCopy v\(version) (\(pct)%)...") {}
                .disabled(true)
            Divider()
        case .readyToInstall(let fileURL, let version):
            Button("Open Downloaded Update (v\(version))") {
                NSWorkspace.shared.open(fileURL)
            }
            Divider()
        case .idle, .checking, .upToDate, .failed:
            EmptyView()
        }
    }
}
