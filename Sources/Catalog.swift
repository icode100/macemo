import Foundation

struct Emoji {
    let glyph: String
    let category: Int
    let name: String
    let aliases: [String]
    let keywords: [String]
    let tones: [String: String]

    var code: String { aliases[0] }

    func rendered(_ tone: String) -> String {
        tones[tone] ?? glyph
    }
}

struct Match: Equatable {
    let id: Int
    var tone: String? = nil
}

final class Catalog {
    let items: [Emoji]
    private var reverse: [String: Match] = [:]
    private var shortcuts: [String: Int] = [:]
    private var custom: [String: Int] = [:]
    private var terms: [(word: String, id: Int, rank: Int)] = []
    private var common: [Int] = []
    private var frequent = Set<Int>()
    private var promoted: [String: Int] = [:]

    private static func glyphKey(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{fe0f}", with: "")
    }

    static func normalize(_ raw: String) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ":")))
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US"))
            .lowercased()
        if lower == "-1" || lower == "+1" || lower == "-" || lower == "+" { return lower }
        return lower.split { !$0.isLetter && !$0.isNumber }.joined(separator: "_")
    }

    init(url: URL) throws {
        let text = try String(contentsOf: url, encoding: .utf8)
        items = try text.split(separator: "\n").map { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count == 6, let category = Int(fields[1]), !fields[3].isEmpty else {
                throw CocoaError(.fileReadCorruptFile)
            }
            var tones = [String: String]()
            for pair in fields[5].split(separator: " ") {
                let parts = pair.split(separator: ":", maxSplits: 1)
                guard parts.count == 2 else { throw CocoaError(.fileReadCorruptFile) }
                tones[String(parts[0])] = String(parts[1])
            }
            return Emoji(glyph: String(fields[0]), category: category, name: String(fields[2]),
                         aliases: fields[3].split(separator: " ").map(String.init),
                         keywords: fields[4].split(separator: " ").map(String.init), tones: tones)
        }
        guard !items.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        for (id, item) in items.enumerated() {
            reverse[Self.glyphKey(item.glyph)] = Match(id: id, tone: "")
            for (tone, glyph) in item.tones {
                reverse[Self.glyphKey(glyph)] = Match(id: id, tone: tone)
            }
            var ranks: [String: Int] = [:]
            func index(_ word: String, _ rank: Int) {
                ranks[word] = min(ranks[word] ?? rank, rank)
            }
            for (position, word) in (item.aliases + item.keywords).enumerated() {
                let rank = position == 0 ? 0 : position < item.aliases.count ? 1 : 3
                index(word, rank)
                if rank < 3, shortcuts[word] == nil || rank == 0 { shortcuts[word] = id }
                if word.contains("_") {
                    index(word.replacingOccurrences(of: "_", with: ""), rank + 1)
                    for part in word.split(separator: "_") { index(String(part), 4) }
                }
            }
            for (word, rank) in ranks { terms.append((word, id, rank)) }
        }
        terms.sort { $0.word < $1.word }
        let favorites = "😂 ❤️ 👍 🙏 😍 🔥 🥹 🎉 😅 😭 😊 🫡 🤔 👀 🙌 🤣 🥺 ✨ 🫶 😎 💯 ✅ 🥳 😬 😄 💀 🤝 🫠 ☕ 🚀 👏 😴 🤩 🤗 😇 😌 😋 💪 💡 🇮🇳"
        common = favorites.split(separator: " ").compactMap { lookup(String($0))?.id }
        frequent = Set(common)
        let suggestions = [
            "love": "❤️", "happy": "😄", "sad": "😢", "crying": "😭", "lol": "😂", "haha": "😂",
            "laugh": "😂", "hug": "🤗", "thanks": "🙏", "thank_you": "🙏", "high_five": "🙏",
            "please": "🙏", "namaste": "🙏", "party": "🎉", "celebrate": "🎉", "salute": "🫡",
            "tick": "✅", "idea": "💡", "puppy_eyes": "🥺", "sigh": "😮‍💨", "cool": "😎",
            "coffee": "☕", "hot": "🔥", "mind_blown": "🤯", "awkward": "😅", "eyes": "👀"
        ]
        for (word, glyph) in suggestions { promoted[word] = lookup(glyph)?.id }
    }

    func lookup(_ glyph: String) -> Match? {
        reverse[Self.glyphKey(glyph)]
    }

    func setCustom(_ mappings: [String: String]) {
        custom = [:]
        for (word, glyph) in mappings where shortcuts[word] == nil {
            custom[word] = lookup(glyph)?.id
        }
    }

    func customCodes(_ id: Int) -> [String] {
        custom.compactMap { $0.value == id ? $0.key : nil }.sorted()
    }

    func browse(_ category: Int, recent: [String]) -> [Match] {
        if category >= 0 {
            return items.indices.compactMap { items[$0].category == category ? Match(id: $0) : nil }
        }
        var seen = Set<Int>()
        return (recent.compactMap { lookup($0)?.id } + common).compactMap {
            seen.insert($0).inserted ? Match(id: $0) : nil
        }
    }

    private func scores(_ query: String) -> [Int: Int] {
        // Only visit terms with this prefix. Smaller scores rank higher.
        var lo = 0, hi = terms.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if terms[mid].word < query { lo = mid + 1 } else { hi = mid }
        }
        var result: [Int: Int] = [:]
        for term in terms[lo...] {
            guard term.word.hasPrefix(query) else { break }
            let prefixCost = term.rank == 0 && frequent.contains(term.id) ? 2 : 6
            let score = term.rank + (term.word == query ? 0 : prefixCost)
            if score < result[term.id, default: 99] { result[term.id] = score }
        }
        for (word, id) in custom where word.hasPrefix(query) {
            result[id] = word == query ? -3 : min(5, result[id] ?? 99)
        }
        if let id = promoted[query] { result[id] = -1 }
        if let id = shortcuts[query] { result[id] = -2 }
        return result
    }

    func search(_ raw: String) -> [Match] {
        if let match = lookup(raw.trimmingCharacters(in: .whitespacesAndNewlines)) { return [match] }
        var query = Self.normalize(raw)
        guard !query.isEmpty, query.utf8.count <= 128 else { return [] }
        var tone: String?
        if let suffix = query.range(of: "_tone", options: .backwards) {
            let digits = String(query[suffix.upperBound...])
            if (1...2).contains(digits.count), digits.allSatisfy({ "12345".contains($0) }) {
                tone = digits
                query = String(query[..<suffix.lowerBound])
            }
        }
        var ranked = scores(query)
        let words = query.split(separator: "_")
        if words.count > 1 {
            var partial = scores(String(words[0]))
            for word in words.dropFirst() {
                if partial.isEmpty { break }
                let next = scores(String(word))
                partial = partial.compactMapValuesWithKey { id, score in next[id].map { score + $0 } }
            }
            for (id, score) in partial where ranked[id] == nil { ranked[id] = 12 + score }
        }
        return ranked.sorted { a, b in
            if a.value != b.value { return a.value < b.value }
            if frequent.contains(a.key) != frequent.contains(b.key) { return frequent.contains(a.key) }
            return a.key < b.key
        }.compactMap { id, _ in
            if let tone, items[id].tones[tone] == nil { return nil }
            return Match(id: id, tone: tone)
        }
    }

    func isExact(_ query: String, match: Match) -> Bool {
        let key = Self.normalize(query)
        let item = items[match.id]
        return custom[key] == match.id || item.aliases.contains(key) || item.keywords.contains(key)
            || promoted[key] == match.id || (match.tone.map { key == item.code + "_tone" + $0 } ?? false)
    }
}

private extension Dictionary {
    func compactMapValuesWithKey(_ transform: (Key, Value) -> Value?) -> Self {
        var result = Self()
        for (key, value) in self { result[key] = transform(key, value) }
        return result
    }
}
