import AppKit

@main struct Preview {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let db = try Catalog(url: URL(fileURLWithPath: "Resources/Emoji.tsv"))
        let library = Library(catalog: db, defaults: UserDefaults(suiteName: "macemo.test.preview")!)
        let folder = URL(fileURLWithPath: ".build").absoluteURL.appendingPathComponent("preview-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = StickerStore(folder: folder)
        let picker = Browser(library, store: store)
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
        picker.show(at: .zero, stickerSearch: true)
        picker.window.setFrameOrigin(NSPoint(x: -3000, y: 0))
        let pane = view.subviews.compactMap { $0 as? StickerPane }.first!
        precondition(pane.count == 12 && !pane.isHidden)
        picker.window.appearance = NSAppearance(named: .aqua)
        try capture("Stickers", of: view)
        press(125)
        precondition(pane.index == 4)
        picker.window.appearance = NSAppearance(named: .darkAqua)
        try capture("Stickers-Dark", of: view)
        field.stringValue = "cat love"
        picker.controlTextDidChange(Notification(name: .init("search")))
        precondition(pane.count == 1 && pane.selected?.id == "art-cat")
        let favorite = pane.subviews.first { $0.toolTip == "Toggle favorite" } as! NSButton
        precondition(favorite.isEnabled && !favorite.isHidden && pane.selected?.favorite == false)
        // Let AppKit finish delivering the button action before checking both
        // the filtered grid and the persisted selection in the test library.
        let sent = favorite.sendAction(favorite.action!, to: favorite.target)
        precondition(sent)
        let deadline = Date().addingTimeInterval(1)
        while pane.selected?.favorite != true && Date() < deadline {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        }
        let storedFavorite = try store.items().first { $0.id == "art-cat" }?.favorite
        precondition(storedFavorite == true, "Favorite button did not persist art-cat")
        precondition(pane.selected?.id == "art-cat" && pane.selected?.favorite == true, "Favorite selection lost")
        // Explicit image import on an isolated board. Never read or change the user's clipboard.
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("a text query", forType: .string)
        precondition(!pane.paste(board))
        let bytes = try store.data(for: pane.selected!)
        precondition(StickerPaste.write(bytes, to: board))
        precondition(pane.paste(board, pack: "WhatsApp"))
        let timeout = Date().addingTimeInterval(5)
        while pane.selected?.pack != "WhatsApp" && Date() < timeout {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        precondition(pane.count == 1 && pane.selected?.pack == "WhatsApp")
        precondition(field.stringValue.isEmpty)
        // Exercise Finder-style file URL drops without touching any personal files.
        let file = folder.appendingPathComponent("synthetic.png").absoluteURL
        try bytes.write(to: file)
        let files = NSPasteboard.withUniqueName()
        defer { files.releaseGlobally() }
        files.clearContents()
        precondition(files.writeObjects([file as NSURL]))
        let dropped = try StickerPaste.read(files)
        precondition(dropped.count == 1, "Expected 1 file from \(files.types?.map { $0.rawValue } ?? []), received \(dropped.count)")
        let decoded = try dropped[0].normalized()
        precondition(!decoded.isEmpty)
        let animatedWebP = Data(base64Encoded: "UklGRqIAAABXRUJQVlA4WAoAAAACAAAAAQAAAQAAQU5JTQYAAAD/////AABBTk1GRAAAAAAAAAAAAAEAAAEAAMgAAABWUDhMLAAAAC8BQAAAH0CQbRvadtMTZNuGtp30BNm2oW1H/fzH/9tssw3IBihThVlE/2MHQU5NRioAAAAAAAAAAAABAAABAADIAAAAVlA4TBEAAAAvAUAAAAdQvepVr/+BiOh/AAA=")!
        let gif = try StickerInput.paste(animatedWebP).normalized()
        precondition(StickerPaste.write(gif, to: board))
        precondition(board.types?.contains(.init("com.compuserve.gif")) == true)
        precondition(pane.paste(board))
        let wait = Date().addingTimeInterval(5)
        while pane.selected?.isGIF != true && Date() < wait {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        let gifs = pane.subviews.compactMap { $0 as? NSButton }.first { $0.title == "GIFs" }!
        precondition(gifs.sendAction(gifs.action!, to: gifs.target))
        precondition(pane.count == 1 && pane.selected?.isGIF == true)
        let emoji = view.subviews.first { $0.toolTip == "Emoji (⌘1)" } as! NSButton
        emoji.performClick(nil)
        precondition(pane.isHidden && !grid.superview!.isHidden && !grid.subviews.isEmpty)
        picker.hide()
        print("Passed sticker picker, favorites, isolated paste, import and tab switching")
        let updates = UpdatePanel()
        updates.window.setFrameOrigin(NSPoint(x: -3000, y: 0))
        updates.window.orderFront(nil)
        updates.window.appearance = NSAppearance(named: .aqua)
        var approvals = 0
        func reviewUpdate() {
            updates.display(title: "Macemo v1 is available", versions: "Installed  0.0.0    ·    Latest  v1",
                text: "What’s new\n\n• Find stickers by keyword and organize them into packs.\n\n• Add stickers and GIFs from WhatsApp, or import your own images.\n\n• Review future changes before choosing Update & Restart.",
                detail: "Update & Restart downloads the release, verifies its signature and replaces Macemo. Settings and stickers stay in place. macOS may ask you to allow Accessibility again.") {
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
