import Foundation

/// What the first category of the emoji panel shows.
public enum EmojiFavourites: String, CaseIterable, Sendable, Identifiable {
    case mostUsed, lastUsed
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .mostUsed: return "Häufig benutzt"
        case .lastUsed: return "Zuletzt benutzt"
        }
    }
}

/// Which emoji were picked lately, and how often. Old habits fade: once enough was picked every
/// count is halved, so what was popular last year gives way to what is now.
public struct EmojiUsage: Codable, Equatable, Sendable {
    /// Latest first.
    private(set) var recent: [String]
    private(set) var counts: [String: Double]

    static let maxRecent = 60
    static let maxTotal: Double = 400

    /// `recent`: what an earlier version kept, latest first.
    public init(recent: [String] = []) {
        var seen = Set<String>()
        self.recent = Array(recent.filter { seen.insert($0).inserted }.prefix(Self.maxRecent))
        counts = Dictionary(uniqueKeysWithValues: self.recent.map { ($0, 1) })
    }

    public mutating func record(_ emoji: String) {
        recent.removeAll { $0 == emoji }
        recent.insert(emoji, at: 0)
        recent = Array(recent.prefix(Self.maxRecent))
        counts[emoji, default: 0] += 1
        if counts.values.reduce(0, +) > Self.maxTotal {
            counts = counts.mapValues { $0 / 2 }.filter { $0.value >= 0.5 }
        }
    }

    public func list(_ kind: EmojiFavourites, limit: Int) -> [String] {
        switch kind {
        case .lastUsed: return Array(recent.prefix(limit))
        case .mostUsed:
            let age = Dictionary(uniqueKeysWithValues: recent.enumerated().map { ($1, $0) })
            // Equally often: the later one first.
            return Array(counts.sorted { a, b in
                if a.value != b.value { return a.value > b.value }
                let ageA = age[a.key] ?? Int.max, ageB = age[b.key] ?? Int.max
                return ageA == ageB ? a.key < b.key : ageA < ageB
            }.map { $0.key }.prefix(limit))
        }
    }
}
