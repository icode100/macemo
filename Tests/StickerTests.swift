import Foundation
import ImageIO
import UniformTypeIdentifiers

@main struct StickerTests {
    static func main() throws {
        let manager = FileManager.default
        let root = URL(fileURLWithPath: ".build").appendingPathComponent("sticker-tests-" + UUID().uuidString)
        try manager.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: root) }
        func reject(_ body: () throws -> Void) {
            do { try body(); preconditionFailure("Expected invalid input to be rejected") } catch { }
        }

        let folder = root.appendingPathComponent("Stickers")
        let store = StickerStore(folder: folder)
        let art = try store.items()
        precondition(art.count == 12 && art.allSatisfy(\.builtIn))
        let cat = Sticker.search(art, "cat LOVE", in: .all)
        precondition(cat.count == 1 && cat.first?.name == "Smitten kitten")
        precondition(Sticker.search(art, "laugh", in: .all).count == 1)
        precondition(Sticker.search(art, "angry", in: .all).count == 1)
        var unique = Set<Data>()
        for item in art {
            let data = try store.data(for: item)
            let image = try StickerInput.thumbnail(data, size: 512)
            precondition(image.width == 512 && image.height == 512)
            precondition(image.alphaInfo != .none)
            unique.insert(data)
        }
        precondition(unique.count == 12)
        reject { try store.remove(art[0]) }

        // Two synthetic 2x2 color swatches, exported as lossless WebP.
        let webp = Data(base64Encoded: "UklGRjgAAABXRUJQVlA4TCwAAAAvAUAAAB9AkG0b2nbTE2Tbhrad9ATZtqFtR/38x//bbLMNyAYoU4VZRP9jBw==")!
        let animated = Data(base64Encoded: "UklGRqIAAABXRUJQVlA4WAoAAAACAAAAAQAAAQAAQU5JTQYAAAD/////AABBTk1GRAAAAAAAAAAAAAEAAAEAAMgAAABWUDhMLAAAAC8BQAAAH0CQbRvadtMTZNuGtp30BNm2oW1H/fzH/9tssw3IBihThVlE/2MHQU5NRioAAAAAAAAAAAABAAABAADIAAAAVlA4TBEAAAAvAUAAAAdQvepVr/+BiOh/AAA=")!
        let chat = root.appendingPathComponent("Export")
        let nested = chat.appendingPathComponent("other")
        try manager.createDirectory(at: nested, withIntermediateDirectories: true)
        let file = chat.appendingPathComponent("STK-TEST-001.WEBP")
        try webp.write(to: file)
        try animated.write(to: nested.appendingPathComponent("skip.webp"))
        try Data("unrelated fixture".utf8).write(to: chat.appendingPathComponent("_chat.txt"))
        try store.data(for: art[0]).write(to: chat.appendingPathComponent("photo.png"))
        let files = try StickerInput.mediaFiles(in: chat)
        precondition(files.count == 1)
        let png = try files[0].normalized()
        let firstFrame = try StickerInput.paste(animated).normalized()
        let frame = try StickerInput.thumbnail(firstFrame, size: 512)
        precondition(frame.width == 2 && frame.height == 2 && StickerMotion.isGIF(firstFrame))
        let animation = CGImageSourceCreateWithData(firstFrame as CFData, nil)!
        precondition(CGImageSourceGetCount(animation) == 2)
        let exported = try StickerInput.paste(firstFrame).normalized()
        let exportedSource = CGImageSourceCreateWithData(exported as CFData, nil)!
        precondition(StickerMotion.isGIF(exported) && CGImageSourceGetCount(exportedSource) == 2)
        try store.add(exported, pack: "WhatsApp")
        let loops = try Sticker.search(store.items(), "gif", in: .gifs)
        precondition(loops.count == 1)
        try store.remove(loops[0])
        let added = try store.add(png, pack: "WhatsApp")
        let again = try store.add(png, pack: "My stickers")
        precondition(added && !again)
        let imported = try store.items()[0]
        precondition(!imported.builtIn && imported.pack == "WhatsApp" && !imported.name.contains("STK-TEST"))
        try store.edit(imported, name: "That’s nice", pack: "Friends", keywords: "lovely, vada pav")
        try store.toggleFavorite(imported)
        try store.record(imported)
        let restored = try StickerStore(folder: folder).items()
        let bytes = try store.data(for: restored[0])
        precondition(bytes == png)
        for filter in [Sticker.Filter.all, .recent, .imported, .favorites, .pack("Friends")] {
            precondition(Sticker.search(restored, "VADA nice", in: filter).map(\.id) == [imported.id])
        }
        reject { try store.edit(imported, name: " ", pack: "Test", keywords: "") }
        reject { try store.edit(imported, name: "OK", pack: "Test", keywords: String(repeating: "a", count: 257)) }
        try store.clearRecent()
        let cleared = try store.items()
        precondition(Sticker.search(cleared, "", in: .recent).isEmpty)
        try store.remove(imported)
        precondition(StickerStore.validPack("Friends") && !StickerStore.validPack("bad\nname"))
        reject { _ = try store.add(png, pack: "") }
        let remaining = try store.items()
        precondition(remaining.count == art.count && manager.fileExists(atPath: file.path))
        reject { _ = try store.data(for: imported) }

        for i in 1...StickerInput.batchLimit {
            try webp.write(to: chat.appendingPathComponent("test-\(i).webp"))
        }
        reject { _ = try StickerInput.mediaFiles(in: chat) }
        let link = root.appendingPathComponent("link.webp")
        try manager.createSymbolicLink(at: link, withDestinationURL: file)
        reject { _ = try StickerInput.file(link).normalized() }
        let wrong = root.appendingPathComponent("wrong.webp")
        try png.write(to: wrong)
        reject { _ = try StickerInput.file(wrong).normalized() }
        reject { _ = try StickerInput.paste(Data("invalid".utf8)).normalized() }
        reject { _ = try StickerInput.paste(Data(count: StickerInput.byteLimit+1)).normalized() }
        reject { _ = try StickerInput.file(URL(string: "https://example.invalid/test.webp")!).normalized() }
        reject { _ = try StickerInput.file(URL(string: "file://example.invalid/test.webp")!).normalized() }
        let wide = try StickerInput.png(StickerInput.canvas(4097, 1)!.makeImage()!)
        reject { _ = try StickerInput.paste(wide).normalized() }
        let large = try StickerInput.png(StickerInput.canvas(1800, 900)!.makeImage()!)
        let small = try StickerInput.thumbnail(StickerInput.paste(large).normalized(), size: 4096)
        precondition(small.width == 1024 && small.height == 512)
        let image = try StickerArt.draw(art[1].id, size: 160)
        let marker = "private-test-metadata"
        let buffer = NSMutableData()
        let dest = CGImageDestinationCreateWithData(buffer, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, [kCGImagePropertyPNGDictionary:
            [kCGImagePropertyPNGDescription: marker]] as CFDictionary)
        precondition(CGImageDestinationFinalize(dest))
        let original = buffer as Data
        let clean = try StickerInput.paste(original).normalized()
        precondition(original.range(of: Data(marker.utf8)) != nil && clean.range(of: Data(marker.utf8)) == nil)
        print("Passed sticker art, WhatsApp export folder, WebP, animation, storage, search, removal and image safety tests")
    }
}
