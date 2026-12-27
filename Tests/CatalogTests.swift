import Foundation

@main struct CatalogTests {
    static func main() throws {
        let db = try Catalog(url: URL(fileURLWithPath: "Resources/Emoji.tsv"))
        precondition(db.items.count == 1923)
        var count = 0
        var mappings = 0
        for (id, item) in db.items.enumerated() {
            precondition(db.search(item.code).first?.id == id, item.code)
            precondition(db.lookup(item.glyph)?.id == id)
            for term in item.aliases + item.keywords {
                precondition(db.search(term).contains { $0.id == id }, "Missing " + term + " → " + item.glyph)
                mappings += 1
            }
            for (tone, glyph) in item.tones {
                precondition(db.lookup(glyph) == Match(id: id, tone: tone), item.code)
                precondition(db.search(item.code + "_tone" + tone).first == Match(id: id, tone: tone), item.code)
            }
            count += 1 + item.tones.count
        }
        precondition(count == 3953)
        let examples = [
            ":smile:": "😄", "heart": "❤️", ":fire": "🔥", "ThumbsUp": "👍", "+1": "👍",
            "-1": "👎", "rocket": "🚀", "namaste": "🙏", "puppy eyes": "🥺", "india": "🇮🇳",
            "flag-in": "🇮🇳", "thank you": "🙏", "love": "❤️", "lol": "😂", "100": "💯",
            "heart eyes": "😍", "salute": "🫡", "red heart": "❤️", "happy": "😄",
            "facepalm": "🤦", "💖": "💖", "❤": "❤️", "chai": "☕", "handshake_tone15": "🫱🏻‍🫲🏿",
            "thumbsup_tone3": "👍🏽", "😮‍💨": "😮‍💨", "🫡": "🫡", "👍🏿": "👍🏿"
        ]
        for (query, expected) in examples {
            let found = db.search(query).first.map { db.items[$0.id].rendered($0.tone ?? "") }
            precondition(found == expected, "Query \(query) got \(found ?? "nothing"), expected \(expected)")
        }
        precondition(db.search("     ").isEmpty && db.search("zzzzzxx").isEmpty)
        precondition(db.browse(-1, recent: []).count == 40)
        precondition(db.browse(-1, recent: ["🥳","🥳"]).count == 40)
        db.setCustom(["woohoo": "🚀", "fire": "🎉"])
        precondition(db.search("woohoo").first?.id == db.lookup("🚀")?.id)
        precondition(db.search("fire").first?.id == db.lookup("🔥")?.id)
        var state = Completion(db)
        func type(_ text: String) {
            for ch in text { _ = state.process(.character(ch)) }
        }
        func verify(_ code: String, _ glyph: String, _ key: Completion.Key = .accept) {
            type(":" + code)
            let action = state.process(key)
            guard case .replace(let original, let match) = action else {
                preconditionFailure("No completion for " + code)
            }
            precondition(original == ":" + code && db.items[match.id].glyph == glyph)
            precondition(state.query == nil && state.results.isEmpty)
        }
        verify("smile", "😄", .character(":"))
        verify("woohoo", "🚀")
        verify("puppy_eyes", "🥺")
        verify("namaste", "🙏", .character(":"))
        verify("+1", "👍", .character(":"))
        verify("SMILE", "😄")
        type("12:30 https://site.test foo:bar abc::def")
        precondition(state.query == nil)
        type(" :firx")
        precondition(state.results.isEmpty)
        precondition(state.process(.delete) == .show)
        precondition(state.results.first?.id == db.lookup("🔥")?.id)
        precondition(state.process(.escape) == .consume && state.query == nil)
        type(":sm")
        let countBefore = state.results.count
        precondition(countBefore > Completion.pageSize && state.page.count == Completion.pageSize)
        precondition(state.process(.up) == .consume && state.selection == countBefore - 1)
        precondition(state.start == countBefore - Completion.pageSize)
        precondition(state.process(.down) == .consume && state.selection == 0 && state.start == 0)
        precondition(state.process(.character(" ")) == .hide && state.query == nil)
        type(":zzzzz")
        precondition(state.process(.accept) == .hide && state.query == nil)
        type(":")
        precondition(state.process(.delete) == .hide && state.query == nil)
        type(":smil")
        precondition(state.process(.character(":")) == .hide && state.query == nil)
        type(" :heart")
        state.reset()
        precondition(state.process(.accept) == .pass)
        type(":s")
        // A space dismisses the suggestions and passes through to the editor.
        precondition(state.process(.character(" ")) == .hide && state.query == nil && state.results.isEmpty)
        type("abc:s")
        precondition(state.process(.character(" ")) == .pass)
        type(":s")
        state.reset()
        precondition(state.process(.character(" ")) == .pass)
        verify("smile", "😄")
        print("Passed shortcut editing, navigation, dismissal and acceptance tests")
        print("Passed \(db.items.count) primary shortcuts, \(mappings) mappings, \(count) glyphs and \(examples.count) example queries")
    }
}
