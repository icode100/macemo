import Foundation
import CryptoKit

enum UpdateError: LocalizedError {
    case release, download, verify, location, install
    var errorDescription: String? {
        switch self {
        case .release: return "The release is incomplete or uses an unsupported version."
        case .download: return "Couldn’t download the release from GitHub. Try again later."
        case .verify: return "Macemo couldn’t verify this release. The update was stopped."
        case .location: return "Run Macemo.app from a writable Applications folder. You can also update manually using the DMG."
        case .install: return "Macemo couldn’t complete the update. Check the Applications folder before trying again."
        }
    }
}

struct AppVersion: Comparable {
    let parts: [Int]
    init?(_ text: String) {
        let values = text.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(values.count) else { return nil }
        var result = [Int]()
        for value in values {
            guard value.count <= 6, let n = Int(value), n >= 0, String(n) == value else { return nil }
            result.append(n)
        }
        parts = result + Array(repeating: 0, count: 3-result.count)
    }
    static func < (a: AppVersion, b: AppVersion) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}

struct Release: Decodable {
    struct Asset: Decodable {
        let name: String
        let size: Int
        let digest: String?
    }
    let body: String?
    var notes: String { (body ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    let tag_name: String
    let draft: Bool
    let prerelease: Bool
    let immutable: Bool
    let assets: [Asset]

    var file: String { "Macemo-\(tag_name)-universal.dmg" }
    func version() throws -> AppVersion {
        guard !draft, !prerelease, immutable, tag_name.first == "v",
              let version = AppVersion(String(tag_name.dropFirst())) else { throw UpdateError.release }
        return version
    }

    func asset(signature: Bool) throws -> Asset {
        _ = try version()
        let name = file + (signature ? ".sig" : "")
        let matches = assets.filter { $0.name == name }
        guard matches.count == 1, let item = matches.first, item.size > 0,
              item.size <= (signature ? 4096 : 32*1024*1024),
              let digest = item.digest, digest.hasPrefix("sha256:"), digest.count == 71 else { throw UpdateError.release }
        return item
    }

    static func latest() async throws -> Release {
        let url = URL(string: "https://api.github.com/repos/icode100/macemo/releases/latest")!
        let data = try await GitHubDownload.fetch(url, limit: 512*1024)
        return try JSONDecoder().decode(Release.self, from: data)
    }

    // Never take an arbitrary URL, filename or command from the response.
    func download(signature: Bool) async throws -> Data {
        let item = try asset(signature: signature)
        guard let url = URL(string: "https://github.com/icode100/macemo/releases/download/\(tag_name)/\(item.name)")
        else { throw UpdateError.release }
        let data = try await GitHubDownload.fetch(url, limit: item.size)
        guard data.count == item.size, "sha256:" + ReleaseVerifier.digest(data) == item.digest
        else { throw UpdateError.verify }
        return data
    }
}

private final class GitHubDownload: NSObject, URLSessionTaskDelegate {
    private static func allowed(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443, let host = url.host else { return false }
        switch host {
        case "api.github.com": return url.path == "/repos/icode100/macemo/releases/latest"
        case "github.com": return url.path.hasPrefix("/icode100/macemo/releases/download/")
        case "release-assets.githubusercontent.com", "objects.githubusercontent.com": return true
        default: return false
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(Self.allowed(request.url) ? request : nil)
    }

    static func fetch(_ url: URL, limit: Int) async throws -> Data {
        guard allowed(url) else { throw UpdateError.download }
        let config = URLSessionConfiguration.ephemeral
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 120
        config.httpAdditionalHeaders = ["User-Agent": "Macemo-Updater"]
        let session = URLSession(configuration: config, delegate: GitHubDownload(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (body, response) = try await session.bytes(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, allowed(http.url),
              http.expectedContentLength <= limit else { throw UpdateError.download }
        var result = Data()
        for try await byte in body {
            guard result.count < limit else { throw UpdateError.download }
            result.append(byte)
        }
        return result
    }
}

enum ReleaseVerifier {
    static let fingerprint = "of8ZeNLdu7XSNIAkF0kCr7mrkqBohYVfWJxni89rMDY"
    static func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    static func run(_ tool: String, _ args: [String], input: URL? = nil) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = args
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let handle = try input.map { try FileHandle(forReadingFrom: $0) }
        defer { try? handle?.close() }
        process.standardInput = handle ?? FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationReason == .exit && process.terminationStatus == 0 else { throw UpdateError.verify }
    }

    static func verify(_ image: URL, signature: URL, key: URL, workspace: URL) throws {
        let fields = try String(contentsOf: key, encoding: .utf8).split(whereSeparator: \.isWhitespace)
        guard fields.count >= 2, fields[0] == "ssh-ed25519", let raw = Data(base64Encoded: String(fields[1])),
              Data(SHA256.hash(data: raw)).base64EncodedString().trimmingCharacters(in: CharacterSet(charactersIn: "=")) == fingerprint
        else { throw UpdateError.verify }
        let allowed = workspace.appendingPathComponent("signers-" + UUID().uuidString)
        try Data("macemo ssh-ed25519 \(raw.base64EncodedString())\n".utf8).write(to: allowed, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: allowed) }
        try run("/usr/bin/ssh-keygen", ["-Y", "verify", "-f", allowed.path, "-I", "macemo",
            "-n", "macemo-release", "-s", signature.path], input: image)
    }

    static func validateApp(_ app: URL, expected: AppVersion, after build: Int) throws {
        let fields = try metadata(app)
        guard let version = fields["CFBundleShortVersionString"].flatMap(AppVersion.init), version == expected,
              let number = fields["CFBundleVersion"].flatMap(Int.init), number > build,
              let minimum = fields["LSMinimumSystemVersion"].flatMap(AppVersion.init),
              ProcessInfo.processInfo.isOperatingSystemAtLeast(.init(majorVersion: minimum.parts[0],
                  minorVersion: minimum.parts[1], patchVersion: minimum.parts[2])),
              let architectures = Bundle(url: app)?.executableArchitectures,
              architectures.contains(NSNumber(value: CPU_TYPE_ARM64)),
              architectures.contains(NSNumber(value: CPU_TYPE_X86_64)) else { throw UpdateError.verify }
        try run("/usr/bin/codesign", ["--verify", "--strict", "--all-architectures", app.path])
    }

    static func metadata(_ app: URL) throws -> [String:String] {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        let data = try Data(contentsOf: plist)
        guard let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String:Any],
              info["CFBundleIdentifier"] as? String == "app.macemo.Macemo",
              info["CFBundleExecutable"] as? String == "Macemo" else { throw UpdateError.verify }
        return info.compactMapValues { $0 as? String }
    }
}

struct UpdateSwap {
    let installed: URL
    let staged: URL
    let stagingFolder: URL

    func swap() throws {
        // Both directories are on the same volume. The old app stays intact
        // in the private staging directory until Launch Services accepts the new app.
        guard renamex_np(installed.path, staged.path, UInt32(RENAME_SWAP)) == 0 else { throw UpdateError.install }
    }

    func discardStage() { try? FileManager.default.removeItem(at: stagingFolder) }

    static func installation(_ app: URL) throws {
        let manager = FileManager.default
        let parent = app.deletingLastPathComponent()
        let userApps = manager.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        guard app.lastPathComponent == "Macemo.app", ["/Applications", userApps.path].contains(parent.path),
              app.resolvingSymlinksInPath().path == app.path, manager.isWritableFile(atPath: parent.path),
              manager.isWritableFile(atPath: app.path) else { throw UpdateError.location }
    }

    static func prepare(_ release: Release, app: URL, key: URL, current: AppVersion, build: Int) async throws -> Self {
        try installation(app)
        let version = try release.version()
        guard current < version else { throw UpdateError.release }
        let manager = FileManager.default
        let work = manager.temporaryDirectory.appendingPathComponent("Macemo-update-" + UUID().uuidString)
        try manager.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: work) }
        let image = work.appendingPathComponent("update.dmg")
        let sig = work.appendingPathComponent("update.dmg.sig")
        try await release.download(signature: true).write(to: sig, options: .withoutOverwriting)
        try await release.download(signature: false).write(to: image, options: .withoutOverwriting)
        try ReleaseVerifier.verify(image, signature: sig, key: key, workspace: work)
        let folder = app.deletingLastPathComponent().appendingPathComponent(".macemo-" + UUID().uuidString)
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        } catch { throw UpdateError.location }
        let staged = folder.appendingPathComponent("Macemo.app")
        let transaction = Self(installed: app, staged: staged, stagingFolder: folder)
        do {
            try extract(image, destination: staged)
            try ReleaseVerifier.validateApp(staged, expected: version, after: build)
            return transaction
        } catch {
            transaction.discardStage()
            throw error
        }
    }

    // Mount only after verifying the signed bytes. Keep mounts separate from
    // recursive cleanup, including if the disk image service fails to detach.
    static func extract(_ image: URL, destination: URL) throws {
        let manager = FileManager.default
        let mount = manager.temporaryDirectory.appendingPathComponent("Macemo-mount-" + UUID().uuidString)
        try manager.createDirectory(at: mount, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { _ = rmdir(mount.path) }
        try ReleaseVerifier.run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-noautoopen",
                                                    "-mountpoint", mount.path, image.path])
        do {
            let source = mount.appendingPathComponent("Macemo.app")
            guard try source.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false
            else { throw UpdateError.verify }
            try manager.copyItem(at: source, to: destination)
        } catch {
            try? ReleaseVerifier.run("/usr/bin/hdiutil", ["detach", mount.path])
            throw error
        }
        try ReleaseVerifier.run("/usr/bin/hdiutil", ["detach", mount.path])
    }
}
