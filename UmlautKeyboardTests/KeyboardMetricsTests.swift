import XCTest
import KeyboardCore
@testable import Umlaut

@MainActor
final class KeyboardMetricsTests: XCTestCase {
    private var traits: UITraitCollection {
        UITraitCollection().modifyingTraits {
            $0.userInterfaceIdiom = .phone
            $0.horizontalSizeClass = .compact
            $0.verticalSizeClass = .regular
        }
    }

    func testTheStripMakesUpForTheSystemsEmptySpace() {
        let h = KeyboardMetrics.heights(for: traits, screenSize: CGSize(width: 402, height: 874), keySize: .regular)
        XCTAssertEqual(h.keys, 216)
        if #available(iOS 26.0, *) { XCTAssertEqual(h.suggestions, 32) } else { XCTAssertEqual(h.suggestions, 44) }
    }

    func testTheNumberRowMakesTheKeyboardTaller() {
        func keys(_ size: CGSize, _ row: Bool) -> CGFloat {
            KeyboardMetrics.heights(for: traits, screenSize: size, keySize: .regular, numberRow: row).keys
        }
        let portrait = CGSize(width: 402, height: 874), landscape = CGSize(width: 874, height: 402)
        XCTAssertEqual(keys(portrait, true) - keys(portrait, false), 54)
        XCTAssertEqual(keys(landscape, true) - keys(landscape, false), 30)
    }
}
