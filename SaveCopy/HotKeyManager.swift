import Carbon.HIToolbox
import Foundation
import Observation

enum HotKeyPreset: String, CaseIterable, Identifiable {
    case optionV
    case optionCmdV
    case shiftCmdV
    case controlShiftV
    case optionSpace

    var id: String { rawValue }

    var label: String {
        switch self {
        case .optionV: return "⌥V"
        case .optionCmdV: return "⌥⌘V"
        case .shiftCmdV: return "⇧⌘V"
        case .controlShiftV: return "⌃⇧V"
        case .optionSpace: return "⌥Space"
        }
    }

    var keyCode: UInt32 {
        switch self {
        case .optionV, .optionCmdV, .shiftCmdV, .controlShiftV:
            return UInt32(kVK_ANSI_V)
        case .optionSpace:
            return UInt32(kVK_Space)
        }
    }

    var modifiers: UInt32 {
        switch self {
        case .optionV:
            return UInt32(optionKey)
        case .optionCmdV:
            return UInt32(optionKey | cmdKey)
        case .shiftCmdV:
            return UInt32(shiftKey | cmdKey)
        case .controlShiftV:
            return UInt32(controlKey | shiftKey)
        case .optionSpace:
            return UInt32(optionKey)
        }
    }
}

@MainActor
@Observable
final class HotKeyManager {
    private static let defaultsKey = "SaveCopy.hotKeyPreset"

    var preset: HotKeyPreset {
        didSet {
            UserDefaults.standard.set(preset.rawValue, forKey: Self.defaultsKey)
            registerHotKey()
        }
    }

    var onHotKeyPressed: (() -> Void)?

    @ObservationIgnored nonisolated(unsafe) private var hotKeyRef: EventHotKeyRef?
    @ObservationIgnored nonisolated(unsafe) private var eventHandlerRef: EventHandlerRef?

    init() {
        if let saved = UserDefaults.standard.string(forKey: Self.defaultsKey),
           let parsed = HotKeyPreset(rawValue: saved) {
            self.preset = parsed
        } else {
            self.preset = .optionV
        }
        installHandler()
        registerHotKey()
    }

    deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    private func installHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            Self.hotKeyCallback,
            1,
            &eventType,
            selfPointer,
            &eventHandlerRef
        )
    }

    private func registerHotKey() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }

        let hotKeyID = EventHotKeyID(signature: OSType(0x53435059), id: 1) // 'SCPY'
        RegisterEventHotKey(
            preset.keyCode,
            preset.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    private func handleHotKey() {
        onHotKeyPressed?()
    }

    nonisolated private static let hotKeyCallback: EventHandlerUPP = { _, _, userData in
        guard let userData else { return noErr }
        let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                manager.handleHotKey()
            }
        }
        return noErr
    }
}
