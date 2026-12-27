import AppKit
import UniformTypeIdentifiers

enum StickerPaste {
    static let images: [NSPasteboard.PasteboardType] = [
        .init(UTType.gif.identifier), .init(UTType.webP.identifier), .png, .init("public.webp"), .tiff
    ]

    static func read(_ board: NSPasteboard) throws -> [StickerInput] {
        if let items = board.pasteboardItems, items.contains(where: { $0.types.contains(.fileURL) }) {
            guard items.count <= StickerInput.batchLimit else { throw StickerError.tooMany }
            let files: [StickerInput] = items.compactMap {
                guard let value = $0.string(forType: .fileURL), let url = URL(string: value),
                      StickerInput.local(url) else { return nil }
                return .file(url)
            }
            if !files.isEmpty { return files }
        }
        if let type = board.availableType(from: images), let data = board.data(forType: type) {
            guard data.count <= StickerInput.byteLimit else { throw StickerError.invalid }
            return [.paste(data)]
        }
        return []
    }

    static func type(_ data: Data) -> NSPasteboard.PasteboardType {
        StickerMotion.isGIF(data) ? .init(UTType.gif.identifier) : .png
    }

    static func write(_ data: Data, to board: NSPasteboard) -> Bool {
        let image = NSPasteboardItem()
        guard image.setData(data, forType: StickerPaste.type(data)) else { return false }
        board.clearContents()
        return board.writeObjects([image])
    }
}

private final class PlayingImage: NSImageView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class StickerTile: NSButton, NSDraggingSource {
    var hover: (() -> Void)?
    var edit: (() -> Void)?
    var star: (() -> Void)?
    var export: (() -> Data?)?
    var dragged: (() -> Void)?
    private var playback: NSImageView?
    var animated = false
    var active = false {
        didSet {
            needsDisplay = true
            playback?.animates = false
            playback?.removeFromSuperview()
            playback = nil
            guard active, animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                  let image, let bytes = export?(), let gif = NSImage(data: bytes) else { return }
            let preview = PlayingImage(frame: imageRect(image))
            preview.imageScaling = .scaleProportionallyUpOrDown
            preview.image = gif
            preview.animates = true
            addSubview(preview)
            playback = preview
        }
    }
    var starred = false
    private var origin: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.inVisibleRect, .mouseMoved, .activeAlways],
                                       owner: self))
    }
    override func mouseMoved(with event: NSEvent) { hover?() }
    override func rightMouseDown(with event: NSEvent) { edit?() }
    override func mouseDown(with event: NSEvent) {
        hover?()
        origin = event.locationInWindow
    }
    override func mouseUp(with event: NSEvent) {
        defer { origin = nil }
        guard origin != nil, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        if event.modifierFlags.contains(.option) { star?() }
        else { performClick(nil) }
    }
    override func mouseDragged(with event: NSEvent) {
        guard let origin, hypot(origin.x-event.locationInWindow.x, origin.y-event.locationInWindow.y) >= 4,
              let image, let data = export?() else { return }
        self.origin = nil
        let item = NSPasteboardItem()
        item.setData(data, forType: StickerPaste.type(data))
        let drag = NSDraggingItem(pasteboardWriter: item)
        drag.setDraggingFrame(imageRect(image), contents: image)
        beginDraggingSession(with: [drag], event: event, source: self)
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }
    func draggingSession(_ session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation) {
        if operation.contains(.copy) { dragged?() }
    }
    private func imageRect(_ image: NSImage) -> NSRect {
        let scale = min((bounds.width-12)/image.size.width, (bounds.height-10)/image.size.height)
        let w = image.size.width * scale, h = image.size.height * scale
        return NSRect(x: bounds.midX-w/2, y: bounds.midY-h/2, width: w, height: h)
    }
    override func draw(_ dirtyRect: NSRect) {
        if active { rounded(bounds, 12, .macemoYellow.withAlphaComponent(0.27)) }
        if animated {
            rounded(NSRect(x: 1, y: 1, width: 25, height: 14), 4, .labelColor.withAlphaComponent(0.12))
            let tag = NSAttributedString(string: "GIF", attributes: [.foregroundColor: NSColor.labelColor,
                .font: NSFont.systemFont(ofSize: 9, weight: .bold)])
            tag.draw(at: NSPoint(x: 5, y: 2))
        }
        if playback == nil, let image {
            image.draw(in: imageRect(image), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        if starred {
            let heart = NSAttributedString(string: "♥", attributes: [.foregroundColor: NSColor.systemPink,
                .font: NSFont.systemFont(ofSize: 13, weight: .bold)])
            heart.draw(at: NSPoint(x: bounds.width - 15, y: isFlipped ? 0 : bounds.height - 17))
        }
    }
}

private final class StickerGrid: FlippedView {
    static let columns = 4
    static let height: CGFloat = 82
    var items = [Sticker]() {
        didSet {
            for button in tiles.values { button.removeFromSuperview() }
            tiles.removeAll()
            let rows = max(3, (items.count + Self.columns - 1) / Self.columns)
            setFrameSize(NSSize(width: 368, height: CGFloat(rows) * Self.height))
            refresh()
        }
    }
    var index = 0 {
        didSet {
            tiles[oldValue]?.active = false
            tiles[index]?.active = true
        }
    }
    var choose: ((Int) -> Void)?
    var hover: ((Int) -> Void)?
    var edit: ((Int) -> Void)?
    var star: ((Int) -> Void)?
    var bytes: ((Sticker) -> Data?)?
    var used: ((Sticker) -> Void)?
    var preview: ((Sticker) -> NSImage?)?
    private var tiles = [Int: StickerTile]()

    func rect(_ i: Int) -> NSRect {
        NSRect(x: CGFloat(i % Self.columns)*92, y: CGFloat(i / Self.columns)*Self.height,
               width: 92, height: Self.height)
    }
    func stopPreview() { tiles[index]?.active = false }
    @objc private func clicked(_ button: NSButton) { choose?(button.tag) }
    @objc func refresh() {
        let first = max(0, Int(floor(visibleRect.minY / Self.height))*Self.columns)
        let limit = min(items.count, Int(ceil(visibleRect.maxY / Self.height))*Self.columns)
        for (i, view) in tiles where i < first || i >= limit {
            view.removeFromSuperview()
            tiles.removeValue(forKey: i)
        }
        guard first < limit else { return }
        for i in first..<limit where tiles[i] == nil {
            let item = items[i]
            let tile = StickerTile(frame: rect(i).insetBy(dx: 2, dy: 2))
            tile.title = ""
            tile.image = preview?(item)
            tile.isBordered = false
            tile.focusRingType = .none
            tile.setAccessibilityLabel("Copy " + item.name)
            tile.toolTip = item.name + " · Click to copy, drag to share, ⌥-click to favorite, right-click to edit"
            tile.tag = i
            tile.target = self
            tile.action = #selector(clicked(_:))
            tile.animated = item.isGIF
            tile.starred = item.favorite
            tile.hover = { [weak self] in self?.hover?(i) }
            tile.edit = { [weak self] in self?.edit?(i) }
            tile.star = { [weak self] in self?.star?(i) }
            tile.export = { [weak self] in self?.bytes?(item) }
            tile.dragged = { [weak self] in self?.used?(item) }
            tiles[i] = tile
            tile.active = i == index
            addSubview(tile)
        }
    }
}

final class StickerPane: FlippedView {
    private let store: StickerStore
    private var all = [Sticker]()
    private let grid = StickerGrid(frame: NSRect(x: 0, y: 0, width: 368, height: 246))
    private let cache = NSCache<NSString, NSImage>()
    private let favorite = ActionButton("", help: "Toggle favorite")
    private let pencil = ActionButton("", help: "Edit sticker name, pack and keywords")
    private let title = label("", 14, .semibold)
    private let subtitle = label("", 12, color: .secondaryLabelColor)
    private let copy = ActionButton("Copy  ↩")
    private let hint = label("", 12, color: .secondaryLabelColor)
    private let empty = label("", 14, .medium, color: .secondaryLabelColor)
    private let packs = ActionButton("Packs  ⌄")
    private var tabs = [ActionButton]()
    private let filters: [Sticker.Filter] = [.all, .gifs, .favorites, .recent, .imported]
    private var filter = Sticker.Filter.all
    private var query = ""
    private(set) var busy = false
    private var reset: DispatchWorkItem?
    private var pinned = false
    var modal: ((() -> Void) -> Void)?
    var showMenu: ((NSMenu, NSButton) -> Void)?
    var clearSearch: (() -> Void)?
    var copied: (() -> Void)?
    var index: Int { grid.index }
    var count: Int { grid.items.count }
    var selected: Sticker? { grid.items.indices.contains(index) ? grid.items[index] : nil }

    init(store: StickerStore) {
        self.store = store
        super.init(frame: .zero)
        cache.countLimit = 64
        cache.totalCostLimit = 10 * 1024 * 1024
        registerForDraggedTypes(StickerPaste.images + [.fileURL])
        for (i, entry) in [("All",34), ("GIFs",43), ("Favorites",69), ("Recent",57), ("Imported",68)].enumerated() {
            let button = ActionButton(entry.0) { [weak self] in
                guard let self else { return }
                self.apply(self.filters[i])
            }
            button.font = .systemFont(ofSize: 12, weight: .medium)
            place(button, (tabs.last?.frame.maxX ?? 14)+3, 8, CGFloat(entry.1), 28)
            tabs.append(button)
        }
        packs.font = .systemFont(ofSize: 12, weight: .medium)
        packs.clicked = { [weak self] in self?.showPacks() }
        place(packs, 304, 8, 83, 28)
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.documentView = grid
        place(scroll, 18, 53, 379, 246)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(grid, selector: #selector(StickerGrid.refresh),
            name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        grid.preview = { [weak self] in self?.thumbnail($0) }
        grid.bytes = { [weak self] item in try? self?.store.data(for: item) }
        grid.used = { [weak self] item in self?.record(item) }
        grid.hover = { [weak self] i in
            guard let self, !self.pinned && self.index != i else { return }
            self.select(i)
        }
        grid.choose = { [weak self] i in self?.select(i); self?.choose() }
        grid.edit = { [weak self] i in self?.select(i); self?.edit() }
        grid.star = { [weak self] i in self?.select(i); self?.star() }
        empty.alignment = .center
        place(empty, 16, 163, 372, 22)
        place(title, 19, 322, 193, 20)
        place(subtitle, 19, 344, 193, 20)
        favorite.clicked = { [weak self] in self?.star() }
        place(favorite, 217, 327, 32, 32)
        pencil.image = symbol("pencil", 16)
        pencil.clicked = { [weak self] in self?.edit() }
        place(pencil, 254, 327, 32, 32)
        copy.darkTitle = true
        copy.clicked = { [weak self] in self?.choose() }
        place(copy, 299, 327, 86, 34)
        let whatsapp = ActionButton("From WhatsApp…") { [weak self] in self?.whatsApp() }
        whatsapp.font = .systemFont(ofSize: 12, weight: .semibold)
        whatsapp.alignment = .left
        place(whatsapp, 17, 386, 125, 28)
        hint.alignment = .right
        place(hint, 144, 391, 241, 19)
        note()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func thumbnail(_ item: Sticker) -> NSImage? {
        if let image = cache.object(forKey: item.id as NSString) { return image }
        do {
            let cg = try item.builtIn ? StickerArt.draw(item.id, size: 160)
                                      : StickerInput.thumbnail(store.data(for: item), size: 160)
            let image = NSImage(cgImage: cg, size: .zero)
            cache.setObject(image, forKey: item.id as NSString, cost: cg.bytesPerRow * cg.height)
            return image
        } catch { return symbol("exclamationmark.triangle", 15) }
    }

    private func note(_ text: String? = nil) {
        reset?.cancel()
        hint.stringValue = text ?? (busy ? "Importing…" : "Drop images or GIFs  ·  ⌘V to paste")
        hint.toolTip = hint.stringValue
        guard text != nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.note() }
        reset = work
        DispatchQueue.main.asyncAfter(deadline: .now()+4, execute: work)
    }

    func open() { refresh(); apply(.all) }
    func close() { query = ""; grid.stopPreview() }

    private func refresh() {
        do { all = try store.items() }
        catch { note("Can’t open the sticker library") }
    }

    private func apply(_ newFilter: Sticker.Filter) {
        filter = newFilter
        clearSearch?()
        search("")
    }

    func search(_ text: String, retaining id: String? = nil) {
        query = text
        pinned = false
        for (i, button) in tabs.enumerated() {
            button.fill = filter == filters[i] ? .macemoYellow : nil
            button.darkTitle = filter == filters[i]
        }
        if case .pack(let name) = filter {
            packs.title = (name.count > 8 ? String(name.prefix(7)) + "…" : name) + " ⌄"
            packs.darkTitle = true
            packs.fill = .macemoYellow
            packs.toolTip = name
        } else {
            packs.title = "Packs  ⌄"
            packs.darkTitle = false
            packs.fill = nil
            packs.toolTip = "Filter by pack or clear recents"
        }
        grid.items = Sticker.search(all, text, in: filter)
        empty.isHidden = count > 0
        empty.stringValue = text.isEmpty ? "No stickers here yet" : "No matching stickers"
        let position = id.flatMap { key in grid.items.firstIndex { $0.id == key } } ?? 0
        if position == 0 { grid.scroll(.zero) }
        select(position)
        grid.scrollToVisible(grid.rect(position))
        grid.refresh()
    }

    func move(_ step: Int) {
        guard count > 0 else { return }
        pinned = true
        select(min(count-1, max(0, index + step)))
        grid.scrollToVisible(grid.rect(index))
    }

    private func select(_ i: Int) {
        grid.index = i
        let item = selected
        title.stringValue = item?.name ?? "Add a sticker"
        subtitle.stringValue = item.map { [$0.pack, $0.keywords].filter { !$0.isEmpty }.joined(separator: "  ·  ") }
            ?? "Import, paste or drop an image"
        subtitle.toolTip = subtitle.stringValue
        favorite.image = symbol(item?.favorite == true ? "heart.fill" : "heart", 15)
        favorite.contentTintColor = item?.favorite == true ? .systemPink : .secondaryLabelColor
        favorite.isHidden = item == nil
        pencil.isHidden = item == nil
        copy.isEnabled = item != nil
        copy.fill = item == nil ? .labelColor.withAlphaComponent(0.07) : .macemoYellow
    }

    private func record(_ item: Sticker) {
        do { try store.record(item); refresh() }
        catch { note("Couldn’t update recents") }
    }

    func choose() {
        guard let item = selected else { return }
        guard let data = try? store.data(for: item), StickerPaste.write(data, to: .general)
        else { note("Couldn’t copy this sticker"); return }
        pinned = true
        note("Copied  ·  Paste with ⌘V")
        record(item)
        copied?()
    }

    private func star() {
        guard let item = selected else { return }
        do {
            try store.toggleFavorite(item)
            refresh()
            search(query, retaining: item.id)
            pinned = true
        } catch { note("Couldn’t save favorite") }
    }

    private func showPacks() {
        let list = NSMenu()
        for pack in Set(all.map(\.pack)).sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }) {
            list.addItem(MenuAction(pack, checked: filter == .pack(pack)) { [weak self] in self?.apply(.pack(pack)) })
        }
        if all.contains(where: { $0.lastUsed > 0 }) {
            list.addItem(.separator())
            list.addItem(MenuAction("Clear recent stickers") { [weak self] in
                guard let self else { return }
                do { try self.store.clearRecent(); self.refresh(); self.search(self.query) }
                catch { self.note("Couldn’t clear recents") }
            })
        }
        showMenu?(list, packs)
    }

    private func edit() {
        guard let item = selected else { return }
        modal? {
            let dialog = NSAlert()
            dialog.messageText = "Edit sticker"
            dialog.informativeText = "Type a new pack name to create a pack. Separate keywords with commas."
            dialog.icon = self.thumbnail(item)
            let fields = FlippedView(frame: NSRect(x: 0, y: 0, width: 300, height: 110))
            func field(_ labelText: String, _ value: String, _ y: CGFloat) -> NSTextField {
                let box = NSTextField(string: value)
                box.setAccessibilityLabel(labelText)
                box.cell?.usesSingleLineMode = true
                box.cell?.isScrollable = true
                fields.place(label(labelText, 12, .medium), 0, y+4, 72, 20)
                fields.place(box, 74, y, 224, 26)
                return box
            }
            let name = field("Name", item.name, 0)
            let pack = field("Pack", item.pack, 36)
            let words = field("Keywords", item.keywords, 72)
            dialog.accessoryView = fields
            dialog.window.initialFirstResponder = name
            dialog.addButton(withTitle: "Save")
            dialog.addButton(withTitle: "Cancel")
            if !item.builtIn { dialog.addButton(withTitle: "Remove…").hasDestructiveAction = true }
            while true {
                switch dialog.runModal() {
                case .alertFirstButtonReturn:
                    do {
                        try self.store.edit(item, name: name.stringValue, pack: pack.stringValue,
                                            keywords: words.stringValue)
                        self.refresh()
                        self.filter = .all
                        self.clearSearch?()
                        self.search("", retaining: item.id)
                    } catch StickerError.invalid {
                        dialog.informativeText = "Use 1–64 characters for the name, 1–48 for the pack and up to 256 for keywords."
                        continue
                    } catch { self.note("Couldn’t save sticker") }
                case .alertThirdButtonReturn where !item.builtIn:
                    let confirm = NSAlert()
                    confirm.messageText = "Remove this sticker from Macemo?"
                    confirm.informativeText = "This deletes Macemo’s copy and keywords. Your original stays where it is."
                    confirm.addButton(withTitle: "Cancel")
                    confirm.addButton(withTitle: "Remove").hasDestructiveAction = true
                    guard confirm.runModal() == .alertSecondButtonReturn else { continue }
                    do {
                        try self.store.remove(item)
                        self.cache.removeObject(forKey: item.id as NSString)
                        self.refresh()
                        self.apply(.imported)
                    } catch { self.note("Couldn’t remove sticker") }
                default: break
                }
                break
            }
        }
    }

    func importFiles() { modal? { self.pickFiles(whatsApp: false) } }

    private func whatsApp() {
        modal? {
            let dialog = NSAlert()
            dialog.messageText = "Add WhatsApp stickers and GIFs"
            dialog.informativeText = """
            If WhatsApp lets you copy a sticker or GIF as an image, copy it and choose Paste Image here.

            Or select saved stickers, GIFs or short MP4 files. For a chat exported with media, unzip it first and choose the folder containing the stickers. Macemo only imports WebP and GIF files from the top level.

            Animated WebP becomes GIF. Select MP4 clips up to 10 seconds individually to convert them to silent GIFs.
            """
            dialog.addButton(withTitle: "Choose Files or Folder…")
            dialog.addButton(withTitle: "Cancel")
            dialog.addButton(withTitle: "Paste Image")
            switch dialog.runModal() {
            case .alertFirstButtonReturn: self.pickFiles(whatsApp: true)
            case .alertThirdButtonReturn:
                if !self.paste(.general, pack: "WhatsApp") { self.note("Copy a sticker image first") }
            default: break
            }
        }
    }

    private func pickFiles(whatsApp: Bool) {
        let picker = NSOpenPanel()
        picker.title = whatsApp ? "Import from WhatsApp" : "Import stickers"
        picker.message = whatsApp ? "Choose images, GIFs, short MP4s or one extracted folder of WebP and GIF files."
                                   : "PNG, WebP, GIF or MP4 up to 8 MB each. MP4 clips up to 10 seconds become silent GIFs."
        picker.prompt = "Import"
        picker.allowedContentTypes = whatsApp ? [.png, .webP, .gif, .mpeg4Movie, .folder] : [.png, .webP, .gif, .mpeg4Movie]
        let packField = NSComboBox(frame: NSRect(x: 48, y: 0, width: 218, height: 28))
        packField.addItems(withObjectValues: Set(all.map(\.pack)).sorted())
        packField.stringValue = whatsApp ? "WhatsApp" : "My stickers"
        packField.setAccessibilityLabel("Destination sticker pack")
        packField.completes = true
        let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 270, height: 32))
        accessory.place(label("Pack", 13), 0, 6, 44, 20)
        accessory.addSubview(packField)
        picker.accessoryView = accessory
        picker.isAccessoryViewDisclosed = true
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = whatsApp
        picker.resolvesAliases = false
        guard picker.runModal() == .OK else { return }
        let pack = packField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard StickerStore.validPack(pack) else { note("Use 1–48 characters for the pack"); return }
        let urls = picker.urls
        if urls.contains(where: \.hasDirectoryPath) {
            guard whatsApp, urls.count == 1 else { note("Choose just one folder"); return }
            let folder = urls[0]
            do {
                let files = try StickerInput.mediaFiles(in: folder)
                guard !files.isEmpty else { note("No WebP or GIF files found"); return }
                let confirm = NSAlert()
                confirm.messageText = "Import \(files.count) WebP or GIF images?"
                confirm.informativeText = "This adds every WebP and GIF image in the selected folder to “\(pack)”, including any that aren’t stickers."
                confirm.addButton(withTitle: "Import")
                confirm.addButton(withTitle: "Cancel")
                if confirm.runModal() == .alertFirstButtonReturn { load(files, pack: pack) }
            } catch StickerError.tooMany { note("Select up to 256 files at a time") }
            catch { note("Choose a local, extracted folder") }
        } else {
            load(urls.map(StickerInput.file), pack: pack)
        }
    }

    @discardableResult
    func paste(_ board: NSPasteboard, pack: String = "My stickers") -> Bool {
        do {
            let inputs = try StickerPaste.read(board)
            guard !inputs.isEmpty else { return false }
            load(inputs, pack: pack)
        } catch StickerError.tooMany { note("Select up to 256 files at a time") }
        catch { note("Use an image or GIF up to 8 MB") }
        return true
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !busy, !(sender.draggingSource is StickerTile),
              sender.draggingPasteboard.availableType(from: StickerPaste.images + [.fileURL]) != nil else { return [] }
        hint.stringValue = "Drop to add stickers"
        return .copy
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { note() }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard !(sender.draggingSource is StickerTile) else { return false }
        return paste(sender.draggingPasteboard)
    }

    // Decode serially off the UI thread. Commit one normalized image at a time
    // so selecting a large pack never queues a whole pack of full-size bitmaps.
    private func load(_ inputs: [StickerInput], pack: String) {
        guard !busy else { note("Wait for the current import"); return }
        guard !inputs.isEmpty, inputs.count <= StickerInput.batchLimit else { note("Select up to 256 files at a time"); return }
        busy = true
        note()
        Task { @MainActor in
            var added = 0, duplicates = 0, failed = 0
            for input in inputs {
                do {
                    let data = try await input.prepared()
                    if try store.add(data, pack: pack) { added += 1 } else { duplicates += 1 }
                } catch { failed += 1 }
            }
            let result = ["\(added) added", duplicates > 0 ? "\(duplicates) skipped" : "",
                          failed > 0 ? "\(failed) failed" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
            busy = false
            refresh()
            if added > 0 && !isHidden && window?.isVisible == true { apply(.imported) }
            note(result)
        }
    }
}
