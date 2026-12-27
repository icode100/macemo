import Foundation

@main struct ReleaseTests {
    static func main() async throws {
        func reject(_ action: () throws -> Void) {
            do { try action(); preconditionFailure("Unexpected acceptance") } catch {}
        }
        let manager = FileManager.default
        let output = URL(fileURLWithPath: ".build").absoluteURL
        let root = output.appendingPathComponent("release-test-" + UUID().uuidString)
        try manager.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: root) }
        let key = URL(fileURLWithPath: "Resources/Macemo-release.pub")
        let pinned = try Data(contentsOf: key)
        precondition(ReleaseVerifier.digest(pinned) == "b27b4e89c9201122806daf5d445cc6408993f429cfbf7ecc3d3fb667192e83d9")
        precondition(AppVersion("2.0")! > AppVersion("1.99.1")! && AppVersion("2") == AppVersion("2.0.0"))
        for bad in ["", "bad", "1/../2", "1.0-rc", "1..0", "-1", "0.2.03", "1234567", "1.2.3.4"] {
            precondition(AppVersion(bad) == nil)
        }
        let release = Release(body: "  Test release\n", tag_name: "v2", draft: false, prerelease: false,
                              immutable: true, assets: [])
        precondition(release.notes == "Test release")
        reject { _ = try release.asset(signature: false) }
        for (tag, draft, beta, locked) in [("v2",true,false,true), ("v2",false,true,true),
                                          ("v2",false,false,false), ("v2/other",false,false,true)] {
            reject { _ = try Release(body: nil, tag_name: tag, draft: draft, prerelease: beta,
                                     immutable: locked, assets: []).version() }
        }

        // The v1 updater requires a newer version, a higher build and both matching assets.
        let metadata = try PropertyListSerialization.propertyList(
            from: Data(contentsOf: URL(fileURLWithPath: "Resources/Info.plist")), format: nil
        ) as! [String: Any]
        let version = metadata["CFBundleShortVersionString"] as! String
        let build = metadata["CFBundleVersion"] as! String
        let filename = "Macemo-v1.1.0-universal.dmg"
        let assets = [filename, filename + ".sig"].map {
            Release.Asset(name: $0, size: 100, digest: "sha256:" + String(repeating: "0", count: 64))
        }
        let candidate = Release(body: "Emoji-only picker", tag_name: "v1.1.0", draft: false,
                                prerelease: false, immutable: true, assets: assets)
        let target = try candidate.version()
        let imageAsset = try candidate.asset(signature: false)
        let signatureAsset = try candidate.asset(signature: true)
        precondition(target == AppVersion(version) && target > AppVersion("1")!)
        precondition(Int(build)! > 5 && metadata["CFBundleIdentifier"] as? String == "app.macemo.Macemo")
        precondition(imageAsset.name == filename && signatureAsset.name == filename + ".sig")

        // Exercise the atomic swap twice using two disposable fixture directories.
        let old = root.appendingPathComponent("Macemo.app")
        let stage = root.appendingPathComponent("stage")
        let new = stage.appendingPathComponent("Macemo.app")
        let marker = old.appendingPathComponent("original")
        try manager.createDirectory(at: old, withIntermediateDirectories: false)
        try manager.createDirectory(at: new, withIntermediateDirectories: true)
        try Data().write(to: marker)
        reject { try UpdateSwap.installation(old) }
        let action = UpdateSwap(installed: old, staged: new, stagingFolder: stage)
        try action.swap()
        precondition(!manager.fileExists(atPath: marker.path))
        try action.swap()
        precondition(manager.fileExists(atPath: marker.path))
        action.discardStage()
        print("Passed update policy, numerical versions, installation limits and atomic rollback")

        // Optional offline integration check using the three independently
        // obtained, public v0 fixtures. Never target an installed app.
        if CommandLine.arguments.contains("--public-v0-fixture") {
            let image = output.appendingPathComponent("check-v0/Macemo-v0-universal.dmg")
            let signature = image.appendingPathExtension("sig")
            try ReleaseVerifier.verify(image, signature: signature, key: key, workspace: root)
            let changed = root.appendingPathComponent("changed.dmg")
            var bytes = try Data(contentsOf: image)
            bytes[0] ^= 1
            try bytes.write(to: changed)
            reject { try ReleaseVerifier.verify(changed, signature: signature, key: key, workspace: root) }
            reject { try ReleaseVerifier.verify(image, signature: signature, key: changed, workspace: root) }
            let extracted = root.appendingPathComponent("extracted.app")
            try UpdateSwap.extract(image, destination: extracted)
            try ReleaseVerifier.validateApp(extracted, expected: AppVersion("0")!, after: 3)
            reject { try ReleaseVerifier.validateApp(extracted, expected: AppVersion("0")!, after: 4) }
            reject { try ReleaseVerifier.validateApp(extracted, expected: AppVersion("1")!, after: 3) }
            print("Verified published v0, tampering rejection, image extraction, identity and downgrade prevention")
        }
    }
}
