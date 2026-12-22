import Foundation
import CoreGraphics

/// What happens when a key is activated.
public enum KeyAction: Hashable, Sendable {
    case character(String)
    case backspace
    case shift
    case space
    case newline
    case switchLayer(KeyboardLayer)
    case globe
    case emoji
    case dismiss
}

/// A keyboard "layer" is a full set of rows (letters, symbols, …).
public enum KeyboardLayer: String, Hashable, Sendable, CaseIterable {
    case letters
    case symbols       // 123
    case extraSymbols  // =\<
    /// Digits in a block with the operators beside them, opened from the symbol layers.
    case digits
    case numberPad
    case decimalPad
    case phonePad
}

public struct Key: Hashable, Identifiable, Sendable {
    public internal(set) var id: String
    public internal(set) var action: KeyAction
    /// Label shown on the cap. For letters this is the lowercase form.
    public internal(set) var label: String
    /// Long-press variants (the base character is inserted by the popup automatically).
    public internal(set) var alternates: [String]
    /// Width relative to a standard letter key.
    public internal(set) var width: CGFloat
    /// True for a-z / umlauts: participates in swipe decoding and shift.
    public internal(set) var isLetter: Bool
    /// Rendered with the darker "function key" style.
    public internal(set) var isFunction: Bool
    /// SF Symbol name for function keys.
    public internal(set) var symbolName: String?
    /// Fired by holding the key instead of showing `alternates` (e.g. emoji on the comma key).
    /// The tap action is not performed when the hold fires.
    public internal(set) var longPressAction: KeyAction?
    /// Letters: the symbol a hold offers besides `alternates`, shown small on the cap.
    public internal(set) var holdSymbol: String?
    /// Where `holdSymbol` goes among the alternates: behind ä/ö/ü/ß on German keys, else first.
    public internal(set) var holdSymbolIndex = 0
    /// Letters: the user's own list for a hold, instead of `alternates` and `holdSymbol`.
    var customHold: [String]?

    public init(id: String? = nil,
                action: KeyAction,
                label: String,
                alternates: [String] = [],
                width: CGFloat = 1,
                isLetter: Bool = false,
                isFunction: Bool = false,
                symbolName: String? = nil,
                longPressAction: KeyAction? = nil) {
        self.id = id ?? label
        self.action = action
        self.label = label
        self.alternates = alternates
        self.width = width
        self.isLetter = isLetter
        self.isFunction = isFunction
        self.symbolName = symbolName
        self.longPressAction = longPressAction
    }

    /// The single character this key types, if any (lowercase for letters).
    public var character: Character? {
        if case .character(let s) = action, s.count == 1 { return s.first }
        return nil
    }

    static func letter(_ c: String, hold symbol: String? = nil, at index: Int = 0, alternates: [String] = []) -> Key {
        var key = Key(action: .character(c), label: c, alternates: alternates, isLetter: true)
        key.holdSymbol = symbol
        key.holdSymbolIndex = index
        return key
    }

    /// What holding the key offers, the option selected first in front. The key's own character is
    /// not among it, a tap types that – except for a letter whose symbol is switched off
    /// (`symbols`), where only its accents are left.
    public func holdOptions(shifted: Bool = false, symbols: Bool = true) -> [String] {
        // "ß".uppercased() is "SS".
        func cased(_ s: String) -> String { shifted && isLetter ? (s == "ß" ? "ẞ" : s.uppercased()) : s }
        guard isLetter, !symbols else { return hold.map(cased) }
        let accents = hold.filter { $0.first?.isLetter == true }
        return accents.isEmpty ? [] : ([label] + accents).map(cased)
    }

    /// Everything on a hold, the option selected first in front.
    public var hold: [String] {
        if let customHold { return customHold }
        var options = alternates
        if let holdSymbol { options.insert(holdSymbol, at: min(holdSymbolIndex, options.count)) }
        return options
    }

    /// The small symbol on the cap: the first on a hold, for letters the first that is not a
    /// letter itself – what stands behind ä/ö/ü/ß nothing else on the cap would tell.
    public var holdHint: String? { (isLetter ? hold.first { $0.first?.isLetter == false } : nil) ?? hold.first }

    /// `text` as it should look on a cap: some symbols would otherwise be drawn as emoji.
    public static func displayed(_ text: String) -> String {
        text.count == 1 && "♥♠♦♣★☆♪↑↓←→↔".contains(text) ? text + "\u{FE0E}" : text
    }

    /// `id` distinguishes keys that type the same character twice in one layout (the punctuation
    /// row and the bottom row both carry "."): ids must be unique, the views are keyed by them.
    static func symbol(_ c: String, id: String? = nil, alternates: [String] = [], width: CGFloat = 1) -> Key {
        Key(id: id, action: .character(c), label: c, alternates: alternates, width: width)
    }
}

public struct KeyRow: Hashable, Sendable {
    public var keys: [Key]
    /// Extra horizontal padding on each side, in units of a standard key width.
    public var leadingInset: CGFloat
    public var trailingInset: CGFloat
    /// Rows framed by function keys (shift/#+= … backspace): the row spans the full width and the
    /// leftover widens the two flanking keys, instead of centring the row and leaving margins at
    /// the edges or empty space next to those keys.
    public var stretchesFlankKeys: Bool
    /// Same rows with staggered keys: the flanking keys sit at the edges with their own width, and
    /// the leftover becomes a wider gap next to each. Wins over `stretchesFlankKeys`.
    public var spreadsFlankKeys: Bool
    /// Height relative to the other rows (the number row is lower).
    public var heightFactor: CGFloat = 1

    public init(_ keys: [Key], leadingInset: CGFloat = 0, trailingInset: CGFloat = 0, stretchesFlankKeys: Bool = false,
                spreadsFlankKeys: Bool = false) {
        self.keys = keys
        self.leadingInset = leadingInset
        self.trailingInset = trailingInset
        self.stretchesFlankKeys = stretchesFlankKeys
        self.spreadsFlankKeys = spreadsFlankKeys
    }
}

/// How the letter rows sit against each other. The order of the keys is the same in all of them.
public enum KeyArrangement: String, CaseIterable, Sendable, Identifiable {
    /// The rows form an even grid.
    case grid
    /// The rows are offset like on an ordinary keyboard (`StaggeredArrangement`).
    case staggered
    /// Hexagonal keys that interlock (`HoneycombArrangement`).
    case honeycomb

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .grid: return "Raster"
        case .staggered: return "Versetzt"
        case .honeycomb: return "Waben"
        }
    }
}

public struct KeyboardLayout: Hashable, Sendable {
    public let layer: KeyboardLayer
    public let rows: [KeyRow]
    /// Number of standard key widths that must fit in one row (sets the unit width).
    public let columns: CGFloat
    /// The keys are cells of a honeycomb: `KeyboardGeometry` interlocks the rows, and widths and
    /// insets count cells, without gaps between them.
    public let isHoneycomb: Bool

    public init(layer: KeyboardLayer, rows: [KeyRow], columns: CGFloat, isHoneycomb: Bool = false) {
        self.isHoneycomb = isHoneycomb
        self.layer = layer
        self.rows = rows
        self.columns = columns
    }

    public var allKeys: [Key] { rows.flatMap(\.keys) }
    public var letterKeys: [Key] { allKeys.filter(\.isLetter) }
}

/// Options that shape the bottom row.
public struct LayoutOptions: Hashable, Sendable {
    public var needsGlobeKey: Bool
    public var showsEmojiKey: Bool
    /// Adds "@" and "." to the bottom row (e-mail / URL fields).
    public var isEmailOrURL: Bool
    /// Adds a comma key left of the space bar (not in e-mail / URL fields, where "@" sits there).
    public var showsCommaKey: Bool
    /// Folds the emoji key into the comma key: a tap types ",", holding opens the emoji picker.
    /// Only applies while the comma key is shown; otherwise the separate emoji key is used.
    public var emojiOnCommaKey: Bool
    /// Picks the layout family (QWERTZ / QWERTY) and the space bar label.
    public var language: KeyboardLanguage
    /// Space bar shows the language's name instead of "space" (several languages enabled).
    public var showsLanguageName: Bool
    /// German letters layer with ü/ö/ä as keys of their own (eleven per row). Off, the German
    /// layout has ten keys per row like QWERTY and the umlauts sit on a hold of u/o/a.
    public var germanUmlautKeys: Bool
    /// Grid, staggered rows or honeycomb. The keys themselves stay the same.
    public var arrangement: KeyArrangement
    /// Adds a row 1 … 0 above the letters. The other layers have their digits anyway.
    public var numberRow: Bool
    /// Adds an emoji key between the comma (or "@") key and the space bar, whatever a hold on
    /// the comma key does. It replaces the emoji key next to the layer switch.
    public var emojiKeyAfterComma: Bool
    /// Staggered rows only: a narrower shift key, so that y sits right below s.
    public var compactShift: Bool
    /// The user's own places for symbols.
    public var symbols: SymbolConfiguration

    public init(needsGlobeKey: Bool = true, showsEmojiKey: Bool = true, isEmailOrURL: Bool = false,
                showsCommaKey: Bool = true, emojiOnCommaKey: Bool = true,
                language: KeyboardLanguage = .default, showsLanguageName: Bool = false,
                germanUmlautKeys: Bool = true, arrangement: KeyArrangement = .grid,
                numberRow: Bool = false, emojiKeyAfterComma: Bool = false,
                compactShift: Bool = false,
                symbols: SymbolConfiguration = SymbolConfiguration()) {
        self.needsGlobeKey = needsGlobeKey
        self.showsEmojiKey = showsEmojiKey
        self.isEmailOrURL = isEmailOrURL
        self.showsCommaKey = showsCommaKey
        self.emojiOnCommaKey = emojiOnCommaKey
        self.language = language
        self.showsLanguageName = showsLanguageName
        self.germanUmlautKeys = germanUmlautKeys
        self.arrangement = arrangement
        self.numberRow = numberRow
        self.emojiKeyAfterComma = emojiKeyAfterComma
        self.compactShift = compactShift
        self.symbols = symbols
    }
}
