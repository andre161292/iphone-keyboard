import XCTest
import CoreGraphics
@testable import KeyboardCore

/// `LayoutOptions.numberRow`: digits above the letters.
final class NumberRowTests: XCTestCase {
    private func geometry(staggered: Bool, language: KeyboardLanguage = .german) -> KeyboardGeometry {
        let options = LayoutOptions(needsGlobeKey: false, language: language, arrangement: staggered ? .staggered : .grid, numberRow: true)
        return KeyboardGeometry(layout: KeyboardLayouts.letters(options: options), size: CGSize(width: 402, height: 270))
    }

    func testDigitsSpanTheWidthAboveTheLetters() throws {
        for (staggered, language) in [(false, KeyboardLanguage.german), (true, .german), (false, .english), (true, .english)] {
            let g = geometry(staggered: staggered, language: language)
            XCTAssertEqual(g.layout.rows.count, 5)
            XCTAssertEqual(g.layout.rows[0].keys.map(\.label).joined(), "1234567890")
            let first = try XCTUnwrap(g.keyFrames.first { $0.key.id == "1" }), last = try XCTUnwrap(g.keyFrames.first { $0.key.id == "0" })
            XCTAssertEqual(first.frame.minX, 3, accuracy: 0.5)
            XCTAssertEqual(last.frame.maxX, 399, accuracy: 0.5)
            let q = try XCTUnwrap(g.keyFrames.first { $0.key.id == "q" })
            XCTAssertGreaterThan(q.frame.minY, first.frame.maxY)
            // Lower than the letters, which get the height it saves.
            XCTAssertEqual(first.frame.height, q.frame.height * 0.7, accuracy: 0.5)
            XCTAssertGreaterThan(q.frame.height, (270 - 12 - 44) / 5)
            XCTAssertEqual(g.keyFrames.map(\.frame.maxY).max()!, 266, accuracy: 0.5)
            XCTAssertEqual(q.frame.height, g.rowHeight, accuracy: 0.01)
            XCTAssertEqual(Set(g.keyFrames.map(\.key.id)).count, g.keyFrames.count)
            XCTAssertEqual(g.keyFrame(at: first.center)?.key.id, "1")
            XCTAssertNotNil(KeyMap(geometry: g), "swiping still finds every letter")
        }
    }

    func testOnlyTheLettersGetTheRowAndItIsOffByDefault() {
        let on = LayoutOptions(numberRow: true)
        XCTAssertEqual(KeyboardLayouts.layout(for: .symbols, options: on), KeyboardLayouts.layout(for: .symbols))
        XCTAssertEqual(KeyboardLayouts.letters().rows.count, 4)
        XCTAssertFalse(KeyboardSettings(defaults: UserDefaults(suiteName: "number-row-tests-\(UUID())")!).numberRow)
    }
}
