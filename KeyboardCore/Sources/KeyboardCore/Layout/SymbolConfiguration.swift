import Foundation

/// Where the user wants the symbols: what holding a letter offers, and what the keys of the two
/// symbol layers type and offer. Only what differs from the built-in arrangement is kept, so a key
/// the user never touched follows later changes of that. One configuration per language.
public struct SymbolConfiguration: Codable, Hashable, Sendable {

    /// A key that can be changed. The bottom row, the digits above the letters and the digit
    /// block are not among them.
    public struct Slot: Hashable, Sendable {
        public enum Page: String, CaseIterable, Sendable {
            case letters
            /// The letters while the number row is on. The top ones need no digits then, and since any
            /// two letters can trade symbols, none can be shared with the other mode.
            case lettersBelowDigits
            case symbols
            case extraSymbols
        }

        public let page: Page
        /// `Key.id`, which stays the same when the key types something else.
        public let keyID: String

        public init(page: Page, keyID: String) {
            self.page = page
            self.keyID = keyID
        }

        /// The slot of a key in row `row` of a layout without the number row; nil if it is fixed.
        init?(key: Key, row: Int, layer: KeyboardLayer, numberRow: Bool) {
            guard row < 3, !key.isFunction, key.character != nil else { return nil }
            switch layer {
            case .letters where key.isLetter: page = numberRow ? .lettersBelowDigits : .letters
            case .symbols: page = .symbols
            case .extraSymbols: page = .extraSymbols
            default: return nil
            }
            keyID = key.id
        }

        var storageKey: String { page.rawValue + "/" + keyID }
    }

    struct Entry: Codable, Hashable, Sendable {
        /// What the key types (symbol layers only); nil = as built in.
        var character: String?
        /// What a hold offers, in order; nil = as built in.
        var hold: [String]?
        var isEmpty: Bool { character == nil && hold == nil }
    }

    /// More would not fit next to each other in the bubble.
    public static let maxHoldCount = 12

    private var entries: [String: Entry] = [:]

    public init() {}

    public var isEmpty: Bool { entries.isEmpty }

    subscript(slot: Slot) -> Entry {
        get { entries[slot.storageKey] ?? Entry() }
        set { entries[slot.storageKey] = newValue.isEmpty ? nil : newValue }
    }

    func applied(to layout: KeyboardLayout, numberRow: Bool) -> KeyboardLayout {
        guard !entries.isEmpty else { return layout }
        var rows = layout.rows
        for (r, row) in layout.rows.enumerated() {
            for (i, key) in row.keys.enumerated() {
                guard let slot = Slot(key: key, row: r, layer: layout.layer, numberRow: numberRow) else { continue }
                let entry = self[slot]
                if let hold = entry.hold {
                    if key.isLetter { rows[r].keys[i].customHold = hold } else { rows[r].keys[i].alternates = hold }
                }
                if let character = entry.character, !key.isLetter {
                    rows[r].keys[i].action = .character(character)
                    rows[r].keys[i].label = character
                }
            }
        }
        return KeyboardLayout(layer: layout.layer, rows: rows, columns: layout.columns, isHoneycomb: layout.isHoneycomb)
    }
}
