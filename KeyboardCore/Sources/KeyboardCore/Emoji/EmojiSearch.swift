import Foundation

/// Finds emoji by their German and English names and keywords.
/// The terms are built by `scripts/build_emoji_keywords.py`, which describes the file's format.
///
/// The file stays in memory as the bytes it is (about 200 KB) and is scanned on every keystroke;
/// fifty thousand separate strings would take many times that in the extension.
public struct EmojiSearch: Sendable {
    private struct Entry: Sendable {
        let emoji: String
        /// Each starts and ends with a ";".
        let german: Range<Int>
        let english: Range<Int>
    }

    private let data: [UInt8]
    private let entries: [Entry]

    private static let separator = UInt8(ascii: ";"), space = UInt8(ascii: " ")

    /// Emoji that `catalogue` leaves out (the system can't draw them) are never found.
    public init(contents: String, catalogue: EmojiCatalogue) {
        let data = Array(contents.utf8)
        var entries: [Entry] = []
        var start = 0
        while start < data.count {
            let end = data[start...].firstIndex(of: UInt8(ascii: "\n")) ?? data.count
            let columns = data[start..<end].split(separator: UInt8(ascii: "\t"))
            if columns.count == 3 {
                let emoji = String(decoding: columns[0], as: UTF8.self)
                if catalogue.entry(for: emoji) != nil {
                    entries.append(Entry(emoji: emoji, german: columns[1].indices, english: columns[2].indices))
                }
            }
            start = end + 1
        }
        self.data = data
        self.entries = entries
    }

    /// The terms shipped with the keyboard.
    public static func bundled(catalogue: EmojiCatalogue) -> EmojiSearch {
        let contents = Bundle.module.url(forResource: "emoji_keywords", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        return EmojiSearch(contents: contents ?? "", catalogue: catalogue)
    }

    /// The words of `query` as the terms are spelled: lower case, without accents.
    static func words(in query: String) -> [String] {
        query.lowercased().replacingOccurrences(of: "ß", with: "ss")
            .folding(options: .diacriticInsensitive, locale: nil)
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// Emoji (without skin tones) that match every word of `query`, best first. Both languages
    /// are searched; matches in `language` come first.
    public func emoji(matching query: String, language: KeyboardLanguage, limit: Int) -> [String] {
        let words = Self.words(in: query)
        guard !words.isEmpty, limit > 0 else { return [] }
        let found = emoji(matching: words, language: language, limit: limit)
        guard found.isEmpty else { return found }
        // "laecheln": umlauts spelled out.
        let respelled = words.map { word in
            [("ae", "a"), ("oe", "o"), ("ue", "u")].reduce(word) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
        }
        return respelled == words ? [] : emoji(matching: respelled, language: language, limit: limit)
    }

    private func emoji(matching words: [String], language: KeyboardLanguage, limit: Int) -> [String] {
        let needles = words.map { Array($0.utf8) }
        var hits: [(score: Int, index: Int)] = []
        next: for (index, entry) in entries.enumerated() {
            let own = language == .english ? entry.english : entry.german
            let other = language == .english ? entry.german : entry.english
            var total = 0
            for needle in needles {
                let score = min(self.score(needle, in: own), self.score(needle, in: other) + 15)
                if score >= Self.noMatch { continue next }
                total += score
            }
            hits.append((total, index))
        }
        // Equally good: the order of the panel.
        hits.sort { $0.score != $1.score ? $0.score < $1.score : $0.index < $1.index }
        return hits.prefix(limit).map { entries[$0.index].emoji }
    }

    private static let noMatch = 1000

    /// How well `needle` matches the terms in `range`, lower is better: the name itself, a word of
    /// the name (the shorter the name, the better), a keyword, a word of one, the start of a word,
    /// and from three letters on any part of a word ("auto" in "rennauto").
    private func score(_ needle: [UInt8], in range: Range<Int>) -> Int {
        var best = Self.noMatch
        var isName = true
        var i = range.lowerBound + 1
        while i + needle.count < range.upperBound {
            let before = data[i - 1]
            if data[i] == Self.separator { isName = false }
            if data[i] == needle[0], matches(needle, at: i) {
                let after = data[i + needle.count]
                let startsWord = before == Self.separator || before == Self.space
                let endsWord = after == Self.separator || after == Self.space
                let score: Int
                if startsWord && endsWord {
                    let isTerm = before == Self.separator && after == Self.separator
                    if isName {
                        score = isTerm ? 0 : min(1 + countSpaces(from: range.lowerBound + 1), 9)
                    } else {
                        score = isTerm ? 10 : 20
                    }
                } else if startsWord {
                    // The less is missing the better: "feu" is rather "feuer" than "feuerwehrmann".
                    var end = i + needle.count
                    while data[end] != Self.separator, data[end] != Self.space { end += 1 }
                    score = (isName ? 25 : 30) + min(end - i - needle.count, 20)
                } else {
                    score = needle.count >= 3 ? 60 : Self.noMatch
                }
                best = min(best, score)
            }
            i += 1
        }
        return best
    }

    private func matches(_ needle: [UInt8], at position: Int) -> Bool {
        for k in needle.indices where data[position + k] != needle[k] { return false }
        return true
    }

    /// Spaces up to the end of the term that starts at `position`.
    private func countSpaces(from position: Int) -> Int {
        var count = 0, i = position
        while data[i] != Self.separator {
            if data[i] == Self.space { count += 1 }
            i += 1
        }
        return count
    }
}
