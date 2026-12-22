import Foundation
import CoreGraphics

/// The US-English QWERTY layout family, matching Apple's English keyboard: ten keys in the top
/// row, the home row inset by half a key, z on the bottom row, "$" on the symbol layer.
/// Umlauts and other accented letters are reached by holding the base letter.
public enum EnglishLayouts {

    // MARK: Letters

    public static let letterRows: [[Key]] = [
        [
            .letter("q", hold: "1"), .letter("w", hold: "2"), .letter("e", hold: "3", alternates: ["é", "è", "ê", "ë", "ē"]),
            .letter("r", hold: "4"), .letter("t", hold: "5"), .letter("y", hold: "6"),
            .letter("u", hold: "7", alternates: ["ú", "û", "ü", "ù", "ū"]), .letter("i", hold: "8", alternates: ["í", "î", "ï", "ī", "ì"]),
            .letter("o", hold: "9", alternates: ["ó", "ô", "ö", "ò", "œ", "ø", "ō", "õ"]), .letter("p", hold: "0"),
        ],
        [
            .letter("a", hold: "@", alternates: ["à", "á", "â", "ä", "æ", "ã", "å", "ā"]), .letter("s", hold: "#", alternates: ["ß"]),
            .letter("d", hold: "$"), .letter("f", hold: "_"), .letter("g", hold: "&"), .letter("h", hold: "-"),
            .letter("j", hold: "+"), .letter("k", hold: "("), .letter("l", hold: ")"),
        ],
        [
            .letter("z", hold: "*"), .letter("x", hold: "\""), .letter("c", hold: "'", alternates: ["ç"]), .letter("v", hold: ":"),
            .letter("b", hold: ";"), .letter("n", hold: "!", alternates: ["ñ"]), .letter("m", hold: "?"),
        ],
    ]

    /// Shift and backspace are a little narrower than on the eleven-column German layout so that
    /// the row of seven letters leaves the wider gaps next to them that Apple's English keyboard has.
    public static let shift = LayoutParts.narrowShift
    public static let backspace = LayoutParts.narrowBackspace

    /// The family knows its language: the bottom row is built for English whatever `options` say.
    private static func english(_ options: LayoutOptions) -> LayoutOptions {
        var o = options
        o.language = .english
        return o
    }

    /// Letters layer: 10 / 9 / 7 letters, the home row inset by half a key.
    public static func letters(options: LayoutOptions = LayoutOptions()) -> KeyboardLayout {
        let options = english(options)
        let row3 = KeyRow([shift] + letterRows[2] + [backspace], stretchesFlankKeys: true)
        return KeyboardLayout(
            layer: .letters,
            rows: [KeyRow(letterRows[0]),
                   KeyRow(letterRows[1], leadingInset: 0.5, trailingInset: 0.5),
                   row3,
                   LayoutParts.bottomRow(options: options, layerSwitch: LayoutParts.toSymbols)],
            columns: 10
        )
    }

    // MARK: Symbols

    public static func symbols(options: LayoutOptions = LayoutOptions()) -> KeyboardLayout { LayoutParts.symbols(options: english(options)) }

    public static func extraSymbols(options: LayoutOptions = LayoutOptions()) -> KeyboardLayout { LayoutParts.extraSymbols(options: english(options)) }

    public static func layout(for layer: KeyboardLayer, options: LayoutOptions = LayoutOptions()) -> KeyboardLayout {
        switch layer {
        case .letters: return letters(options: options)
        case .symbols: return symbols(options: options)
        case .extraSymbols: return extraSymbols(options: options)
        case .digits: return LayoutParts.digitBlock(options: english(options))
        case .numberPad, .decimalPad, .phonePad:
            return LayoutParts.numberPad(kind: layer, needsGlobeKey: options.needsGlobeKey, decimalSeparator: ".")
        }
    }
}
