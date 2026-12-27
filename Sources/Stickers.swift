import Foundation
import CryptoKit
import ImageIO
import SQLite3
import UniformTypeIdentifiers

struct Sticker {
    let id: String
    let name: String
    let pack: String
    let keywords: String
    let favorite: Bool
    let lastUsed: Double
    var isGIF: Bool { id.hasPrefix("gif-") }
    var builtIn: Bool { id.hasPrefix("art-") }

    enum Filter: Equatable { case all, favorites, recent, imported, gifs, pack(String) }

    static func search(_ items: [Sticker], _ query: String, in filter: Filter) -> [Sticker] {
        let terms = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let results = items.filter { item in
            switch filter {
            case .favorites where !item.favorite, .recent where item.lastUsed == 0,
                 .imported where item.builtIn, .gifs where !item.isGIF: return false
            case .pack(let pack) where pack != item.pack: return false
            default: break
            }
            guard !terms.isEmpty else { return true }
            let text = item.name + " " + item.pack + " " + item.keywords + (item.isGIF ? " gif" : "")
            return terms.allSatisfy { text.localizedStandardContains($0) }
        }
        return filter == .recent ? results.sorted { $0.lastUsed > $1.lastUsed } : results
    }
}

enum StickerError: Error { case invalid, storage, tooMany }

enum StickerInput {
    case file(URL), paste(Data)

    static let byteLimit = 8 * 1024 * 1024
    static let batchLimit = 256

    static func local(_ url: URL) -> Bool {
        url.isFileURL && (url.host ?? "").isEmpty && url.path.hasPrefix("/") &&
            !url.path.hasPrefix("/net/") && !url.path.hasPrefix("/Network/")
    }

    // Only enumerate the folder chosen in the WhatsApp importer. Never traverse a
    // directory supplied through a pasteboard or open a transcript, ZIP or link.
    static func mediaFiles(in folder: URL) throws -> [Self] {
        guard local(folder) else { throw StickerError.invalid }
        let info = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .volumeIsLocalKey])
        guard info.isDirectory == true, info.isSymbolicLink == false, info.volumeIsLocal == true,
              let entries = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [],
                options: [.skipsSubdirectoryDescendants, .skipsHiddenFiles, .skipsPackageDescendants])
        else { throw StickerError.invalid }
        var files = [Self]()
        for case let url as URL in entries where ["webp", "gif"].contains(url.pathExtension.lowercased()) {
            guard files.count < batchLimit else { throw StickerError.tooMany }
            files.append(.file(url))
        }
        return files
    }

    private func data() throws -> (Data, Set<String>) {
        let png = UTType.png.identifier, webp = UTType.webP.identifier
        switch self {
        case .paste(let bytes): return (bytes, [png, webp, UTType.gif.identifier, UTType.tiff.identifier])
        case .file(let url):
            let ext = url.pathExtension.lowercased()
            let formats = ["png": png, "webp": webp, "gif": UTType.gif.identifier, "mp4": UTType.mpeg4Movie.identifier]
            guard Self.local(url), let format = formats[ext],
                  try url.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal == true
            else { throw StickerError.invalid }
            let descriptor = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
            guard descriptor >= 0 else { throw StickerError.invalid }
            let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            defer { try? handle.close() }
            var info = stat()
            guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
                  info.st_size > 0, info.st_size <= Self.byteLimit,
                  let bytes = try handle.read(upToCount: Self.byteLimit + 1),
                  bytes.count == info.st_size else { throw StickerError.invalid }
            return (bytes, [format])
        }
    }

    static func thumbnail(_ bytes: Data, allowed: Set<String> = [UTType.png.identifier, UTType.gif.identifier],
                          size: Int) throws -> CGImage {
        guard !bytes.isEmpty, bytes.count <= byteLimit,
              let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let type = CGImageSourceGetType(source), allowed.contains(type as String),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, (1...4096).contains(width),
              let height = properties[kCGImagePropertyPixelHeight] as? Int, (1...4096).contains(height)
        else { throw StickerError.invalid }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(size, max(width, height))
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              image.width <= size, image.height <= size else { throw StickerError.invalid }
        return image
    }

    func prepared() async throws -> Data {
        if case .file(let url) = self, url.pathExtension.lowercased() == "mp4" {
            return try await StickerMotion.movie(data().0)
        }
        return try autoreleasepool { try normalized() }
    }

    func normalized() throws -> Data {
        let (bytes, allowed) = try data()
        guard bytes.count <= Self.byteLimit,
              let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let type = CGImageSourceGetType(source), allowed.contains(type as String)
        else { throw StickerError.invalid }
        let webP = type as String == UTType.webP.identifier
        if type as String == UTType.gif.identifier || (webP && CGImageSourceGetCount(source) > 1) {
            return try StickerMotion.animation(source, webP: webP)
        }
        let image = try Self.thumbnail(bytes, allowed: allowed, size: 1024)
        guard let context = Self.canvas(image.width, image.height) else { throw StickerError.invalid }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let result = context.makeImage() else { throw StickerError.invalid }
        return try Self.png(result)
    }

    static func canvas(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    static func png(_ image: CGImage) throws -> Data {
        let bytes = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
        else { throw StickerError.invalid }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw StickerError.invalid }
        return bytes as Data
    }
}

// Use system SQLite so imported pixels and their labels change atomically.
// Only metadata is read for search. Images are fetched on demand by ID.
final class StickerStore {
    static var directory: URL {
        URL.applicationSupportDirectory.appending(path: "app.macemo.Macemo/Stickers", directoryHint: .isDirectory)
    }
    private let folder: URL
    private var db: OpaquePointer?
    init(folder: URL = StickerStore.directory) { self.folder = folder }
    deinit { sqlite3_close(db) }

    private func openLibrary() throws {
        guard db == nil else { return }
        let manager = FileManager.default
        for url in [folder.deletingLastPathComponent(), folder] {
            try manager.createDirectory(at: url, withIntermediateDirectories: true,
                                        attributes: [.posixPermissions: 0o700])
            guard try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false
            else { throw StickerError.storage }
        }
        let path = folder.appendingPathComponent("Library.sqlite").path
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW
        guard sqlite3_open_v2(path, &db, flags, nil) == SQLITE_OK else {
            sqlite3_close(db)
            db = nil
            throw StickerError.storage
        }
        do {
            try run("PRAGMA trusted_schema = OFF")
            try run("PRAGMA secure_delete = ON")
            try run("""
                CREATE TABLE IF NOT EXISTS stickers (
                    id TEXT PRIMARY KEY, name TEXT NOT NULL, pack TEXT NOT NULL, keywords TEXT NOT NULL,
                    favorite INTEGER DEFAULT 0, used REAL DEFAULT 0, media BLOB)
                """)
            try run("BEGIN")
            for (id, title, terms) in StickerArt.catalog {
                try run("INSERT OR IGNORE INTO stickers(id,name,pack,keywords) VALUES(?,?,'Macemo',?)",
                        ["art-" + id, title, terms])
            }
            try run("COMMIT")
        } catch {
            sqlite3_close(db)
            db = nil
            throw error
        }
    }

    private func run(_ query: String, _ strings: [String] = [], media: Data? = nil,
                     row: ((OpaquePointer) -> Void)? = nil) throws {
        var statement: OpaquePointer?
        guard let db, sqlite3_prepare_v2(db, query, -1, &statement, nil) == SQLITE_OK, let statement
        else { throw StickerError.storage }
        defer { sqlite3_finalize(statement) }
        let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, value) in strings.enumerated() {
            guard sqlite3_bind_text(statement, Int32(i + 1), value, -1, copy) == SQLITE_OK
            else { throw StickerError.storage }
        }
        if let media {
            let status = media.withUnsafeBytes {
                sqlite3_bind_blob(statement, Int32(strings.count + 1), $0.baseAddress, Int32($0.count), copy)
            }
            guard status == SQLITE_OK else { throw StickerError.storage }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: row?(statement)
            case SQLITE_DONE: return
            default: throw StickerError.storage
            }
        }
    }

    func items() throws -> [Sticker] {
        try openLibrary()
        var result = [Sticker]()
        try run("""
            SELECT id,name,pack,keywords,favorite,used FROM stickers
            ORDER BY media IS NULL, CASE WHEN media IS NULL THEN rowid ELSE -rowid END
            """) { s in
            func text(_ i: Int32) -> String {
                sqlite3_column_text(s, i).map { String(cString: $0) } ?? ""
            }
            result.append(Sticker(id: text(0), name: text(1), pack: text(2), keywords: text(3),
                favorite: sqlite3_column_int(s, 4) != 0, lastUsed: sqlite3_column_double(s, 5)))
        }
        return result
    }

    func data(for item: Sticker) throws -> Data {
        if item.builtIn { return try StickerInput.png(StickerArt.draw(item.id, size: 512)) }
        var result: Data?
        try run("SELECT media FROM stickers WHERE id=? AND length(media) BETWEEN 1 AND 8388608", [item.id]) { s in
            if let data = sqlite3_column_blob(s, 0) {
                result = Data(bytes: data, count: Int(sqlite3_column_bytes(s, 0)))
            }
        }
        guard let result else { throw StickerError.storage }
        return result
    }

    static func validPack(_ text: String) -> Bool {
        (1...48).contains(text.count) && text.rangeOfCharacter(from: .controlCharacters) == nil
    }

    @discardableResult
    func add(_ normalized: Data, pack: String) throws -> Bool {
        try openLibrary()
        guard Self.validPack(pack), normalized.count <= StickerInput.byteLimit else { throw StickerError.invalid }
        let loop = StickerMotion.isGIF(normalized)
        let id = (loop ? "gif-" : "") + SHA256.hash(data: normalized).map { String(format: "%02x", $0) }.joined()
        try run("""
            INSERT OR IGNORE INTO stickers(id,pack,name,keywords,media)
            VALUES(?,?, ? || (SELECT coalesce(max(rowid),0)+1 FROM stickers), '', ?)
            """, [id, pack, loop ? "GIF " : "Sticker "], media: normalized)
        return sqlite3_changes(db) == 1
    }

    func edit(_ item: Sticker, name: String, pack: String, keywords: String) throws {
        let values = [name, pack, keywords].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard (1...64).contains(values[0].count), Self.validPack(values[1]), values[2].count <= 256,
              values.allSatisfy({ $0.rangeOfCharacter(from: .controlCharacters) == nil })
        else { throw StickerError.invalid }
        try run("UPDATE stickers SET name=?,pack=?,keywords=? WHERE id=?", values + [item.id])
    }

    func toggleFavorite(_ item: Sticker) throws {
        try run("UPDATE stickers SET favorite=1-favorite WHERE id=?", [item.id])
    }

    func record(_ item: Sticker) throws {
        try run("UPDATE stickers SET used=? WHERE id=?", [String(Date.timeIntervalSinceReferenceDate), item.id])
        try run("UPDATE stickers SET used=0 WHERE id IN (SELECT id FROM stickers WHERE used>0 ORDER BY used DESC LIMIT -1 OFFSET 32)")
    }

    func clearRecent() throws { try run("UPDATE stickers SET used=0") }

    func remove(_ item: Sticker) throws {
        guard !item.builtIn else { throw StickerError.invalid }
        try run("DELETE FROM stickers WHERE id=? AND media IS NOT NULL", [item.id])
    }
}
