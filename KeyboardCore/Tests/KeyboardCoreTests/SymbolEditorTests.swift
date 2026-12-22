import XCTest
import CoreGraphics
@testable import KeyboardCore

/// The user's own places for symbols.
final class SymbolEditorTests: XCTestCase {
    typealias Slot = SymbolConfiguration.Slot

    private func editor(numberRow: Bool = false, language: KeyboardLanguage = .german, arrangement: KeyArrangement = .grid) -> SymbolEditor {
        SymbolEditor(options: LayoutOptions(needsGlobeKey: false, language: language, arrangement: arrangement, numberRow: numberRow),
                     configuration: SymbolConfiguration())
    }

    private func letter(_ c: String) -> Slot { Slot(page: .letters, keyID: c) }
    private func symbol(_ c: String) -> Slot { Slot(page: .symbols, keyID: c) }
    private func hold(_ e: SymbolEditor, _ slot: Slot) -> String { e.key(at: slot)!.hold.joined() }

    func testOnlyLettersAndSymbolKeysCanBeChanged() {
        for arrangement in KeyArrangement.allCases {
            for numberRow in [true, false] {
                let e = editor(numberRow: numberRow, arrangement: arrangement)
                XCTAssertEqual(e.slots(in: .letters).map(\.keyID).joined(), "qwertzuiopüasdfghjklöäyxcvbnm")
                XCTAssertEqual(Set(e.slots(in: .letters).map(\.page)), [numberRow ? .lettersBelowDigits : .letters])
                XCTAssertEqual(e.slots(in: .symbols).count, 27)
                XCTAssertEqual(e.slots(in: .extraSymbols).count, 27)
                XCTAssertTrue(e.slots(in: .digits).isEmpty)
            }
        }
    }

    func testTheBuiltInArrangementHasNoRepeatsAndMissesNothing() {
        for language in KeyboardLanguage.allCases {
            let e = editor(language: language)
            XCTAssertEqual(e.unreachable, [])
            for layer in [KeyboardLayer.letters, .symbols, .extraSymbols] { XCTAssertEqual(e.repeatedSlots(around: layer), []) }
        }
        let symbols = SymbolEditor.catalogue.flatMap(\.symbols)
        XCTAssertEqual(symbols.count, Set(symbols).count, "every symbol is offered once")
        XCTAssertTrue(symbols.allSatisfy { $0.count == 1 })
    }

    func testChangingAHold() {
        var e = editor()
        XCTAssertTrue(e.addToHold("–", at: letter("h")))
        XCTAssertFalse(e.addToHold("–", at: letter("h")), "there already")
        XCTAssertFalse(e.addToHold("h", at: letter("h")), "a tap types that")
        XCTAssertEqual(hold(e, letter("h")), "-–")
        e.moveInHold("–", to: "-", at: letter("h"))
        XCTAssertEqual(hold(e, letter("h")), "–-")
        XCTAssertEqual(e.key(at: letter("h"))?.holdHint, "–")
        e.removeFromHold("–", at: letter("h"))
        XCTAssertTrue(e.configuration.isEmpty, "back to what is built in: nothing is stored")
        e.setHold(["ñ"], at: letter("n"))
        XCTAssertEqual(e.layout(for: .letters).letterKeys.first { $0.label == "n" }?.holdOptions(shifted: true), ["Ñ"])
        e.reset(letter("n"))
        XCTAssertEqual(hold(e, letter("n")), "!ñń")
        for i in 0..<20 { e.addToHold(String(UnicodeScalar(0x2200 + i)!), at: letter("q")) }
        XCTAssertEqual(e.key(at: letter("q"))?.hold.count, SymbolConfiguration.maxHoldCount)
    }

    func testSwappingLettersTradesTheSymbolAndKeepsAccents() {
        var e = editor()
        e.swap(letter("n"), letter("u"))
        XCTAssertEqual(hold(e, letter("n")), "7ñń")
        XCTAssertEqual(hold(e, letter("u")), "ü!ûùúū")
        e.swap(letter("n"), letter("u"))
        XCTAssertTrue(e.configuration.isEmpty)
        // A key without a symbol just takes it, and has nothing to give.
        XCTAssertFalse(e.canMove(letter("ü")))
        e.swap(letter("k"), letter("ü"))
        XCTAssertEqual(hold(e, letter("k")), "")
        XCTAssertEqual(hold(e, letter("ü")), "(")
        e.swap(letter("k"), symbol("€"))
        XCTAssertEqual(hold(e, letter("k")), "", "not across layers")
    }

    /// With and without the number row the letters have arrangements of their own: a swap in one
    /// must not take a symbol away in the other.
    func testSwapWithTheNumberRowLeavesTheOtherModeAlone() {
        var e = editor(numberRow: true)
        e.swap(Slot(page: .lettersBelowDigits, keyID: "a"), Slot(page: .lettersBelowDigits, keyID: "q"))
        XCTAssertEqual(e.key(at: Slot(page: .lettersBelowDigits, keyID: "a"))?.holdHint, "%")
        XCTAssertEqual(e.key(at: Slot(page: .lettersBelowDigits, keyID: "q"))?.holdHint, "@")
        let without = SymbolEditor(options: LayoutOptions(needsGlobeKey: false), configuration: e.configuration)
        XCTAssertEqual(without.key(at: letter("a"))?.holdHint, "@")
        XCTAssertEqual(without.key(at: letter("q"))?.holdHint, "1")
    }

    func testFixedKeysCountAsUsed() {
        var e = editor()
        for symbol in [",", ".", "<", ">", "≤", "…"] { XCTAssertNotNil(e.uses(around: .symbols)[symbol], symbol) }
        XCTAssertEqual(e.uses(around: .letters)[","]?.compactMap { e.label(at: $0) }, [","])
        XCTAssertNil(e.uses(around: .letters)["1"]?.first { e.label(at: $0) == "1" })
        XCTAssertNotNil(editor(numberRow: true).uses(around: .letters)["1"])
        e.setCharacter(",", at: symbol("@"))
        XCTAssertTrue(e.repeatedSlots(around: .symbols).contains(symbol("@")))
    }

    func testSwappingAndReplacingSymbolKeys() {
        var e = editor()
        e.swap(symbol("@"), symbol("-"))
        XCTAssertEqual(e.key(at: symbol("@"))?.label, "-")
        XCTAssertEqual(hold(e, symbol("@")), "_–—·")
        XCTAssertEqual(e.key(at: symbol("-"))?.action, .character("@"))
        XCTAssertEqual(hold(e, symbol("-")), "")
        e.resetAll()
        e.setCharacter("_", at: symbol("-"))
        XCTAssertEqual(hold(e, symbol("-")), "–—·", "the key's own character leaves its hold")
        let ids = e.layout(for: .symbols).allKeys.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count, "the same symbol twice, but no id twice")
        XCTAssertEqual(e.repeatedSlots(around: .symbols), [symbol("-"), symbol("_")])
    }

    func testUsesAndUnreachableSymbols() {
        var e = editor()
        XCTAssertEqual(e.uses(around: .letters)["("], [letter("k")])
        XCTAssertNil(e.uses(around: .letters)["%"], "on the symbol layers only, so it is offered for letters")
        e.addToHold("(", at: letter("h"))
        XCTAssertEqual(Set(e.uses(around: .letters)["("] ?? []), [letter("k"), letter("h")])
        XCTAssertEqual(e.uses(around: .symbols)["¡"], [symbol("!")])
        e.setCharacter("☆", at: Slot(page: .extraSymbols, keyID: "`"))
        XCTAssertEqual(e.unreachable, ["`"])
    }

    func testSettingsKeepOneConfigurationPerLanguage() {
        let settings = KeyboardSettings(defaults: UserDefaults(suiteName: "symbols-\(UUID())")!)
        XCTAssertTrue(settings.symbols(for: .german).isEmpty)
        var e = editor()
        e.addToHold("★", at: letter("h"))
        settings.setSymbols(e.configuration, for: .german)
        XCTAssertEqual(settings.symbols(for: .german), e.configuration)
        XCTAssertTrue(settings.symbols(for: .english).isEmpty)
        let options = LayoutOptions(symbols: settings.symbols(for: .german))
        XCTAssertEqual(KeyboardLayouts.letters(options: options).letterKeys.first { $0.label == "h" }?.hold, ["-", "★"])
        settings.setSymbols(SymbolConfiguration(), for: .german)
        XCTAssertTrue(settings.symbols(for: .german).isEmpty)
    }

    func testTypedInSymbols() {
        XCTAssertEqual(SymbolEditor.symbol(from: " ∫ "), "∫")
        XCTAssertNil(SymbolEditor.symbol(from: "ab"))
        XCTAssertNil(SymbolEditor.symbol(from: " "))
    }
}
