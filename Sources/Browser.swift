import AppKit

private final class BrowserSurface: Surface {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        rounded(NSRect(x: 17, y: 54, width: 370, height: 39), 11, .labelColor.withAlphaComponent(0.055))
        rounded(NSRect(x: 148, y: 12, width: 157, height: 32), 10, .labelColor.withAlphaComponent(0.06))
        separator(at: 141)
        separator(at: 405)
        separator(at: 475)
    }
}

private final class PickerPanel: FloatingPanel {
    var handleKey: ((NSEvent) -> Bool)?
    var dismissed: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && handleKey?(event) == true { return }
        super.sendEvent(event)
    }
    override func resignKey() {
        super.resignKey()
        dismissed?()
    }
}

private final class Grid: FlippedView {
    static let columns = 8
    static let step: CGFloat = 46
    private var cells = [Int: ActionButton]()
    private var pinned = false
    var matches: [Match] = [] {
        didSet {
            for cell in cells.values { cell.removeFromSuperview() }
            cells.removeAll()
            pinned = false
            let rows = (matches.count + Self.columns - 1) / Self.columns
            setFrameSize(NSSize(width: 368, height: max(230, CGFloat(rows) * Self.step)))
            scroll(.zero)
            refresh()
        }
    }
    var selected = 0 { didSet { highlight(oldValue); highlight(selected) } }
    var select: ((Int) -> Void)?
    var choose: ((Int) -> Void)?
    var showDetails: ((Int) -> Void)?
    let library: Library
    init(_ library: Library) {
        self.library = library
        super.init(frame: NSRect(x: 0, y: 0, width: 368, height: 230))
    }
    required init?(coder: NSCoder) { fatalError() }

    private func highlight(_ position: Int) {
        cells[position]?.fill = position == selected ? .macemoYellow.withAlphaComponent(0.32) : nil
    }

    func rect(for index: Int) -> NSRect {
        NSRect(x: CGFloat(index % Self.columns) * Self.step,
               y: CGFloat(index / Self.columns) * Self.step, width: Self.step, height: Self.step)
    }

    // A large category still needs only the buttons inside the viewport.
    @objc func refresh() {
        let first = max(0, Int(floor(visibleRect.minY / Self.step)) * Self.columns)
        let end = min(matches.count, Int(ceil(visibleRect.maxY / Self.step)) * Self.columns)
        for (index, button) in cells where index < first || index >= end {
            button.removeFromSuperview()
            cells.removeValue(forKey: index)
        }
        guard first < end else { return }
        for i in first..<end where cells[i] == nil {
            let match = matches[i]
            let item = library.db.items[match.id]
            let button = ActionButton(library.glyph(match), help: item.name + " · Right-click for keywords") { [weak self] in
                self?.pinned = true
                if NSEvent.modifierFlags.contains(.option) { self?.showDetails?(i) }
                else { self?.choose?(i) }
            }
            button.font = .systemFont(ofSize: 29)
            button.radius = 10
            button.frame = rect(for: i).insetBy(dx: 1, dy: 1)
            button.rightClicked = { [weak self] in self?.showDetails?(i) }
            button.hovered = { [weak self] in
                guard let self, !self.pinned else { return }
                self.select?(i)
            }
            addSubview(button)
            cells[i] = button
            highlight(i)
        }
    }
    func showSelected() {
        pinned = false
        scrollToVisible(rect(for: selected))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.inVisibleRect, .mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseExited(with event: NSEvent) { pinned = false }
}

enum TypingStatus {
    case enabled, paused, needsAccess, unavailable
}

final class Browser: NSObject, NSTextFieldDelegate {
    private static let tabs = [
        ("Quick picks", "clock"), ("Smileys & emotion", "face.smiling"),
        ("People & body", "hand.wave"), ("Animals & nature", "pawprint"),
        ("Food & drink", "fork.knife"), ("Travel & places", "car"),
        ("Activities", "soccerball"), ("Objects", "lightbulb"),
        ("Symbols", "heart"), ("Flags", "flag")
    ]
    private let library: Library
    private let surface = BrowserSurface(frame: NSRect(x: 0, y: 0, width: 404, height: 518))
    private lazy var panel = PickerPanel(view: surface)
    private let search = NSTextField()
    private let clear = ActionButton("", help: "Clear search")
    private let hand = ActionButton("", help: "Choose preferred skin tone")
    private let settings = ActionButton("", help: "Settings and quit")
    private let heading = label("", 12, .semibold, color: .secondaryLabelColor)
    private let count = label("", 12, color: .secondaryLabelColor)
    private let preview = label("", 33)
    private let shortcode = label("", 14, .semibold)
    private let keywords = ActionButton("", help: "Show all keywords and shortcuts")
    private let primary = ActionButton("Copy")
    private let statusLabel = label("", 12, color: .secondaryLabelColor)
    private let shortcutHint = label("Open   ⌃⌘E", 12, .medium, color: .secondaryLabelColor)
    private let statusDot = label("●", 10)
    private let statusAction = ActionButton("")
    private let scroll = NSScrollView()
    private let grid: Grid
    private let emojiTab = ActionButton("Emoji", help: "Emoji (⌘1)")
    private let stickersTab = ActionButton("Stickers", help: "Stickers (⌘2)")
    private let add = ActionButton("", help: "Import stickers, GIFs or short MP4s (⌘I)")
    private let stickers: StickerPane
    private var emojiViews = [NSView]()
    private var stickerMode = false
    private var closeAfterCopy = false
    private let empty = label("No emoji found", 15, .medium)
    private let emptyHint = label("Try a shorter word or paste an emoji.", 13, color: .secondaryLabelColor)
    private var category = -1
    private var tabButtons: [ActionButton] = []
    private var pendingReset: DispatchWorkItem?
    private var showingMenu = false
    private var insert: ((String) -> Void)?
    private var anchor = NSRect.zero
    var settingsMenu: (() -> NSMenu)?
    var changeTyping: (() -> Void)?
    var didOpen: (() -> Void)?
    var didClose: (() -> Void)?
    var visible: Bool { panel.isVisible }
    var importing: Bool { stickers.busy }
    var window: NSWindow { panel }
    var hotKeyActive = false
    var status = TypingStatus.needsAccess { didSet { updateStatus() } }

    init(_ library: Library, store: StickerStore = StickerStore()) {
        self.library = library
        stickers = StickerPane(store: store)
        grid = Grid(library)
        super.init()
        panel.handleKey = { [weak self] in self?.handle($0) ?? false }
        panel.dismissed = { [weak self] in
            guard let self, !self.showingMenu else { return }
            self.hide()
        }
        surface.place(PickerLogo(), 19, 15, 26, 26)
        let title = label("macemo", 19, .bold)
        if let descriptor = title.font?.fontDescriptor.withDesign(.rounded) {
            title.font = NSFont(descriptor: descriptor, size: 19)
        }
        surface.place(title, 52, 15, 91, 26)
        emojiTab.clicked = { [weak self] in self?.mode(false) }
        stickersTab.clicked = { [weak self] in self?.mode(true) }
        emojiTab.font = .systemFont(ofSize: 12, weight: .semibold)
        stickersTab.font = emojiTab.font
        surface.place(emojiTab, 151, 15, 71, 26)
        surface.place(stickersTab, 223, 15, 79, 26)
        add.image = symbol("plus", 16, .semibold)
        add.clicked = { [weak self] in self?.stickers.importFiles() }
        surface.place(add, 316, 11, 34, 34)
        hand.font = .systemFont(ofSize: 18)
        hand.clicked = { [weak self] in self?.chooseTone() }
        surface.place(hand, 316, 11, 34, 34)
        settings.image = symbol("gearshape", 16)
        settings.contentTintColor = .secondaryLabelColor
        settings.clicked = { [weak self] in
            guard let self, let menu = self.settingsMenu?() else { return }
            self.show(menu, at: self.settings)
        }
        surface.place(settings, 353, 11, 34, 34)
        let magnifier = NSImageView()
        magnifier.image = symbol("magnifyingglass", 16)
        magnifier.contentTintColor = .secondaryLabelColor
        surface.place(magnifier, 28, 63, 21, 21)
        search.placeholderString = "Search keywords or paste an emoji"
        search.isBordered = false
        search.drawsBackground = false
        search.focusRingType = .none
        search.font = .systemFont(ofSize: 15)
        search.delegate = self
        search.setAccessibilityLabel("Search emoji")
        surface.place(search, 55, 63, 292, 22)
        clear.image = symbol("xmark.circle.fill", 14)
        clear.contentTintColor = .secondaryLabelColor
        clear.clicked = { [weak self] in self?.browse(-1) }
        surface.place(clear, 352, 60, 27, 27)
        for (i, tab) in Self.tabs.enumerated() {
            let button = ActionButton("", help: tab.0) { [weak self] in self?.browse(i - 1) }
            button.image = symbol(tab.1, 16)
            surface.place(button, 18 + CGFloat(i) * 37, 102, 34, 31)
            tabButtons.append(button)
        }
        surface.place(heading, 19, 151, 244, 18)
        count.alignment = .right
        surface.place(count, 259, 151, 126, 18)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.documentView = grid
        surface.place(scroll, 18, 170, 379, 230)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(grid, selector: #selector(Grid.refresh),
            name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        grid.select = { [weak self] in self?.select($0) }
        grid.choose = { [weak self] in self?.select($0); self?.chooseSelected() }
        grid.showDetails = { [weak self] in self?.select($0); self?.showKeywords() }
        empty.alignment = .center
        emptyHint.alignment = .center
        surface.place(empty, 18, 257, 368, 22)
        surface.place(emptyHint, 18, 281, 368, 22)
        preview.alignment = .center
        surface.place(preview, 15, 419, 48, 45)
        shortcode.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        shortcode.lineBreakMode = .byTruncatingMiddle
        surface.place(shortcode, 70, 420, 224, 19)
        keywords.alignment = .left
        keywords.font = .systemFont(ofSize: 12, weight: .medium)
        keywords.contentTintColor = .secondaryLabelColor
        keywords.clicked = { [weak self] in self?.showKeywords() }
        surface.place(keywords, 69, 440, 221, 21)
        primary.fill = .macemoYellow
        primary.darkTitle = true
        primary.clicked = { [weak self] in self?.chooseSelected() }
        surface.place(primary, 299, 423, 86, 34)
        surface.place(statusDot, 20, 491, 12, 16)
        surface.place(statusLabel, 34, 489, 231, 20)
        statusAction.font = .systemFont(ofSize: 12, weight: .medium)
        statusAction.alignment = .right
        statusAction.clicked = { [weak self] in self?.changeTyping?() }
        surface.place(statusAction, 263, 484, 122, 26)
        shortcutHint.alignment = .right
        surface.place(shortcutHint, 263, 489, 122, 20)
        emojiViews = surface.subviews.filter { $0.frame.minY >= 96 } + [hand]
        surface.place(stickers, 0, 96, 404, 422)
        stickers.clearSearch = { [weak self] in
            self?.search.stringValue = ""
            self?.clear.isHidden = true
            if let self, self.visible { self.panel.makeFirstResponder(self.search) }
        }
        stickers.copied = { [weak self] in
            if let self, self.closeAfterCopy || self.insert != nil { self.hide() }
        }
        stickers.showMenu = { [weak self] in self?.show($0, at: $1) }
        stickers.modal = { [weak self] body in
            guard let self else { return }
            self.showingMenu = true
            self.panel.orderOut(nil)
            NSApp.activate(ignoringOtherApps: true)
            body()
            self.panel.makeKeyAndOrderFront(nil)
            self.panel.makeFirstResponder(self.search)
            self.showingMenu = false
        }
        updateStatus()
    }

    func show(at rect: NSRect, stickerSearch: Bool = false, insert: ((String) -> Void)? = nil) {
        didOpen?()
        self.insert = insert
        closeAfterCopy = stickerSearch
        anchor = rect
        mode(stickerSearch)
        panel.position(below: rect, centered: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(search)
        grid.refresh()
    }

    func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        insert = nil
        stickers.close()
        search.stringValue = ""
        didClose?()
    }

    private func mode(_ showStickers: Bool) {
        pendingReset?.cancel()
        stickerMode = showStickers
        for view in emojiViews { view.isHidden = showStickers }
        stickers.isHidden = !showStickers
        add.isHidden = !showStickers
        for button in [emojiTab, stickersTab] {
            let active = button === (showStickers ? stickersTab : emojiTab)
            button.darkTitle = active
            button.fill = active ? .macemoYellow : nil
            button.setAccessibilityValue(active ? 1 : 0)
        }
        search.placeholderString = showStickers ? "Search stickers, GIFs or keywords" : "Search keywords or paste an emoji"
        search.setAccessibilityLabel(showStickers ? "Search stickers" : "Search emoji")
        if showStickers { stickers.open() }
        else { stickers.close(); updateStatus(); browse(-1) }
    }

    private func updateStatus() {
        guard !stickerMode else { return }
        statusDot.textColor = status == .enabled ? .systemGreen : .systemOrange
        shortcutHint.isHidden = status != .enabled || !hotKeyActive
        statusAction.isHidden = !shortcutHint.isHidden
        switch status {
        case .enabled:
            statusLabel.stringValue = "Autocomplete on"
            statusAction.title = "Pause"
        case .paused:
            statusLabel.stringValue = "Autocomplete paused"
            statusAction.title = "Resume"
        case .needsAccess, .unavailable:
            statusLabel.stringValue = status == .needsAccess ? "Type :smile in any app" : "Autocomplete unavailable"
            statusAction.title = status == .needsAccess ? "Enable…" : "Retry"
        }
    }

    func controlTextDidChange(_ obj: Notification) { reload() }

    private func browse(_ group: Int) {
        category = group
        search.stringValue = ""
        reload()
        if visible { panel.makeFirstResponder(search) }
    }

    private func reload() {
        hand.title = "👋" + ["": "", "1": "🏻", "2": "🏼", "3": "🏽", "4": "🏾", "5": "🏿"][library.tone, default: ""]
        let query = search.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        clear.isHidden = query.isEmpty
        if stickerMode { stickers.search(query); return }
        for (i, button) in tabButtons.enumerated() {
            let active = query.isEmpty && i == category + 1
            button.fill = active ? .macemoYellow : nil
            button.contentTintColor = active ? .ink : .secondaryLabelColor
        }
        heading.stringValue = query.isEmpty ? Self.tabs[category + 1].0 : "Search results"
        grid.matches = query.isEmpty ? library.db.browse(category, recent: library.recent) : library.db.search(query)
        let total = grid.matches.count
        count.stringValue = "\(total) emoji"
        empty.isHidden = total > 0
        emptyHint.isHidden = total > 0
        select(0, force: true)
    }

    private var selection: Match? {
        grid.matches.indices.contains(grid.selected) ? grid.matches[grid.selected] : nil
    }

    private func select(_ i: Int, force: Bool = false) {
        guard force || i != grid.selected else { return }
        grid.selected = i
        pendingReset?.cancel()
        primary.title = insert == nil ? "Copy  ↩" : "Insert  ↩"
        primary.isEnabled = selection != nil
        primary.fill = selection == nil ? .labelColor.withAlphaComponent(0.07) : .macemoYellow
        keywords.isHidden = selection == nil
        guard let match = selection else {
            preview.stringValue = ""
            shortcode.stringValue = ""
            return
        }
        let item = library.db.items[match.id]
        preview.stringValue = library.glyph(match)
        let suffix = match.tone.map { $0.isEmpty ? "" : "_tone" + $0 } ?? ""
        shortcode.stringValue = ":\(item.code)\(suffix):"
        shortcode.toolTip = shortcode.stringValue
        let tags = (library.db.customCodes(match.id) + item.keywords + Array(item.aliases.dropFirst()))
            .map { $0.replacingOccurrences(of: "_", with: " ") }
        var hint = tags.prefix(2).joined(separator: ", ")
        if hint.count > 16 { hint = tags.first ?? "" }
        keywords.title = hint.isEmpty || hint.count > 16 ? "All keywords  ⌄" : "\(hint)   ·   All keywords  ⌄"
        keywords.toolTip = tags.joined(separator: ", ")
    }

    private func chooseSelected() {
        guard let match = selection else { return }
        let glyph = library.glyph(match)
        library.record(match)
        if let insert {
            hide()
            insert(glyph)
        } else {
            copy(glyph)
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        pendingReset?.cancel()
        primary.title = "Copied ✓"
        let reset = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.select(self.grid.selected, force: true)
        }
        pendingReset = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1, execute: reset)
    }

    private func handle(_ event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command) {
            let actions = ["a": "selectAll:", "x": "cut:", "c": "copy:", "v": "paste:", "z": "undo:"]
            if let key = event.charactersIgnoringModifiers?.lowercased() {
                if key == "w" { hide(); return true }
                if key == "1" || key == "2" { mode(key == "2"); return true }
                if stickerMode && key == "i" { stickers.importFiles(); return true }
                if stickerMode && key == "v" && stickers.paste(.general) { return true }
                if let action = actions[key] {
                    return search.currentEditor()?.tryToPerform(NSSelectorFromString(action), with: nil) == true
                }
            }
            return false
        }
        let delta: Int
        let columns = stickerMode ? 4 : Grid.columns
        switch event.keyCode {
        case 53: hide(); return true
        case 36, 76:
            if stickerMode { stickers.choose() } else { chooseSelected() }
            return true
        case 123, 124:
            if !search.stringValue.isEmpty && !event.modifierFlags.contains(.option),
               let editor = search.currentEditor() {
                let range = editor.selectedRange
                if range.length > 0 || range.location < search.stringValue.utf16.count ||
                    (event.keyCode == 123 && (stickerMode ? stickers.index : grid.selected) == 0) { return false }
            }
            delta = event.keyCode == 123 ? -1 : 1
        case 125: delta = columns
        case 126: delta = -columns
        case 48: delta = event.modifierFlags.contains(.shift) ? -1 : 1
        default: return false
        }
        if stickerMode { stickers.move(delta); return true }
        if !grid.matches.isEmpty {
            select(max(0, min(grid.matches.count - 1, grid.selected + delta)))
            grid.showSelected()
        }
        return true
    }

    private func show(_ menu: NSMenu, at button: NSButton) {
        showingMenu = true
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
        showingMenu = false
        if visible { panel.makeKey(); panel.makeFirstResponder(search) }
    }

    private func chooseTone() {
        let menu = NSMenu()
        let names = ["👋  Default", "👋🏻  Light", "👋🏼  Medium-light", "👋🏽  Medium", "👋🏾  Medium-dark", "👋🏿  Dark"]
        for (i, name) in names.enumerated() {
            let value = i == 0 ? "" : String(i)
            menu.addItem(MenuAction(name, checked: value == library.tone) { [weak self] in
                self?.library.tone = value
                self?.reload()
            })
        }
        show(menu, at: hand)
    }

    private func showKeywords() {
        guard let match = selection else { return }
        let item = library.db.items[match.id]
        let menu = NSMenu()
        menu.addItem(MenuAction("Copy \(shortcode.stringValue)") { [weak self] in
            if let self { self.copy(self.shortcode.stringValue) }
        })
        menu.addItem(MenuAction("Add shortcut…") { [weak self] in self?.newShortcut(for: match) })
        let personal = library.db.customCodes(match.id)
        if !personal.isEmpty {
            let remove = NSMenuItem(title: "Remove shortcut", action: nil, keyEquivalent: "")
            let options = NSMenu()
            for alias in personal {
                options.addItem(MenuAction(":\(alias):") { [weak self] in
                    self?.library.updateShortcut(alias, for: nil)
                    self?.reload()
                })
            }
            remove.submenu = options
            menu.addItem(remove)
        }
        if !item.tones.isEmpty {
            let variants = NSMenuItem(title: "Skin tones", action: nil, keyEquivalent: "")
            let options = NSMenu()
            for tone in [""] + item.tones.keys.sorted() {
                let code = tone.isEmpty ? "" : "_tone" + tone
                options.addItem(MenuAction("\(item.rendered(tone))   :\(item.code)\(code):") { [weak self] in
                    self?.copy(item.rendered(tone))
                })
            }
            variants.submenu = options
            menu.addItem(variants)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Copy a search term", action: nil, keyEquivalent: ""))
        for term in personal + item.aliases + item.keywords {
            menu.addItem(MenuAction(":\(term)") { [weak self] in self?.copy(":" + term) })
        }
        show(menu, at: keywords)
    }

    private func newShortcut(for match: Match) {
        hide()
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Add a shortcut for \(library.glyph(match))"
        alert.informativeText = "Use letters, numbers and underscores. Leave out the colons."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 26))
        field.placeholderString = "my_shortcut"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        while alert.runModal() == .alertFirstButtonReturn {
            let key = Catalog.normalize(field.stringValue)
            if key.range(of: "^[a-z0-9][a-z0-9_]{0,47}$", options: .regularExpression) != nil,
               library.db.search(key).first.map({ !library.db.isExact(key, match: $0) }) ?? true {
                library.updateShortcut(key, for: match)
                break
            }
            alert.informativeText = "Choose an unused name with 1–48 letters, numbers or underscores."
        }
        show(at: anchor)
    }
}
