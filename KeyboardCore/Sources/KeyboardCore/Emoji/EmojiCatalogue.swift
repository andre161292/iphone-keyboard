import Foundation

/// Every emoji the panel offers, in the categories of Apple's emoji keyboard, with skin tones.
/// Built from Unicode's list by `scripts/build_emoji.py`, which describes the file's format.
public struct EmojiCatalogue: Sendable {
    public struct Emoji: Hashable, Sendable {
        /// Without a skin tone (yellow).
        public let text: String
        /// Light to dark: none, five, or 25 for two people (rows: first person, columns: second).
        public let tones: [String]

        public init(text: String, tones: [String] = []) {
            self.text = text
            self.tones = tones
        }
    }

    public enum Category: String, CaseIterable, Sendable {
        case people, nature, food, activity, travel, objects, symbols, flags
    }

    public struct Section: Sendable {
        public let category: Category
        public let emoji: [Emoji]
    }

    public let categories: [Section]
    /// From an emoji of any skin tone to its entry.
    private let entries: [String: Emoji]
    /// Emoji joined from others ("❤️‍🔥"), in every skin tone, by their spelling without
    /// variation selectors: which parts carry one differs from the emoji on their own.
    private let joined: [String: String]

    /// `isSupported` is asked about emoji that are newer than the oldest system the app runs on:
    /// what it can't draw is left out, and appears by itself once the system can.
    public init(contents: String, isSupported: (String) -> Bool) {
        var lists: [Category: [Emoji]] = [:]
        var entries: [String: Emoji] = [:]
        var category: Category?
        for line in contents.split(separator: "\n") where line.first != ";" {
            if line.first == "=" { category = Category(rawValue: String(line.dropFirst())); continue }
            guard let category else { continue }
            let isNew = line.first == "~"
            let words = (isNew ? line.dropFirst() : line).split(separator: " ").map(String.init)
            guard let text = words.first, !isNew || isSupported(text) else { continue }
            let emoji = Emoji(text: text, tones: Array(words.dropFirst()))
            lists[category, default: []].append(emoji)
            for word in words { entries[word] = emoji }
        }
        categories = Category.allCases.compactMap { c in lists[c].map { Section(category: c, emoji: $0) } }
        self.entries = entries
        joined = Dictionary(entries.keys.filter { $0.unicodeScalars.contains(Self.joiner) }.map { (Self.plain($0), $0) },
                            uniquingKeysWith: { first, _ in first })
    }

    /// The list shipped with the keyboard.
    public static func bundled(isSupported: (String) -> Bool) -> EmojiCatalogue {
        let contents = Bundle.module.url(forResource: "emoji", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        return EmojiCatalogue(contents: contents ?? "", isSupported: isSupported)
    }

    public func entry(for text: String) -> Emoji? { entries[text] }

    // MARK: Combining

    private static let joiner: Unicode.Scalar = "\u{200D}"
    public static let maxParts = 6

    /// Without variation selectors, and on request without skin tones.
    private static func plain(_ text: String, tones: Bool = true) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars where scalar.value != 0xFE0F && (tones || !(0x1F3FB...0x1F3FF).contains(scalar.value)) { result.append(scalar) }
        return String(result)
    }

    /// The Unicode sequence that joins `parts`. `isKnown`: Unicode has an emoji for it. Up to three
    /// parts are tried in every order, because only one of them is the emoji ("❤️‍🔥", not "🔥‍❤️").
    public func combine(_ parts: [String]) -> (text: String, isKnown: Bool) {
        guard parts.count > 1 else { return (parts.first ?? "", false) }
        let glue = String(Character(Self.joiner))
        for order in parts.count <= 3 ? Self.orders(of: parts) : [parts] {
            if let known = joined[order.map { Self.plain($0) }.joined(separator: glue)] { return (known, true) }
        }
        return (parts.joined(separator: glue), false)
    }

    /// Every order of `items`, the given one first.
    private static func orders(of items: [String]) -> [[String]] {
        guard items.count > 1 else { return [items] }
        return items.indices.flatMap { i in
            var rest = items
            let first = rest.remove(at: i)
            return orders(of: rest).map { [first] + $0 }
        }
    }

    /// Emoji that `parts` are part of, whatever their skin tone: what can still come out of them.
    public func combinations(with parts: [String], limit: Int) -> [String] {
        guard !parts.isEmpty else { return [] }
        func pieces(_ text: String) -> [String] {
            Self.plain(text, tones: false).unicodeScalars.split(separator: Self.joiner).map { String(String.UnicodeScalarView($0)) }
        }
        let wanted = parts.flatMap(pieces)
        var result: [String] = []
        for section in categories {
            for emoji in section.emoji where emoji.text.unicodeScalars.contains(Self.joiner) {
                var left = pieces(emoji.text)
                let hasAll = wanted.allSatisfy { piece in
                    guard let i = left.firstIndex(of: piece) else { return false }
                    left.remove(at: i)
                    return true
                }
                if hasAll { result.append(emoji.text) }
                if result.count == limit { return result }
            }
        }
        return result
    }
}
