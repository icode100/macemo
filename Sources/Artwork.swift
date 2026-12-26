import AppKit

enum Artwork {
    // A sideways smile made from the two characters that started it all.
    private static func smile(_ context: CGContext, in rect: CGRect, ink: CGColor) {
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / 100, y: rect.height / 100)
        context.setFillColor(ink)
        context.setStrokeColor(ink)
        for y in [CGFloat(32), 68] {
            context.fillEllipse(in: CGRect(x: 20, y: y - 8.5, width: 17, height: 17))
        }
        context.setLineWidth(13.5)
        context.setLineCap(.round)
        context.move(to: CGPoint(x: 58, y: 17))
        context.addCurve(to: CGPoint(x: 58, y: 83), control1: CGPoint(x: 80, y: 34),
                         control2: CGPoint(x: 80, y: 66))
        context.strokePath()
        context.restoreGState()
    }

    static func draw(in context: CGContext, size: CGFloat, inset: CGFloat = 0, darkIcon: Bool = false) {
        let bounds = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
        let radius = bounds.width * 0.24
        let yellow = CGColor(srgbRed: 1, green: 0.802, blue: 0.185, alpha: 1)
        let ink = CGColor(srgbRed: 0.105, green: 0.094, blue: 0.066, alpha: 1)
        context.addPath(CGPath(roundedRect: bounds, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.setFillColor(darkIcon ? CGColor(srgbRed: 0.098, green: 0.098, blue: 0.098, alpha: 1) : yellow)
        context.fillPath()
        smile(context, in: bounds.insetBy(dx: bounds.width * 0.057, dy: bounds.width * 0.057),
              ink: darkIcon ? yellow : ink)
    }

    static func menuBarIcon(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            smile(context, in: rect, ink: CGColor(gray: 0, alpha: 1))
            return true
        }
        image.isTemplate = true
        return image
    }
}

/// Draw against the panel's current appearance, even if it changes while open.
final class PickerLogo: NSView {
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        Artwork.draw(in: context, size: bounds.width, darkIcon: dark)
    }
}
