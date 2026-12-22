import XCTest
import CoreGraphics
@testable import KeyboardCore

/// `KeyArrangement.staggered`: the rows are offset, the keys stay the same.
final class StaggeredRowsTests: XCTestCase {
    private let size = CGSize(width: 402, height: 216)
    private let layers: [KeyboardLayer] = [.letters, .symbols, .extraSymbols]

    private func options(staggered: Bool = true, umlautKeys: Bool = true, email: Bool = false,
                         language: KeyboardLanguage = .german, numberRow: Bool = false) -> LayoutOptions {
        LayoutOptions(needsGlobeKey: false, isEmailOrURL: email, language: language,
                      germanUmlautKeys: umlautKeys, arrangement: staggered ? .staggered : .grid, numberRow: numberRow)
    }

    private func geometry(_ layer: KeyboardLayer = .letters, _ options: LayoutOptions) -> KeyboardGeometry {
        KeyboardGeometry(layout: KeyboardLayouts.layout(for: layer, options: options), size: size)
    }

    private func frame(_ id: String, in g: KeyboardGeometry) throws -> CGRect {
        try XCTUnwrap(g.keyFrames.first { $0.key.id == id }).frame
    }

    func testUmlautsCommaAndPeriodHaveKeysOfTheirOwn() {
        let rows = KeyboardLayouts.letters(options: options()).rows.map { $0.keys.map(\.id) }
        XCTAssertEqual(rows[0].joined(), "qwertzuiopü")
        XCTAssertEqual(rows[1].joined(), "asdfghjklöä")
        XCTAssertEqual(rows[2], ["shift", "y", "x", "c", "v", "b", "n", "m", "backspace"])
        XCTAssertEqual(rows[3], ["123", "comma", "space", ".", "return"])
    }

    func testNoKeyIsAddedOrLost() {
        for language in [KeyboardLanguage.german, .english] {
            for (umlautKeys, email) in [(true, false), (false, false), (true, true)] {
                for layer in layers {
                    func ids(_ staggered: Bool) -> [[String]] {
                        KeyboardLayouts.layout(for: layer, options: options(staggered: staggered, umlautKeys: umlautKeys,
                                                                            email: email, language: language)).rows.map { $0.keys.map(\.id) }
                    }
                    XCTAssertEqual(ids(true), ids(false), "\(language) \(layer)")
                }
            }
        }
        XCTAssertEqual(KeyboardLayouts.layout(for: .numberPad, options: options()),
                       KeyboardLayouts.layout(for: .numberPad, options: options(staggered: false)))
    }

    func testHomeRowIsOffsetByHalfAKeyAndEverythingFits() throws {
        for umlautKeys in [true, false] {
            for numberRow in [true, false] {
                let g = geometry(.letters, options(umlautKeys: umlautKeys, numberRow: numberRow))
                let pitch = g.unitWidth + g.horizontalGap
                XCTAssertEqual(try frame("a", in: g).midX - frame("q", in: g).midX, pitch / 2, accuracy: 0.5)
                for kf in g.keyFrames {
                    XCTAssertGreaterThanOrEqual(kf.frame.minX, 2.5, kf.key.id)
                    XCTAssertLessThanOrEqual(kf.frame.maxX, size.width - 2.5, kf.key.id)
                }
            }
        }
        let g = geometry(.letters, options())
        XCTAssertEqual(try frame("ä", in: g).maxX, size.width - 3, accuracy: 0.5)
    }

    func testShiftAndBackspaceKeepAGapToTheKeysInTheMiddle() throws {
        for (layer, first, second, penultimate) in [(KeyboardLayer.letters, "shift", "y", "m"), (.symbols, "#+=", "sym.", "sym'"),
                                                    (.extraSymbols, "123b", "sym.", "sym'")] {
            let g = geometry(layer, options())
            let left = try frame(first, in: g), right = try frame("backspace", in: g)
            let next = try frame(second, in: g), previous = try frame(penultimate, in: g)
            XCTAssertEqual(left.minX, 3, accuracy: 0.5, "\(layer)")
            XCTAssertEqual(right.maxX, size.width - 3, accuracy: 0.5, "\(layer)")
            XCTAssertEqual(left.width, right.width, accuracy: 0.5, "\(layer)")
            XCTAssertGreaterThan(next.minX - left.maxX, g.horizontalGap + 2, "\(layer)")
            XCTAssertGreaterThan(right.minX - previous.maxX, g.horizontalGap + 2, "\(layer)")
        }
    }

    /// `compactShift`: the bottom letters stand right below the home row, y under s to m under k.
    func testCompactShiftPutsYBelowS() throws {
        for (language, umlautKeys, numberRow) in [(KeyboardLanguage.german, true, false), (.german, true, true), (.german, false, false), (.english, true, false)] {
            var o = options(umlautKeys: umlautKeys, language: language, numberRow: numberRow)
            let centred = KeyboardLayouts.letters(options: o)
            o.compactShift = true
            let g = geometry(.letters, o)
            for (lower, upper) in zip(language == .german ? "yxcvbnm" : "zxcvbnm", "sdfghjk") {
                XCTAssertEqual(try frame(String(lower), in: g).midX, try frame(String(upper), in: g).midX, accuracy: 0.5, "\(language) \(lower)")
            }
            let shift = try frame("shift", in: g), backspace = try frame("backspace", in: g)
            XCTAssertEqual(shift.minX, 3, accuracy: 0.5)
            XCTAssertEqual(backspace.maxX, size.width - 3, accuracy: 0.5)
            XCTAssertGreaterThan(shift.width, g.unitWidth, "still wider than a letter")
            XCTAssertEqual(g.layout.rows.map { $0.keys.map(\.id) }, centred.rows.map { $0.keys.map(\.id) })
        }
        var symbols = options()
        symbols.compactShift = true
        XCTAssertEqual(KeyboardLayouts.layout(for: .symbols, options: symbols), KeyboardLayouts.layout(for: .symbols, options: options()))
        XCTAssertFalse(KeyboardSettings(defaults: UserDefaults(suiteName: "compact-shift-\(UUID())")!).compactShift)
    }

    func testNoDeadZonesAndSwipingFindsEveryLetter() {
        for layer in layers {
            let g = geometry(layer, options())
            for y in Set(g.keyFrames.map(\.frame.midY)) {
                for x in stride(from: CGFloat(1), to: size.width - 1, by: 1) {
                    XCTAssertTrue(g.keyFrames.contains { $0.hitFrame.contains(CGPoint(x: x, y: y)) }, "\(layer) x=\(x)")
                }
            }
        }
        XCTAssertNotNil(KeyMap(geometry: geometry(.letters, options())))
    }

    func testGridIsTheDefaultAndTheEarlierSwitchStillCounts() {
        let defaults = UserDefaults(suiteName: "arrangement-tests-\(UUID())")!
        let settings = KeyboardSettings(defaults: defaults)
        XCTAssertEqual(settings.keyArrangement, .grid)
        defaults.set(true, forKey: "staggeredRows")
        XCTAssertEqual(settings.keyArrangement, .staggered)
        for arrangement in KeyArrangement.allCases {
            settings.keyArrangement = arrangement
            XCTAssertEqual(settings.keyArrangement, arrangement)
        }
    }
}
