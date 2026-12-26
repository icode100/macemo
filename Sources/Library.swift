import Foundation

final class Library {
    let db: Catalog
    let defaults: UserDefaults
    var tone: String {
        didSet { defaults.set(tone, forKey: "tone") }
    }
    private(set) var recent: [String]
    private(set) var shortcuts: [String: String] {
        didSet {
            defaults.set(shortcuts, forKey: "shortcuts")
            db.setCustom(shortcuts)
        }
    }

    init(catalog: Catalog, defaults: UserDefaults = .standard) {
        db = catalog
        self.defaults = defaults
        tone = defaults.string(forKey: "tone") ?? ""
        recent = defaults.stringArray(forKey: "recent") ?? []
        shortcuts = defaults.dictionary(forKey: "shortcuts") as? [String: String] ?? [:]
        db.setCustom(shortcuts)
    }

    func glyph(_ match: Match) -> String {
        db.items[match.id].rendered(match.tone ?? tone)
    }

    func record(_ match: Match) {
        let base = db.items[match.id].glyph
        recent.removeAll { $0 == base }
        recent.insert(base, at: 0)
        recent = Array(recent.prefix(32))
        defaults.set(recent, forKey: "recent")
    }

    func clearRecent() {
        recent = []
        defaults.removeObject(forKey: "recent")
    }

    func updateShortcut(_ word: String, for match: Match?) {
        shortcuts[word] = match.map { db.items[$0.id].glyph }
    }
}
