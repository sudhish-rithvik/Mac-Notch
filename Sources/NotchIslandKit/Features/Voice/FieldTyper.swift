import ApplicationServices
import Carbon
import Foundation

/// Types text at the insertion point of the app in front, as keys would. The island never takes the keyboard for it
/// (`IslandPanel.acceptsKeyboard`). Needs Accessibility. The pasteboard is not touched.
nonisolated enum FieldTyper {
    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Whether what has the keyboard may be typed in: no password field, and no list, button or the like, where letters pick
    /// and press things. Apps that do not say what has it are typed in.
    static func canType() -> Bool {
        guard !IsSecureEventInputEnabled() else { return false }
        return !isElsewhere(role: focused().flatMap { attribute($0, kAXRoleAttribute) as? String })
    }

    static func isElsewhere(role: String?) -> Bool {
        guard let role else { return false }
        return [kAXListRole, kAXTableRole, kAXOutlineRole, kAXBrowserRole, kAXButtonRole, kAXPopUpButtonRole, kAXCheckBoxRole, kAXRadioButtonRole,
                kAXSliderRole, kAXImageRole, kAXMenuRole, kAXMenuItemRole, kAXMenuBarRole].contains(role)
    }

    /// The character before the insertion point is part of a word; nil: the app does not say.
    static func followsAWord() -> Bool? {
        guard let field = focused(), let value = attribute(field, kAXSelectedTextRangeAttribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
        guard range.location > 0 else { return false }
        var before = CFRange(location: range.location - 1, length: 1), text: CFTypeRef?
        guard let parameter = AXValueCreate(.cfRange, &before),
              AXUIElementCopyParameterizedAttributeValue(field, kAXStringForRangeParameterizedAttribute as CFString, parameter, &text) == .success,
              let last = (text as? String)?.last else { return nil }
        return !last.isWhitespace && !"([{\"'“‘/".contains(last)
    }

    static func type(_ text: String) {
        for event in events(text) { event.post(tap: .cghidEventTap) }
    }

    static func events(_ text: String) -> [CGEvent] {
        let source = CGEventSource(stateID: .privateState)
        return parts(text).flatMap { part in
            [true, false].compactMap { isDown in
                let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: isDown)
                // A modifier held just now would make shortcuts of the letters.
                event?.flags = []
                event?.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part)
                return event
            }
        }
    }

    /// An event carries 20 UTF-16 units; no character is split between two. Never a Return, which sends messages and forms.
    static func parts(_ text: String) -> [[UniChar]] {
        var parts: [[UniChar]] = []
        for character in text {
            let units = character.isNewline ? Array(" ".utf16) : Array(String(character).utf16)
            if let last = parts.last, last.count + units.count <= 20 { parts[parts.count - 1] += units } else { parts.append(units) }
        }
        return parts
    }

    private static func focused() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        // An app that hangs does not take the island with it.
        AXUIElementSetMessagingTimeout(system, 0.15)
        guard let value = attribute(system, kAXFocusedUIElementAttribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.15)
        return element
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}
