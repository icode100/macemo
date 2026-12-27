import AppKit

/// Exercise event encoding and the fallback selection path entirely inside our own editor.
/// No global event tap, permission prompt, external app, or clipboard access.
@main struct Insertion {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let window = NSWindow(contentRect: NSRect(x: -3000, y: 0, width: 480, height: 150),
                              styleMask: [.titled], backing: .buffered, defer: false)
        let editor = NSTextView(frame: window.contentView!.bounds)
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        window.contentView = editor
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(editor)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        for (shortcut, glyph) in [(":smile", "😄"), (":namaste", "🙏"), (":+1", "👍🏽"),
                                   (":family", "👨‍👩‍👧‍👦"), (":india", "🇮🇳"), (":heart", "❤️"), ("", "🫡")] {
            let prefix = "🎉 hello "
            editor.string = prefix + shortcut + " world"
            editor.setSelectedRange(NSRange(location: (prefix + shortcut).utf16.count, length: 0))
            let events = TextTarget.typingEvents(glyph, select: shortcut.utf8.count)
            precondition(events.count == 2 * (shortcut.utf8.count + 1))
            for event in events {
                let key = NSEvent(cgEvent: event)!
                // AppKit normally fills in the destination window when delivering a CGEvent.
                // Recreate that dispatch locally, using the actual generated characters and flags.
                let routed = NSEvent.keyEvent(with: key.type, location: .zero,
                    modifierFlags: key.modifierFlags, timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: key.characters!,
                    charactersIgnoringModifiers: key.charactersIgnoringModifiers!,
                    isARepeat: false, keyCode: key.keyCode)!
                app.sendEvent(routed)
            }
            precondition(editor.string == prefix + glyph + " world", "Insertion for \(shortcut) gave \(editor.string)")
        }
        let marker = TextTarget.stickerRange(for: CFRange(location: 17, length: 0))
        precondition(marker?.location == 15 && marker?.length == 2)
        precondition(TextTarget.stickerRange(for: CFRange(location: 17, length: 1)) == nil)
        precondition(TextTarget.stickerRange(for: CFRange(location: 1, length: 0)) == nil)
        window.orderOut(nil)
        print("Passed local NSTextView replacement and insertion tests")
    }
}
