import AppKit
import Carbon.HIToolbox

/// Limit accessibility reads to focus, geometry, and the just-typed shortcut.
struct TextTarget {
    let pid: pid_t
    private let element: AXUIElement?
    private let secure: Bool

    private static func value(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    private static func focus(_ pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.035)
        guard let value = value(app, kAXFocusedUIElementAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.035)
        return element
    }

    init(pid: pid_t) {
        self.pid = pid
        element = Self.focus(pid)
        secure = element.flatMap { Self.value($0, kAXSubroleAttribute) as? String } == kAXSecureTextFieldSubrole
    }

    var isSecure: Bool { secure || IsSecureEventInputEnabled() }

    private func selection(_ field: AXUIElement) -> CFRange? {
        guard let value = Self.value(field, kAXSelectedTextRangeAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
        return range
    }

    func caret() -> CGRect? {
        guard !isSecure, let element, var range = selection(element),
              let param = AXValueCreate(.cfRange, &range) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element,
            kAXBoundsForRangeParameterizedAttribute as CFString, param, &value) == .success,
            let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(value as! AXValue, .cgRect, &rect),
              rect.height > 0, rect.height < 160, rect.width < 100 else { return nil }
        // AX coordinates start at the top left of the primary screen.
        rect.origin.y = (NSScreen.screens.first?.frame.maxY ?? 0) - rect.maxY
        return rect
    }

    private static func events(_ key: CGKeyCode, flags: CGEventFlags = [], text: String? = nil) -> [CGEvent] {
        [true, false].compactMap { down in
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down) else { return nil }
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: eventTag)
            if let text {
                let units = Array(text.utf16)
                units.withUnsafeBufferPointer {
                    event.keyboardSetUnicodeString(stringLength: $0.count, unicodeString: $0.baseAddress!)
                }
            }
            return event
        }
    }
    static let eventTag: Int64 = 0x4D4143454D4F

    static func typingEvents(_ glyph: String, select count: Int = 0) -> [CGEvent] {
        var result = [CGEvent]()
        for _ in 0..<count {
            result += events(CGKeyCode(kVK_LeftArrow), flags: [.maskShift, .maskNumericPad, .maskSecondaryFn])
        }
        result += events(0, text: glyph)
        guard result.count == 2 * (count + 1) else { return [] }
        return result
    }

    static func stickerRange(for selection: CFRange) -> CFRange? {
        guard selection.length == 0, selection.location >= 2 else { return nil }
        return CFRange(location: selection.location-2, length: 2)
    }

    func selectStickerMarker() -> Bool {
        guard !isSecure, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return false }
        let now = TextTarget(pid: pid)
        guard !now.isSecure, let element, let field = now.element, CFEqual(element, field),
              let cursor = selection(field), var range = Self.stickerRange(for: cursor),
              let param = AXValueCreate(.cfRange, &range) else { return false }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(field, kAXStringForRangeParameterizedAttribute as CFString,
                                                         param, &value) == .success,
              value as? String == ":s", !IsSecureEventInputEnabled(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let current = Self.focus(pid), CFEqual(current, field),
              let check = selection(field), check.location == cursor.location, check.length == 0,
              !IsSecureEventInputEnabled(), NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        else { return false }
        return AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, param) == .success
    }

    @discardableResult
    func insert(_ glyph: String, replacing shortcut: String = "") -> Bool {
        guard !isSecure, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return false }
        let current = TextTarget(pid: pid)
        guard !current.isSecure else { return false }
        if let element {
            guard let field = current.element, CFEqual(element, field) else { return false }
        }
        var selectWithKeys = !shortcut.isEmpty
        if !shortcut.isEmpty, let field = current.element, let selection = selection(field) {
            let length = shortcut.utf16.count
            guard selection.length == 0, selection.location >= length else { return false }
            var range = CFRange(location: selection.location - length, length: length)
            guard let param = AXValueCreate(.cfRange, &range) else { return false }
            var value: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(field, kAXStringForRangeParameterizedAttribute as CFString,
                                                         param, &value) == .success {
                guard value as? String == shortcut else { return false }
                // Select only the verified shortcut, then let the app perform a normal edit.
                selectWithKeys = AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString,
                                                              param) != .success
            }
        }
        guard !IsSecureEventInputEnabled(), NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            return false
        }
        // Editors without text-range support can still select the ASCII shortcut
        // with Shift-Left. Never synthesize a series of destructive delete presses.
        let input = Self.typingEvents(glyph, select: selectWithKeys ? shortcut.utf8.count : 0)
        guard !input.isEmpty else { return false }
        for event in input { event.postToPid(pid) }
        return true
    }
}
