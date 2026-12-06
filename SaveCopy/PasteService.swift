import AppKit
import ApplicationServices
import Carbon.HIToolbox

@MainActor
enum PasteService {
    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Returns the screen point (in AppKit coordinates) right below the active text caret if available.
    static func caretScreenPoint() -> NSPoint? {
        guard AXIsProcessTrusted() else { return nil }

        let systemWide = AXUIElementCreateSystemWide()
        var focusedObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedObj) == .success,
              let focusedObj else {
            return nil
        }
        let focusedElement = focusedObj as! AXUIElement

        var rangeObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focusedElement, kAXSelectedTextRangeAttribute as CFString, &rangeObj) == .success,
              let rangeObj else {
            return nil
        }

        var boundsObj: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(
            focusedElement,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            rangeObj,
            &boundsObj
        ) == .success,
              let boundsObj else {
            return nil
        }

        var rect = CGRect.zero
        guard AXValueGetValue(boundsObj as! AXValue, .cgRect, &rect) else {
            return nil
        }

        // Ignore invalid/empty rects returned by apps that don't expose caret bounds.
        guard rect.origin != .zero || rect.size != .zero else { return nil }
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return nil }

        // Convert Quartz top-left origin to AppKit bottom-left origin.
        let cocoaX = rect.origin.x
        let cocoaY = primaryHeight - (rect.origin.y + max(rect.size.height, 16))
        let point = NSPoint(x: cocoaX, y: cocoaY)

        // Make sure the point actually falls within a connected screen.
        guard NSScreen.screens.contains(where: { $0.frame.insetBy(dx: -40, dy: -40).contains(point) }) else {
            return nil
        }
        return point
    }

    /// Reactivates the previous application and simulates Cmd+V.
    static func pasteIntoPreviousApp(_ app: NSRunningApplication?) {
        app?.activate(options: [])

        guard AXIsProcessTrusted() else {
            requestAccessibilityPermission()
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            sendCommandV()
        }
    }

    private static func sendCommandV() {
        let source = CGEventSource(stateID: .hidSystemState)
        let vKeyCode = CGKeyCode(kVK_ANSI_V)

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false) else {
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand

        keyDown.post(tap: .cghidEventTap)
        usleep(10_000)
        keyUp.post(tap: .cghidEventTap)
    }
}
