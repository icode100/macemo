import AppKit

private final class Rows: Surface {
    let library: Library
    var matches = [Match]()
    var selected = 0
    var query = ""
    var picked: ((Int) -> Void)?
    static let height: CGFloat = 40
    init(_ library: Library) {
        self.library = library
        super.init(frame: NSRect(x: 0, y: 0, width: 293, height: 52))
        radius = 14
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let row = Int(floor((point.y - 6) / Self.height))
        if matches.indices.contains(row) { picked?(row) }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        func text(_ string: String, _ rect: NSRect, _ font: NSFont, _ color: NSColor) {
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byTruncatingTail
            (string as NSString).draw(in: rect, withAttributes: [
                .font: font, .foregroundColor: color, .paragraphStyle: style
            ])
        }
        for (i, match) in matches.enumerated() {
            let item = library.db.items[match.id]
            let y = 6 + CGFloat(i) * Self.height
            if i == selected {
                rounded(NSRect(x: 6, y: y, width: bounds.width - 12, height: 40), 9,
                        .macemoYellow.withAlphaComponent(0.3))
                text("↩", NSRect(x: 263, y: y + 10, width: 20, height: 22),
                     .systemFont(ofSize: 15, weight: .medium), .secondaryLabelColor)
            }
            text(library.glyph(match), NSRect(x: 14, y: y + 4, width: 36, height: 33),
                 .systemFont(ofSize: 25), .labelColor)
            let aliases = library.db.customCodes(match.id)
            let code = aliases.first { $0.hasPrefix(query.lowercased()) } ?? item.code
            let suffix = match.tone.map { "_tone" + $0 } ?? ""
            text(":\(code)\(suffix):", NSRect(x: 53, y: y + 3, width: 202, height: 17),
                 .monospacedSystemFont(ofSize: 13, weight: .semibold), .labelColor)
            text(item.name, NSRect(x: 53, y: y + 20, width: 202, height: 16),
                 .systemFont(ofSize: 12), .secondaryLabelColor)
        }
    }
}

final class Suggestions {
    private let rows: Rows
    let panel: FloatingPanel
    var picked: ((Int) -> Void)? { didSet { rows.picked = picked } }

    init(_ library: Library) {
        rows = Rows(library)
        panel = FloatingPanel(view: rows)
    }

    func update(_ state: Completion, anchor: NSRect) {
        guard !state.results.isEmpty else { panel.orderOut(nil); return }
        rows.matches = state.page
        rows.selected = state.selection - state.start
        rows.query = state.query ?? ""
        panel.setContentSize(NSSize(width: 293, height: 12 + CGFloat(rows.matches.count) * Rows.height))
        panel.position(below: anchor)
        rows.needsDisplay = true
        panel.orderFrontRegardless()
    }

    func hide() {
        rows.query = ""
        rows.matches.removeAll()
        if panel.isVisible { panel.orderOut(nil) }
    }
}
