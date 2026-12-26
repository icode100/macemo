import AppKit

extension NSColor {
    static var macemoYellow: NSColor { NSColor(srgbRed: 1, green: 0.802, blue: 0.185, alpha: 1) }
    static var surface: NSColor { NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(white: 0.135, alpha: 1) : NSColor(white: 0.998, alpha: 1)
    } }
    static var ink: NSColor { NSColor(white: 0.095, alpha: 1) }
}

func label(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular,
           color: NSColor = .labelColor) -> NSTextField {
    let field = NSTextField(labelWithString: text)
    field.font = NSFont.systemFont(ofSize: size, weight: weight)
    field.textColor = color
    field.lineBreakMode = .byTruncatingTail
    return field
}

func symbol(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight = .medium) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size, weight: weight))
}

extension NSView {
    func place(_ view: NSView, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
        view.frame = NSRect(x: x, y: y, width: width, height: height)
        addSubview(view)
    }

    func rounded(_ rect: NSRect, _ radius: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }
}

class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

class Surface: FlippedView {
    var radius: CGFloat = 20
    override func draw(_ dirtyRect: NSRect) {
        rounded(bounds, radius, .surface)
        NSColor.labelColor.withAlphaComponent(0.1).setStroke()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius).stroke()
    }
    func separator(at y: CGFloat) {
        NSColor.labelColor.withAlphaComponent(0.13).setFill()
        NSRect(x: 16, y: y, width: bounds.width - 32, height: 0.6).fill()
    }
}

class FloatingPanel: NSPanel {
    init(view: NSView) {
        super.init(contentRect: view.bounds, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isFloatingPanel = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        contentView = view
    }

    func position(below anchor: NSRect, centered: Bool = false) {
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: anchor.midX, y: anchor.midY)) }
        let visible = (screen ?? NSScreen.main)?.visibleFrame.insetBy(dx: 7, dy: 7) ?? .zero
        let x = centered ? anchor.midX - frame.width / 2 : anchor.minX
        let below = anchor.minY - 6 - frame.height
        let y = below < visible.minY ? anchor.maxY + 6 : below
        setFrameOrigin(NSPoint(x: max(visible.minX, min(x, visible.maxX - frame.width)),
                               y: max(visible.minY, min(y, visible.maxY - frame.height))))
    }
}

final class ActionButton: NSButton {
    var clicked: (() -> Void)?
    var hovered: (() -> Void)?
    var rightClicked: (() -> Void)?
    var fill: NSColor? { didSet { needsDisplay = true } }
    var radius: CGFloat = 9
    var darkTitle = false
    private var pointerInside = false
    private var tracking: NSTrackingArea?

    init(_ title: String, help: String? = nil, action: (() -> Void)? = nil) {
        super.init(frame: .zero)
        isBordered = false
        setButtonType(.momentaryChange)
        self.title = title
        toolTip = help
        if let help { setAccessibilityLabel(help) }
        clicked = action
        target = self
        self.action = #selector(performClickAction)
        focusRingType = .none
        font = .systemFont(ofSize: 13, weight: .semibold)
    }

    required init?(coder: NSCoder) { fatalError() }
    @objc private func performClickAction() { clicked?() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved,
            .inVisibleRect, .activeAlways], owner: self)
        addTrackingArea(area)
        tracking = area
    }
    override func rightMouseDown(with event: NSEvent) {
        if let rightClicked { rightClicked() } else { super.rightMouseDown(with: event) }
    }
    override func mouseEntered(with event: NSEvent) { pointerInside = true; needsDisplay = true }
    override func mouseMoved(with event: NSEvent) { hovered?() }
    override func mouseExited(with event: NSEvent) { pointerInside = false; needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        if let fill { rounded(bounds, radius, fill) }
        if isHighlighted || (pointerInside && hovered == nil) {
            rounded(bounds, radius, .labelColor.withAlphaComponent(isHighlighted ? 0.13 : 0.065))
        }
        if darkTitle, isEnabled {
            let text = NSAttributedString(string: title, attributes: [.font: font!, .foregroundColor: NSColor.ink])
            let size = text.size()
            text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
        } else {
            super.draw(dirtyRect)
        }
    }
}

final class MenuAction: NSMenuItem {
    private var handler: () -> Void
    init(_ text: String, checked: Bool = false, action: @escaping () -> Void) {
        handler = action
        super.init(title: text, action: #selector(invoke), keyEquivalent: "")
        target = self
        if checked { state = .on }
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func invoke() { handler() }
}
