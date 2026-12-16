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

enum VoiceHotKeyPreset: String, CaseIterable, Identifiable {
    case optionD
    case optionS
    case optionR
    case optionSpace
    case shiftCmdD
    case controlShiftD

    var id: String { rawValue }

    var label: String {
        switch self {
        case .optionD: return "⌥D"
        case .optionS: return "⌥S"
        case .optionR: return "⌥R"
        case .optionSpace: return "⌥Space"
        case .shiftCmdD: return "⇧⌘D"
        case .controlShiftD: return "⌃⇧D"
        }
    }

    var keyCode: UInt32 {
        switch self {
        case .optionD, .shiftCmdD, .controlShiftD:
            return UInt32(kVK_ANSI_D)
        case .optionS:
            return UInt32(kVK_ANSI_S)
        case .optionR:
            return UInt32(kVK_ANSI_R)
        case .optionSpace:
            return UInt32(kVK_Space)
        }
    }

    var modifiers: UInt32 {
        switch self {
        case .optionD, .optionS, .optionR, .optionSpace:
            return UInt32(optionKey)
        case .shiftCmdD:
            return UInt32(shiftKey | cmdKey)
        case .controlShiftD:
            return UInt32(controlKey | shiftKey)
        }
    }
}

@MainActor
@Observable
final class HotKeyManager {
    private static let defaultsKey = "SaveCopy.hotKeyPreset"
    private static let voiceDefaultsKey = "SaveCopy.voiceHotKeyPreset"
    private static let signature = OSType(0x53435059) // 'SCPY'
    private static let clipboardHotKeyID: UInt32 = 1
    private static let voiceHotKeyID: UInt32 = 2

    var preset: HotKeyPreset {
        didSet {
            UserDefaults.standard.set(preset.rawValue, forKey: Self.defaultsKey)
            registerClipboardHotKey()
        }
    }

    var voicePreset: VoiceHotKeyPreset {
        didSet {
            UserDefaults.standard.set(voicePreset.rawValue, forKey: Self.voiceDefaultsKey)
            registerVoiceHotKey()
        }
    }

    var onHotKeyPressed: (() -> Void)?
    var onVoiceHotKeyPressed: (() -> Void)?

    @ObservationIgnored nonisolated(unsafe) private var clipboardHotKeyRef: EventHotKeyRef?
    @ObservationIgnored nonisolated(unsafe) private var voiceHotKeyRef: EventHotKeyRef?
    @ObservationIgnored nonisolated(unsafe) private var eventHandlerRef: EventHandlerRef?

    init() {
        if let saved = UserDefaults.standard.string(forKey: Self.defaultsKey),
           let parsed = HotKeyPreset(rawValue: saved) {
            self.preset = parsed
        } else {
            self.preset = .optionV
        }

        if let savedVoice = UserDefaults.standard.string(forKey: Self.voiceDefaultsKey),
           let parsedVoice = VoiceHotKeyPreset(rawValue: savedVoice) {
            self.voicePreset = parsedVoice
        } else {
            self.voicePreset = .optionD
        }

        installHandler()
        registerClipboardHotKey()
        registerVoiceHotKey()
    }

    deinit {
        if let clipboardHotKeyRef {
            UnregisterEventHotKey(clipboardHotKeyRef)
        }
        if let voiceHotKeyRef {
            UnregisterEventHotKey(voiceHotKeyRef)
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

    private func registerClipboardHotKey() {
        if let clipboardHotKeyRef {
            UnregisterEventHotKey(clipboardHotKeyRef)
            self.clipboardHotKeyRef = nil
        }

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.clipboardHotKeyID)
        RegisterEventHotKey(
            preset.keyCode,
            preset.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &clipboardHotKeyRef
        )
    }

    private func registerVoiceHotKey() {
        if let voiceHotKeyRef {
            UnregisterEventHotKey(voiceHotKeyRef)
            self.voiceHotKeyRef = nil
        }

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.voiceHotKeyID)
        RegisterEventHotKey(
            voicePreset.keyCode,
            voicePreset.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &voiceHotKeyRef
        )
    }

    private func handleHotKey(id: UInt32) {
        switch id {
        case Self.clipboardHotKeyID:
            onHotKeyPressed?()
        case Self.voiceHotKeyID:
            onVoiceHotKeyPressed?()
        default:
            break
        }
    }

    nonisolated private static let hotKeyCallback: EventHandlerUPP = { _, event, userData in
        guard let userData, let event else { return noErr }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr else { return noErr }

        let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
        let pressedID = hotKeyID.id
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                manager.handleHotKey(id: pressedID)
            }
        }
        return noErr
    }
}
