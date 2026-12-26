import AppKit

@main struct MakeIcon {
    static func main() throws {
        try writeIconset("Macemo", dark: false)
        try writeIconset("MacemoDark", dark: true)
    }

    private static func writeIconset(_ name: String, dark: Bool) throws {
        let folder = URL(fileURLWithPath: ".build/\(name).iconset", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let px = points * scale
                let context = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                Artwork.draw(in: context, size: CGFloat(px), inset: (CGFloat(px) * 0.09766).rounded(), darkIcon: dark)
                let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
                let suffix = scale == 1 ? "" : "@2x"
                let file = folder.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
                try bitmap.representation(using: .png, properties: [:])!.write(to: file)
            }
        }
    }
}
