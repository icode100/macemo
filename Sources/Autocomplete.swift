import AppKit
import Carbon.HIToolbox

final class Autocomplete {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private let library: Library
    private let popup: Suggestions
    private var state: Completion
    private var target: TextTarget?
    var openStickers: ((NSRect) -> Void)?
    private var anchor = NSRect.zero
    private var expiry: Timer?
    var suspended = false { didSet { cancel() } }
    var running: Bool { tap != nil }

    init(_ library: Library) {
        self.library = library
        state = Completion(library.db)
        popup = Suggestions(library)
        popup.picked = { [weak self] index in
            guard let self else { return }
            let action = self.state.choose(self.state.start + index)
            _ = self.perform(action)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(cancel),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    @discardableResult
    func start() -> Bool {
        guard !running else { return true }
        guard AXIsProcessTrusted() else { return false }
        let events: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = events.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, info in
                let owner = Unmanaged<Autocomplete>.fromOpaque(info!).takeUnretainedValue()
                return owner.handle(type, event) ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        cancel()
        if let tap { CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
        tap = nil
    }

    @objc func cancel() {
        state.reset()
        target = nil
        expiry?.invalidate()
        expiry = nil
        popup.hide()
    }

    private func expireLater() {
        expiry?.invalidate()
        expiry = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in self?.cancel() }
    }

    private func key(_ event: CGEvent) -> Completion.Key {
        switch Int(event.getIntegerValueField(.keyboardEventKeycode)) {
        case kVK_Delete: return .delete
        case kVK_UpArrow: return .up
        case kVK_DownArrow: return .down
        case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Tab: return .accept
        case kVK_Escape: return .escape
        default:
            var unit: UniChar = 0, length = 0
            event.keyboardGetUnicodeString(maxStringLength: 1, actualStringLength: &length, unicodeString: &unit)
            guard length == 1, let scalar = UnicodeScalar(unit) else { return .other }
            return .character(Character(scalar))
        }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            cancel()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard !suspended, event.getIntegerValueField(.eventSourceUserData) != TextTarget.eventTag else { return false }
        if type != .keyDown {
            let inPanel = popup.panel.isVisible && popup.panel.frame.contains(NSEvent.mouseLocation)
            if !inPanel { cancel() }
            return false
        }
        guard event.flags.intersection([.maskControl, .maskCommand, .maskAlternate]).isEmpty,
              !IsSecureEventInputEnabled() else {
            cancel()
            return false
        }
        let started = state.query == nil
        let action = state.process(key(event))
        if state.query != nil {
            if started {
                // Let the colon reach the host before requesting its caret bounds.
                guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
                      pid != getpid() else { cancel(); return false }
                anchor = NSRect(origin: NSEvent.mouseLocation, size: NSSize(width: 1, height: 14))
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.state.query != nil,
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
                    let target = TextTarget(pid: pid)
                    guard !target.isSecure else { self.cancel(); return }
                    self.target = target
                    if let caret = target.caret() { self.anchor = caret }
                    if !self.state.results.isEmpty { self.popup.update(self.state, anchor: self.anchor) }
                }
            }
            expireLater()
        }
        return perform(action)
    }

    private func perform(_ action: Completion.Action) -> Bool {
        switch action {
        case .pass: return false
        case .openStickers:
            let destination = target
            cancel()
            // Consume Space only after selecting the exact marker for manual paste.
            guard running, !suspended, let openStickers, let destination,
                  destination.selectStickerMarker() else { return false }
            openStickers(anchor)
            return true
        case .hide, .consume, .show:
            if state.query == nil {
                target = nil
                expiry?.invalidate()
            }
            if state.results.isEmpty { popup.hide() }
            else { popup.update(state, anchor: anchor) }
            return action == .consume
        case .replace(let shortcut, let match):
            let destination = target
            cancel()
            guard let destination, destination.insert(library.glyph(match), replacing: shortcut) else {
                NSSound.beep()
                return true
            }
            library.record(match)
            return true
        }
    }
}
