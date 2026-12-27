import Foundation

/// The only text retained while typing is the ASCII shortcut currently being completed.
struct Completion {
    enum Key { case character(Character), delete, up, down, accept, escape, other }
    enum Action: Equatable {
        case pass, show, hide, consume, openStickers
        case replace(String, Match)
    }

    private let catalog: Catalog
    private(set) var query: String?
    private(set) var results = [Match]()
    private(set) var selection = 0
    private var boundary = true
    static let pageSize = 5
    private(set) var start = 0
    var page: [Match] { Array(results.dropFirst(start).prefix(Self.pageSize)) }

    init(_ db: Catalog) { catalog = db }

    mutating func reset(atBoundary: Bool = true) {
        boundary = atBoundary
        query = nil
        results.removeAll(keepingCapacity: true)
        selection = 0
        start = 0
    }

    mutating func choose(_ index: Int) -> Action {
        guard let query, results.indices.contains(index) else { return .pass }
        let action = Action.replace(":" + query, results[index])
        reset()
        return action
    }

    mutating func process(_ key: Key) -> Action {
        guard var text = query else {
            if case .character(let ch) = key {
                if ch == ":" && boundary { query = "" }
                boundary = ch.isWhitespace || "([{\"'".contains(ch)
            } else {
                boundary = true
            }
            return .pass
        }
        switch key {
        case .character(" ") where text == "s":
            reset()
            return .openStickers
        case .character(":"):
            if results.indices.contains(selection), catalog.isExact(text, match: results[selection]) {
                return choose(selection)
            }
            reset(atBoundary: false)
            return .hide
        case .character(let ch):
            guard ch.isASCII, ch.isLetter || ch.isNumber || "_-+".contains(ch), text.count < 96 else {
                reset(atBoundary: ch.isWhitespace)
                return .hide
            }
            text.append(ch)
        case .delete:
            if text.isEmpty { reset(); return .hide }
            text.removeLast()
        case .up, .down:
            guard !results.isEmpty else { reset(); return .hide }
            let step: Int
            if case .up = key { step = -1 } else { step = 1 }
            selection = (selection + step + results.count) % results.count
            if selection < start { start = selection }
            if selection >= start + Self.pageSize { start = selection - Self.pageSize + 1 }
            return .consume
        case .accept:
            guard !results.isEmpty else { reset(); return .hide }
            return choose(selection)
        case .escape:
            let visible = !results.isEmpty
            reset()
            return visible ? .consume : .hide
        case .other:
            reset()
            return .hide
        }
        query = text
        selection = 0
        start = 0
        results = text.isEmpty ? [] : catalog.search(text)
        return results.isEmpty ? .hide : .show
    }
}
