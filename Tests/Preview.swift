import AppKit

@main struct Preview {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let db = try Catalog(url: URL(fileURLWithPath: "Resources/Emoji.tsv"))
        let suite = "macemo.test.preview"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let library = Library(catalog: db, defaults: defaults)
        let picker = Browser(library)
        picker.show(at: NSRect(x: -5000, y: 200, width: 10, height: 10))
        picker.window.setFrameOrigin(NSPoint(x: -3000, y: 0))
        let view = picker.window.contentView!
        func capture(_ name: String, of view: NSView) throws {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.12))
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: ".build/\(name).png"))
        }
        let badge = view.subviews.compactMap { $0 as? PickerLogo }.first!
        func verifyLogo(dark: Bool) {
            let bitmap = badge.bitmapImageRepForCachingDisplay(in: badge.bounds)!
            badge.cacheDisplay(in: badge.bounds, to: bitmap)
            func yellow(_ x: Double, _ y: Double) -> Bool {
                let color = bitmap.colorAt(x: Int(Double(bitmap.pixelsWide) * x),
                                           y: Int(Double(bitmap.pixelsHigh) * y))!.usingColorSpace(.sRGB)!
                return color.redComponent > 0.85 && color.greenComponent > 0.6 && color.blueComponent < 0.35
            }
            precondition(yellow(0.50, 0.50) != dark, "Incorrect tile color")
            precondition(yellow(0.31, 0.34) == dark && yellow(0.69, 0.50) == dark, "Incorrect smile color")
        }
        picker.window.appearance = NSAppearance(named: .aqua)
        try capture("Browser", of: view)
        verifyLogo(dark: false)
        let field = view.subviews.first(where: { ($0 as? NSTextField)?.isEditable == true }) as! NSTextField
        field.stringValue = "puppy eyes"
        picker.controlTextDidChange(Notification(name: .init("search")))
        picker.window.appearance = NSAppearance(named: .darkAqua)
        picker.hotKeyActive = true
        picker.status = .enabled
        try capture("Search", of: view)
        verifyLogo(dark: true)
        picker.window.appearance = NSAppearance(named: .aqua)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        verifyLogo(dark: false)
        print("Passed live picker appearance changes in both directions")
        let grid = (view.subviews.compactMap { $0 as? NSScrollView }).first!.documentView!
        precondition(grid.subviews.count == 1)
        precondition((grid.subviews.first as? NSButton)?.title == "🥺")
        field.stringValue = "🫡"
        picker.controlTextDidChange(Notification(name: .init("search")))
        precondition((grid.subviews.first as? NSButton)?.title == "🫡")
        field.stringValue = "zzzzzz"
        picker.controlTextDidChange(Notification(name: .init("search")))
        precondition(grid.subviews.isEmpty)
        let flags = view.subviews.first { $0.toolTip == "Flags" } as! NSButton
        flags.performClick(nil)
        precondition(grid.frame.height > 1000)
        grid.scroll(NSPoint(x: 0, y: grid.frame.height - 230))
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        precondition(grid.subviews.contains { ($0 as? NSButton)?.title == "🇿🇼" })
        precondition(grid.subviews.count <= 48)
        var chosen = ""
        picker.show(at: .zero) { chosen = $0 }
        picker.window.setFrameOrigin(NSPoint(x: -3000, y: 0))
        func press(_ code: UInt16) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: 0, windowNumber: picker.window.windowNumber, context: nil,
                characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!
            picker.window.sendEvent(event)
        }
        press(124)
        press(36)
        precondition(chosen == "❤️" && !picker.visible)
        library.clearRecent()
        let updates = UpdatePanel()
        updates.window.setFrameOrigin(NSPoint(x: -3000, y: 0))
        updates.window.orderFront(nil)
        updates.window.appearance = NSAppearance(named: .aqua)
        var approvals = 0
        func reviewUpdate() {
            updates.display(title: "Macemo v1.1.0 is available", versions: "Installed  1.0.0    ·    Latest  v1.1.0",
                text: "What’s new\n\n• Macemo opens directly to emoji search. The sticker and GIF picker, media imports and the :s shortcut have been removed.\n\n• Your emoji shortcuts, recent emoji and settings carry over. Previously imported media stays on your Mac.\n\n• You can still review each update before installing it.",
                detail: "Update & Restart downloads the release, verifies its signature and replaces Macemo. Your shortcuts and settings stay in place. macOS may ask you to allow Accessibility again.") {
                    approvals += 1
                }
        }
        reviewUpdate()
        try capture("Updates", of: updates.window.contentView!)
        let buttons = updates.window.contentView!.subviews.compactMap { $0 as? NSButton }
        let accept = buttons.first { $0.title == "Update & Restart" }!
        precondition(approvals == 0 && accept.keyEquivalent.isEmpty)
        buttons.first { $0.title == "Later" }!.performClick(nil)
        precondition(approvals == 0 && !updates.window.isVisible)
        updates.window.orderFront(nil)
        reviewUpdate()
        accept.performClick(nil)
        accept.performClick(nil)
        precondition(approvals == 1)
        updates.window.close()
        print("Passed release notes, deferral and one-time confirmation tests")
        let popup = Suggestions(library)
        var state = Completion(db)
        for ch in ":heart" { _ = state.process(.character(ch)) }
        popup.update(state, anchor: .zero)
        popup.panel.setFrameOrigin(NSPoint(x: -3000, y: 0))
        popup.panel.appearance = NSAppearance(named: .aqua)
        try capture("Suggestions", of: popup.panel.contentView!)
        popup.hide()
        print("Passed picker search, reverse lookup, scrolling and keyboard tests")
        picker.hide()
    }
}
