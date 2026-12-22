import XCTest
import CoreGraphics
@testable import KeyboardCore

/// `KeyArrangement.honeycomb`: hexagons that interlock, in the usual order.
final class HoneycombTests: XCTestCase {
    private let sizes = [CGSize(width: 375, height: 206), CGSize(width: 402, height: 216), CGSize(width: 874, height: 162)]
    private let layers: [KeyboardLayer] = [.letters, .symbols, .extraSymbols]

    private func options(_ arrangement: KeyArrangement = .honeycomb, umlautKeys: Bool = true, email: Bool = false, globe: Bool = false,
                         language: KeyboardLanguage = .german, numberRow: Bool = false, emojiKey: Bool = false) -> LayoutOptions {
        LayoutOptions(needsGlobeKey: globe, isEmailOrURL: email, language: language, germanUmlautKeys: umlautKeys,
                      arrangement: arrangement, numberRow: numberRow, emojiKeyAfterComma: emojiKey)
    }

    private var variants: [LayoutOptions] {
        [options(), options(umlautKeys: false), options(language: .english), options(numberRow: true),
         options(umlautKeys: false, numberRow: true), options(email: true, globe: true, emojiKey: true)]
    }

    private func each(_ body: (KeyboardGeometry, String) throws -> Void) rethrows {
        for (i, variant) in variants.enumerated() {
            for layer in layers {
                for size in sizes {
                    let metrics: KeyboardGeometry.Metrics = size.width > 600 ? .phoneLandscape : .phonePortrait
                    try body(KeyboardGeometry(layout: KeyboardLayouts.layout(for: layer, options: variant), size: size, metrics: metrics),
                             "variant \(i) \(layer) \(size.width)")
                }
            }
        }
    }

    func testTheOrderOfTheKeysStaysTheSame() {
        for variant in variants {
            var grid = variant
            grid.arrangement = .grid
            for layer in layers {
                XCTAssertEqual(KeyboardLayouts.layout(for: layer, options: variant).rows.map { $0.keys.map(\.id) },
                               KeyboardLayouts.layout(for: layer, options: grid).rows.map { $0.keys.map(\.id) })
            }
        }
        XCTAssertFalse(KeyboardLayouts.layout(for: .numberPad, options: options()).isHoneycomb)
    }

    func testEveryRowIsHalfACellOffTheNext() {
        each { g, name in
            let pitch = g.unitWidth + g.horizontalGap
            // Single cells only: the middle of a wide key says nothing about the lattice.
            let rows = g.layout.rows.map { row in row.keys.compactMap { key -> CGFloat? in
                guard key.width == 1, key.action != .space, let kf = g.keyFrame(for: key) else { return nil }
                return kf.center.x / pitch
            } }
            for (a, b) in zip(rows, rows.dropFirst()) {
                guard let x = a.first, let y = b.first else { continue }
                let offset = abs(x - y).truncatingRemainder(dividingBy: 1)
                XCTAssertEqual(offset, 0.5, accuracy: 0.01, name)
            }
        }
    }

    func testKeysStayOnTheKeyboardAndKeepTheGapToEachOther() {
        each { g, name in
            for kf in g.keyFrames {
                XCTAssertGreaterThanOrEqual(kf.frame.minX, 3, "\(name) \(kf.key.id)")
                XCTAssertLessThanOrEqual(kf.frame.maxX, g.size.width - 3, "\(name) \(kf.key.id)")
                XCTAssertGreaterThanOrEqual(kf.frame.minY, 0, "\(name) \(kf.key.id)")
                XCTAssertLessThanOrEqual(kf.frame.maxY, g.size.height, "\(name) \(kf.key.id)")
                for other in g.keyFrames where other.key.id != kf.key.id {
                    for corner in kf.outline {
                        XCTAssertGreaterThan(other.distance(to: corner), g.horizontalGap - 0.1, "\(name) \(kf.key.id) – \(other.key.id)")
                    }
                }
            }
            XCTAssertEqual(Set(g.keyFrames.map(\.key.id)).count, g.keyFrames.count, name)
        }
    }

    func testTouchesGoToTheNearestCap() throws {
        let g = KeyboardGeometry(layout: KeyboardLayouts.letters(options: options()), size: sizes[1])
        for kf in g.keyFrames {
            XCTAssertEqual(g.keyFrame(at: kf.center)?.key.id, kf.key.id)
            // The box of a hexagon has corners that belong to the rows above and below.
            if kf.key.isLetter { XCTAssertGreaterThan(kf.distance(to: kf.frame.origin), 1, kf.key.id) }
        }
        let a = try XCTUnwrap(g.keyFrames.first { $0.key.id == "a" }), s = try XCTUnwrap(g.keyFrames.first { $0.key.id == "s" })
        XCTAssertEqual(g.keyFrame(at: CGPoint(x: a.frame.maxX + 1, y: a.center.y))?.key.id, "a")
        XCTAssertEqual(g.keyFrame(at: CGPoint(x: s.frame.minX - 1, y: s.center.y))?.key.id, "s")
        // The upper point of "a" reaches between "q" and "w".
        XCTAssertEqual(g.keyFrame(at: CGPoint(x: a.center.x, y: a.frame.minY + 1))?.key.id, "a")
        XCTAssertNotNil(g.keyFrame(at: .zero))
        XCTAssertNotNil(KeyMap(geometry: g), "swiping finds every letter")
    }

    func testCapsHaveAShapeAndSplitKeyboardsKeepTheGap() {
        let layout = KeyboardLayouts.letters(options: options())
        let g = KeyboardGeometry(layout: layout, size: CGSize(width: 951, height: 236), metrics: .unfoldedLandscape(width: 951, split: true))
        XCTAssertTrue(g.isSplit)
        for kf in g.keyFrames {
            XCTAssertNotNil(kf.capPath(cornerRadius: 5))
            XCTAssertFalse(kf.frame.minX < 951 / 2 && kf.frame.maxX > 951 / 2, "\(kf.key.id) lies on the fold")
        }
        let grid = KeyboardGeometry(layout: KeyboardLayouts.letters(options: options(.grid)), size: sizes[1])
        XCTAssertNil(grid.keyFrames[0].capPath(cornerRadius: 5))
        XCTAssertEqual(grid.keyFrames[0].body, grid.keyFrames[0].frame)
    }
}
