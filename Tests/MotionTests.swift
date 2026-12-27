import AVFoundation
import ImageIO

/// Generate a short silent clip from two solid colors in a disposable folder.
@main struct MotionTests {
    static func main() async throws {
        let file = URL(fileURLWithPath: ".build/test-" + UUID().uuidString + ".mp4").absoluteURL
        defer { try? FileManager.default.removeItem(at: file) }
        let writer = try AVAssetWriter(outputURL: file, fileType: .mp4)
        let track = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64
        ])
        let pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: track,
            sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
        writer.add(track)
        guard writer.startWriting() else { throw StickerError.invalid }
        writer.startSession(atSourceTime: .zero)
        guard let pool = pixels.pixelBufferPool else { throw StickerError.invalid }
        for i in 0..<6 {
            var sample: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &sample)
            guard let sample else { throw StickerError.invalid }
            CVPixelBufferLockBaseAddress(sample, [])
            let address = CVPixelBufferGetBaseAddress(sample)!.assumingMemoryBound(to: UInt32.self)
            address.initialize(repeating: i < 3 ? 0xffff0000 : 0xff0000ff,
                               count: CVPixelBufferGetBytesPerRow(sample)*64/4)
            CVPixelBufferUnlockBaseAddress(sample, [])
            let deadline = Date().addingTimeInterval(4)
            while !track.isReadyForMoreMediaData && Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
            guard pixels.append(sample, withPresentationTime: CMTime(value: Int64(i), timescale: 6))
            else { throw StickerError.invalid }
        }
        track.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw StickerError.invalid }
        let gif = try await StickerInput.file(file).prepared()
        let decoded = CGImageSourceCreateWithData(gif as CFData, nil)!
        precondition(StickerMotion.isGIF(gif) && CGImageSourceGetCount(decoded) > 2)
        let first = CGImageSourceCreateImageAtIndex(decoded, 0, nil)!
        let last = CGImageSourceCreateImageAtIndex(decoded, CGImageSourceGetCount(decoded)-1, nil)!
        let a = try StickerInput.png(first), b = try StickerInput.png(last)
        precondition(a != b)
        print("Passed local MP4 conversion to silent GIF with distinct frames")
    }
}
