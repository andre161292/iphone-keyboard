import Foundation
import CoreGraphics

/// Picks the layout family for the language in `options`.
public enum KeyboardLayouts {
    public static func layout(for layer: KeyboardLayer, options: LayoutOptions = LayoutOptions()) -> KeyboardLayout {
        var result = familyLayout(for: layer, options: options)
        if options.numberRow, layer == .letters { result = replacingDigitHolds(in: result) }
        result = options.symbols.applied(to: result, numberRow: options.numberRow)
        switch options.arrangement {
        case .grid: break
        case .staggered: result = StaggeredArrangement.apply(to: result, compactShift: options.compactShift)
        case .honeycomb: return HoneycombArrangement.apply(to: result, numberRow: options.numberRow)
        }
        if options.numberRow, layer == .letters { result = addingNumberRow(to: result) }
        return result
    }

    /// The ten digits span the whole width, also above eleven columns.
    private static func addingNumberRow(to layout: KeyboardLayout) -> KeyboardLayout {
        let digits = LayoutParts.digitRow.map { $0.resized(layout.columns / CGFloat(LayoutParts.digitRow.count)) }
        var row = KeyRow(digits)
        row.heightFactor = LayoutParts.numberRowHeight
        return KeyboardLayout(layer: layout.layer, rows: [row] + layout.rows, columns: layout.columns)
    }

    /// With digits on keys of their own, a hold on the top letters offers further symbols instead.
    private static func replacingDigitHolds(in layout: KeyboardLayout) -> KeyboardLayout {
        var rows = layout.rows
        for (i, symbol) in zip(rows[0].keys.indices, ["%", "\\", "|", "=", "[", "]", "<", ">", "{", "}", "°"]) {
            rows[0].keys[i].holdSymbol = symbol
        }
        return KeyboardLayout(layer: layout.layer, rows: rows, columns: layout.columns)
    }

    private static func familyLayout(for layer: KeyboardLayer, options: LayoutOptions) -> KeyboardLayout {
        switch options.language {
        case .german: return GermanLayouts.layout(for: layer, options: options)
        case .english: return EnglishLayouts.layout(for: layer, options: options)
        }
    }

    public static func letters(options: LayoutOptions = LayoutOptions()) -> KeyboardLayout {
        layout(for: .letters, options: options)
    }
}

/// Keys and rows every layout family shares: the function keys, the symbol layers' digit and
/// punctuation rows, the numeric pads and the bottom row.
enum LayoutParts {
    static let shift = Key(id: "shift", action: .shift, label: "⇧", width: 1.5, isFunction: true, symbolName: "shift")
    static let backspace = Key(id: "backspace", action: .backspace, label: "⌫", width: 1.5, isFunction: true, symbolName: "delete.left")
    /// Shift and backspace for ten-column letter layers: a little narrower so that the row of seven
    /// letters leaves the wider gaps next to them that Apple's ten-column keyboards have.
    static let narrowFlankWidth: CGFloat = 1.25
    static let narrowShift = Key(id: "shift", action: .shift, label: "⇧", width: narrowFlankWidth, isFunction: true, symbolName: "shift")
    static let narrowBackspace = Key(id: "backspace", action: .backspace, label: "⌫", width: narrowFlankWidth, isFunction: true, symbolName: "delete.left")
    static let newline = Key(id: "return", action: .newline, label: "Return", width: 2.2, isFunction: true, symbolName: "return")
    static let globe = Key(id: "globe", action: .globe, label: "🌐", width: 1.25, isFunction: true, symbolName: "globe")
    static let emoji = Key(id: "emoji", action: .emoji, label: "☺", width: 1.25, isFunction: true, symbolName: "face.smiling")
    static let toSymbols = Key(id: "123", action: .switchLayer(.symbols), label: "123", width: 1.5, isFunction: true)
    static let toLetters = Key(id: "ABC", action: .switchLayer(.letters), label: "ABC", width: 1.5, isFunction: true)
    static let toExtra = Key(id: "#+=", action: .switchLayer(.extraSymbols), label: "=\\<", width: symbolFunctionWidth, isFunction: true)
    static let toSymbolsFromExtra = Key(id: "123b", action: .switchLayer(.symbols), label: "?123", width: symbolFunctionWidth, isFunction: true)
    static let toDigits = Key(id: "1234", action: .switchLayer(.digits), label: "1234", width: 1, isFunction: true)
    /// The number row is lower than the letters, which get the height it saves.
    static let numberRowHeight: CGFloat = 0.7
    /// The third row of the symbol layers: seven symbols framed by the layer switch and backspace,
    /// which take what is left of the width.
    static let symbolFunctionWidth: CGFloat = 1.25
    static let symbolBackspace = Key(id: "backspace", action: .backspace, label: "⌫", width: symbolFunctionWidth, isFunction: true, symbolName: "delete.left")
    /// The hold bubble has two rows (see `KeyGridView`): the first `periodLowerRowCount` symbols
    /// are the lower one, each row starting at the key.
    static let period = Key.symbol(".", alternates: ["?", ",", "!", "#", ")", "(", "/", ";",
                                                     "@", "'", ":", "-", "\"", "+", "%", "&"])
    static let periodLowerRowCount = 8
    static let comma = Key(id: "comma", action: .character(","), label: ",", alternates: [";", ":"], width: 1)
    /// Comma key that doubles as the emoji key: tap types ",", holding opens the emoji picker.
    /// Same id as `comma` so the key view (and UI tests) keep addressing it as the comma key.
    static let commaEmoji = Key(id: "comma", action: .character(","), label: ",", width: 1, longPressAction: .emoji)

    static let digitRow: [Key] = [
        .symbol("1", alternates: ["¹", "½", "⅓", "¼", "⅕", "⅙", "⅐", "⅛", "⅑", "⅒"]), .symbol("2", alternates: ["²", "⅔", "⅖"]),
        .symbol("3", alternates: ["³", "¾", "⅗", "⅜"]), .symbol("4", alternates: ["⁴", "⅘"]), .symbol("5", alternates: ["⁵", "⅚", "⅝"]),
        .symbol("6", alternates: ["⁶"]), .symbol("7", alternates: ["⁷", "⅞"]), .symbol("8", alternates: ["⁸"]),
        .symbol("9", alternates: ["⁹"]), .symbol("0", alternates: ["⁰", "ⁿ", "∅"]),
    ]

    // MARK: Symbol layers

    // The arrangement of these layers, of the digit block and of the symbols on a hold follows
    // Gboard's German and English keyboards.

    /// The two currencies a language swaps: its own is on the first layer.
    private static func currency(_ language: KeyboardLanguage) -> Key {
        language == .german ? .symbol("€", alternates: ["¢", "£", "$", "¥", "₱", "₹"]) : .symbol("$", alternates: ["¢", "£", "€", "¥", "₱", "₹"])
    }

    static func symbols(options: LayoutOptions) -> KeyboardLayout {
        let row3: [Key] = [
            .symbol("*", alternates: ["†", "‡", "★"]), .symbol("\"", alternates: ["„", "“", "”", "«", "»"]),
            .symbol("'", alternates: ["‚", "‘", "’", "‹", "›"]), .symbol(":"), .symbol(";"),
            .symbol("!", alternates: ["¡"]), .symbol("?", alternates: ["¿", "‽"]),
        ]
        let row2: [Key] = [
            .symbol("@"), .symbol("#", alternates: ["№"]), currency(options.language), .symbol("_"), .symbol("&"),
            .symbol("-", alternates: ["_", "–", "—", "·"]), .symbol("+", alternates: ["±"]),
            .symbol("(", alternates: ["<", "{", "["]), .symbol(")", alternates: [">", "}", "]"]), .symbol("/"),
        ]
        return symbolLayer(.symbols, options: options, rows: [digitRow, row2, [toExtra] + row3 + [symbolBackspace]],
                           beforeSpace: options.showsEmojiKey && options.emojiOnCommaKey ? commaEmoji : comma, afterSpace: symbolPeriod)
    }

    static func extraSymbols(options: LayoutOptions) -> KeyboardLayout {
        let currencies: [Key] = options.language == .german
            ? [.symbol("£"), .symbol("¥"), .symbol("$", alternates: ["¢", "£", "€", "¥", "₱", "₹"]), .symbol("¢")]
            : [.symbol("£"), .symbol("¢"), .symbol("€"), .symbol("¥")]
        let row3: [Key] = [
            .symbol("%", alternates: ["‰", "℅"]), .symbol("©"), .symbol("®"), .symbol("™"), .symbol("✓"), .symbol("["), .symbol("]"),
        ]
        let row1: [Key] = [
            .symbol("~"), .symbol("`"), .symbol("|"), .symbol("•", alternates: ["♪", "♥", "♠", "♦", "♣"]), .symbol("√"),
            .symbol("π", alternates: ["Π", "μ", "Ω"]), .symbol("÷"), .symbol("×"), .symbol("§", alternates: ["¶"]), .symbol("∆"),
        ]
        let row2: [Key] = [.symbol("^", alternates: ["↑", "↓", "←", "→"]), .symbol("°", alternates: ["′", "″"]),
                           .symbol("=", alternates: ["≠", "≈", "∞"]), .symbol("{", alternates: ["("]), .symbol("}", alternates: [")"]), .symbol("\\")]
        return symbolLayer(.extraSymbols, options: options, rows: [row1, currencies + row2, [toSymbolsFromExtra] + row3 + [symbolBackspace]],
                           beforeSpace: .symbol("<", alternates: ["≤", "‹", "«", "⟨"]), afterSpace: .symbol(">", alternates: ["≥", "›", "»", "⟩"]))
    }

    /// The period of the symbol layers; the one below the letters has the punctuation on a hold.
    static let symbolPeriod = Key.symbol(".", id: "sym.", alternates: ["…"])

    private static func symbolLayer(_ layer: KeyboardLayer, options: LayoutOptions, rows: [[Key]],
                                    beforeSpace: Key, afterSpace: Key) -> KeyboardLayout {
        var bottom = [toLetters]
        if options.needsGlobeKey { bottom.append(globe) }
        bottom += [beforeSpace, toDigits, space(options: options), afterSpace, newline]
        return KeyboardLayout(layer: layer, rows: [KeyRow(rows[0]), KeyRow(rows[1]), KeyRow(rows[2], stretchesFlankKeys: true), KeyRow(bottom)],
                              columns: 10)
    }

    /// Three columns of digits between a narrow column on either side. The bottom row keeps to the
    /// same columns: the small keys share the ones left and right of the 0.
    static func digitBlock(options: LayoutOptions) -> KeyboardLayout {
        let side: CGFloat = 0.8, digit: CGFloat = 4.4 / 3
        func row(_ first: String, _ digits: [String], _ last: Key) -> KeyRow {
            var keys = [Key.symbol(first, width: side)]
            for label in digits { keys.append(Key.symbol(label, width: digit)) }
            keys.append(last.resized(side))
            return KeyRow(keys)
        }
        var narrowSpace = space(options: options)
        narrowSpace.label = "␣"
        var left = [Key.symbol(",", id: "comma"), Key(id: "symbols", action: .switchLayer(.symbols), label: "!?#", isFunction: true)]
        if options.needsGlobeKey { left.append(globe) }
        let right = [Key.symbol("="), symbolPeriod]
        var bottom = [toLetters.resized(side)]
        for key in left { bottom.append(key.resized(digit / CGFloat(left.count))) }
        bottom.append(Key.symbol("0", width: digit))
        for key in right { bottom.append(key.resized(digit / CGFloat(right.count))) }
        bottom.append(newline.resized(side))
        return KeyboardLayout(layer: .digits, rows: [
            row("+", ["1", "2", "3"], .symbol("%")),
            row("-", ["4", "5", "6"], narrowSpace),
            row("*", ["7", "8", "9"], backspace),
            KeyRow(bottom),
        ], columns: side * 2 + digit * 3)
    }

    /// The space bar. Shows the language's name while several languages are enabled, so people
    /// see what they are typing in – like the system keyboard does.
    static func space(options: LayoutOptions) -> Key {
        let label = options.showsLanguageName ? options.language.title : options.language.spaceLabel
        return Key(id: "space", action: .space, label: label, width: 1)
    }

    // MARK: Numeric pads

    static func numberPad(kind: KeyboardLayer, needsGlobeKey: Bool, decimalSeparator: String) -> KeyboardLayout {
        func d(_ s: String) -> Key { Key(action: .character(s), label: s, width: 1) }
        var bottomLeft: Key
        switch kind {
        case .decimalPad: bottomLeft = Key(id: "decimal", action: .character(decimalSeparator), label: decimalSeparator, width: 1)
        case .phonePad: bottomLeft = Key(id: "plus", action: .character("+"), label: "+ * #", alternates: ["*", "#", ";", ","], width: 1)
        default: bottomLeft = needsGlobeKey
            ? Key(id: "globe", action: .globe, label: "🌐", width: 1, isFunction: true, symbolName: "globe")
            : Key(id: "pad-dismiss", action: .dismiss, label: "", width: 1, isFunction: true, symbolName: "keyboard.chevron.compact.down")
        }
        let rows = [
            KeyRow([d("1"), d("2"), d("3")]),
            KeyRow([d("4"), d("5"), d("6")]),
            KeyRow([d("7"), d("8"), d("9")]),
            KeyRow([bottomLeft, d("0"), Key(id: "backspace", action: .backspace, label: "⌫", width: 1, isFunction: true, symbolName: "delete.left")]),
        ]
        return KeyboardLayout(layer: kind, rows: rows, columns: 3)
    }

    // MARK: Bottom row

    static func bottomRow(options: LayoutOptions, layerSwitch: Key) -> KeyRow {
        var keys: [Key] = [layerSwitch]
        let showsComma = options.showsCommaKey && !options.isEmailOrURL
        // With the emoji key folded into the comma key there is no separate emoji key; without a
        // comma key (or in e-mail fields, where "@" replaces it) the separate key comes back.
        let emojiOnComma = options.showsEmojiKey && options.emojiOnCommaKey && showsComma
        if options.needsGlobeKey { keys.append(globe) }
        let emojiNextToSpace = options.showsEmojiKey && options.emojiKeyAfterComma
        if options.showsEmojiKey && !options.needsGlobeKey && !emojiOnComma && !emojiNextToSpace { keys.append(emoji) }
        if options.isEmailOrURL {
            keys.append(Key(id: "at", action: .character("@"), label: "@", width: 1))
        } else if showsComma {
            keys.append(emojiOnComma ? commaEmoji : comma)
        }
        if emojiNextToSpace { keys.append(emoji.resized(1)) }
        keys.append(space(options: options))
        if options.isEmailOrURL {
            let domains = options.language == .german ? ["de", "com", "net", "org", "eu"] : ["com", "net", "org", "edu", "co.uk"]
            keys.append(Key(id: "dot", action: .character("."), label: ".", alternates: domains, width: 1))
        } else {
            keys.append(period)
        }
        keys.append(newline)
        return KeyRow(keys)
    }
}

/// The German QWERTZ layout family, matching what German iPhone users expect
/// (ü/ö/ä as first-class keys, ß via long-press on s, y and z swapped vs. QWERTY).
/// With the umlaut keys switched off (`LayoutOptions.germanUmlautKeys`) the letters layer has
/// ten keys per row like QWERTY, y and z still swapped, and ü/ö/ä on a hold of u/o/a.
public enum GermanLayouts {

    // MARK: Letters

    /// The symbols on a hold are Gboard's; ä/ö/ü/ß come first where a letter has them.
    public static let letterRows: [[Key]] = [
        [
            .letter("q", hold: "1"), .letter("w", hold: "2"), .letter("e", hold: "3", alternates: ["é", "è", "ê", "ë", "ė"]),
            .letter("r", hold: "4"), .letter("t", hold: "5"), .letter("z", hold: "6"),
            .letter("u", hold: "7", at: 1, alternates: ["ü", "û", "ù", "ú", "ū"]), .letter("i", hold: "8"),
            .letter("o", hold: "9", at: 1, alternates: ["ö", "ô", "ò", "ó", "õ", "œ", "ø", "ō"]), .letter("p", hold: "0"), .letter("ü"),
        ],
        [
            .letter("a", hold: "@", at: 1, alternates: ["ä", "â", "à", "á", "æ", "ã", "å", "ā"]),
            .letter("s", hold: "#", at: 1, alternates: ["ß", "ś", "š"]),
            .letter("d", hold: "€"), .letter("f", hold: "_"), .letter("g", hold: "&"), .letter("h", hold: "-"),
            .letter("j", hold: "+"), .letter("k", hold: "("), .letter("l", hold: ")"), .letter("ö", hold: "/"), .letter("ä", hold: "~"),
        ],
        [
            .letter("y", hold: "*"), .letter("x", hold: "\""), .letter("c", hold: "'"), .letter("v", hold: ":"), .letter("b", hold: ";"),
            .letter("n", hold: "!", alternates: ["ñ", "ń"]), .letter("m", hold: "?"),
        ],
    ]

    /// `letterRows` without the umlaut keys: ü/ö/ä are on a hold of u/o/a.
    public static let compactLetterRows: [[Key]] = letterRows.map { row in
        row.filter { !["ü", "ö", "ä"].contains($0.label) }
    }

    // Shared keys, kept here under their long-standing names.
    public static let shift = LayoutParts.shift
    public static let backspace = LayoutParts.backspace
    public static let space = Key(id: "space", action: .space, label: KeyboardLanguage.german.spaceLabel, width: 1)
    public static let newline = LayoutParts.newline
    public static let globe = LayoutParts.globe
    public static let emoji = LayoutParts.emoji
    public static let toSymbols = LayoutParts.toSymbols
    public static let toLetters = LayoutParts.toLetters
    public static let toExtra = LayoutParts.toExtra
    public static let period = LayoutParts.period
    public static let periodLowerRowCount = LayoutParts.periodLowerRowCount
    public static let comma = LayoutParts.comma
    public static let commaEmoji = LayoutParts.commaEmoji

    /// The family knows its language: the bottom row is built for German whatever `options` say.
    private static func german(_ options: LayoutOptions) -> LayoutOptions {
        var o = options
        o.language = .german
        return o
    }

    /// Letters layer. Row 3 is centred with shift/backspace on the flanks like Apple's German keyboard.
    /// Without umlaut keys the rows are 10 / 9 / 7 letters wide, the home row inset by half a key.
    public static func letters(options: LayoutOptions = LayoutOptions()) -> KeyboardLayout {
        let bottom = LayoutParts.bottomRow(options: german(options), layerSwitch: toSymbols)
        guard options.germanUmlautKeys else {
            let rows = compactLetterRows
            let row3 = KeyRow([LayoutParts.narrowShift] + rows[2] + [LayoutParts.narrowBackspace], stretchesFlankKeys: true)
            return KeyboardLayout(
                layer: .letters,
                rows: [KeyRow(rows[0]), KeyRow(rows[1], leadingInset: 0.5, trailingInset: 0.5), row3, bottom],
                columns: 10
            )
        }
        let row3 = KeyRow([shift] + letterRows[2] + [backspace], stretchesFlankKeys: true)
        return KeyboardLayout(
            layer: .letters,
            rows: [KeyRow(letterRows[0]), KeyRow(letterRows[1]), row3, bottom],
            columns: 11
        )
    }

    // MARK: Symbols

    public static func symbols(options: LayoutOptions = LayoutOptions()) -> KeyboardLayout { LayoutParts.symbols(options: german(options)) }

    public static func extraSymbols(options: LayoutOptions = LayoutOptions()) -> KeyboardLayout { LayoutParts.extraSymbols(options: german(options)) }

    // MARK: Numeric pads

    public static func numberPad(kind: KeyboardLayer, needsGlobeKey: Bool) -> KeyboardLayout {
        LayoutParts.numberPad(kind: kind, needsGlobeKey: needsGlobeKey, decimalSeparator: ",")
    }

    public static func layout(for layer: KeyboardLayer, options: LayoutOptions = LayoutOptions()) -> KeyboardLayout {
        switch layer {
        case .letters: return letters(options: options)
        case .symbols: return symbols(options: options)
        case .extraSymbols: return extraSymbols(options: options)
        case .digits: return LayoutParts.digitBlock(options: german(options))
        case .numberPad, .decimalPad, .phonePad: return numberPad(kind: layer, needsGlobeKey: options.needsGlobeKey)
        }
    }
}

extension Key {
    func resized(_ newWidth: CGFloat) -> Key {
        var key = self
        key.width = newWidth
        return key
    }
}
