import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// Limit both compressed bytes and decoded work. Import uses fresh frames so
/// private comments, embedded profiles and other source metadata stay behind.
enum StickerMotion {
    static let maxFrames = 180
    static let maxSide = 480

    static func isGIF(_ bytes: Data) -> Bool {
        bytes.starts(with: "GIF89a".utf8) || bytes.starts(with: "GIF87a".utf8)
    }

    private final class Encoder {
        let data = NSMutableData()
        let target: CGImageDestination
        var size: CGSize?

        init(count: Int) throws {
            guard (1...maxFrames).contains(count),
                  let target = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, count, nil)
            else { throw StickerError.invalid }
            self.target = target
            CGImageDestinationSetProperties(target, [kCGImagePropertyGIFDictionary:
                [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        }

        func append(_ image: CGImage, delay: Double) throws {
            guard delay.isFinite, image.width > 0, image.height > 0,
                  image.width <= 4096, image.height <= 4096 else { throw StickerError.invalid }
            if size == nil {
                let scale = min(1, CGFloat(maxSide) / CGFloat(max(image.width, image.height)))
                size = CGSize(width: max(1, (CGFloat(image.width)*scale).rounded()),
                              height: max(1, (CGFloat(image.height)*scale).rounded()))
            }
            guard let size, let canvas = StickerInput.canvas(Int(size.width), Int(size.height)) else {
                throw StickerError.invalid
            }
            canvas.interpolationQuality = .high
            canvas.draw(image, in: CGRect(origin: .zero, size: size))
            guard let frame = canvas.makeImage() else { throw StickerError.invalid }
            let seconds = delay <= 0 ? 0.1 : min(10, max(0.02, delay))
            CGImageDestinationAddImage(target, frame,
                [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: seconds]] as CFDictionary)
            guard data.length <= StickerInput.byteLimit else { throw StickerError.invalid }
        }

        func finish() throws -> Data {
            guard CGImageDestinationFinalize(target), data.length <= StickerInput.byteLimit else {
                throw StickerError.invalid
            }
            return data as Data
        }
    }

    static func animation(_ source: CGImageSource, webP: Bool) throws -> Data {
        let count = CGImageSourceGetCount(source)
        let encoder = try Encoder(count: count)
        let container = webP ? kCGImagePropertyWebPDictionary : kCGImagePropertyGIFDictionary
        let rawTime = webP ? kCGImagePropertyWebPUnclampedDelayTime : kCGImagePropertyGIFUnclampedDelayTime
        let time = webP ? kCGImagePropertyWebPDelayTime : kCGImagePropertyGIFDelayTime
        var pixels = 0
        for i in 0..<count {
            try autoreleasepool {
                guard let info = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any],
                      let w = info[kCGImagePropertyPixelWidth] as? Int, (1...2048).contains(w),
                      let h = info[kCGImagePropertyPixelHeight] as? Int, (1...2048).contains(h)
                else { throw StickerError.invalid }
                pixels += w*h
                guard pixels <= 64_000_000,
                      let frame = CGImageSourceCreateImageAtIndex(source, i,
                        [kCGImageSourceShouldCache: false] as CFDictionary),
                      CGImageSourceGetStatusAtIndex(source, i) == .statusComplete
                else { throw StickerError.invalid }
                let timing = info[container] as? [CFString: Any]
                let delay = (timing?[rawTime] ?? timing?[time]) as? Double ?? 0.1
                try encoder.append(frame, delay: delay)
            }
        }
        return try encoder.finish()
    }

    // A short MP4 explicitly selected as a GIF. Never scan exports for videos.
    // Use only the validated bytes and disallow references outside the movie.
    static func movie(_ bytes: Data) async throws -> Data {
        guard bytes.count <= StickerInput.byteLimit, bytes.count >= 16,
              bytes[4..<8].elementsEqual("ftyp".utf8) else { throw StickerError.invalid }
        let manager = FileManager.default
        let folder = manager.temporaryDirectory.appendingPathComponent("Macemo-" + UUID().uuidString)
        try manager.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: folder) }
        let file = folder.appendingPathComponent("clip.mp4")
        try bytes.write(to: file, options: .withoutOverwriting)
        let asset = AVURLAsset(url: file, options: [
            AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
        ])
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0, duration <= 10,
              let track = try await asset.loadTracks(withMediaType: .video).first else { throw StickerError.invalid }
        let dimensions = try await track.load(.naturalSize)
        guard dimensions.width > 0, dimensions.height > 0,
              max(dimensions.width, dimensions.height) <= 1920,
              dimensions.width * dimensions.height <= 2_073_600 else { throw StickerError.invalid }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxSide, height: maxSide)
        generator.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 12)
        generator.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 24)
        let count = max(2, Int(ceil(duration*12)))
        let encoder = try Encoder(count: count)
        for i in 0..<count {
            let time = CMTime(seconds: duration * Double(i) / Double(count), preferredTimescale: 600)
            let frame = try await generator.image(at: time).image
            try autoreleasepool { try encoder.append(frame, delay: duration / Double(count)) }
        }
        return try encoder.finish()
    }
}
