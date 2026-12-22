import XCTest
import KeyboardCore
@testable import Umlaut

@MainActor
final class EmojiPanelTests: XCTestCase {
    private final class Recorder: EmojiPanelDelegate {
        var picked: [String] = []
        func emojiPanel(_ panel: EmojiPanelView, didPick emoji: String) { picked.append(emoji) }
        func emojiPanelDidTapBackspace(_ panel: EmojiPanelView) {}
        func emojiPanelDidTapLetters(_ panel: EmojiPanelView) {}
    }

    private let settings = KeyboardSettings(defaults: UserDefaults(suiteName: "emoji-panel-\(UUID())")!)
    private lazy var theme = KeyboardTheme.current(traits: UITraitCollection(userInterfaceStyle: .light), settings: settings)

    func testTheSystemsEmojiAreRecognised() {
        for text in ["😀", "❤️‍🔥", "🇩🇪", "☺️", "👩🏽‍💻"] { XCTAssertTrue(EmojiPanelView.canDraw(text), text) }
        for text in ["🍕\u{200D}🚀", "a", "\u{1FFFD}"] { XCTAssertFalse(EmojiPanelView.canDraw(text), text) }
    }

    func testCellsFillTheHeight() {
        for length in [CGFloat(132), 186, 240] {
            let cells = EmojiPanelView.cells(filling: length, ideal: 38)
            XCTAssertLessThanOrEqual(cells.side * CGFloat(cells.count), length)
            XCTAssertGreaterThan(cells.side * CGFloat(cells.count), length - CGFloat(cells.count))
        }
    }

    func testPickingCountsAndShowsUpFirstNextTime() throws {
        for horizontal in [true, false] {
            settings.emojiScrollsHorizontally = horizontal
            let panel = EmojiPanelView(theme: theme, settings: settings)
            let recorder = Recorder()
            panel.delegate = recorder
            panel.frame = CGRect(x: 0, y: 0, width: 402, height: 248)
            panel.layoutIfNeeded()
            let collection = try XCTUnwrap(panel.subviews.compactMap { $0 as? UICollectionView }.first)
            panel.collectionView(collection, didSelectItemAt: IndexPath(item: 3, section: collection.numberOfSections - 1))
            let picked = try XCTUnwrap(recorder.picked.first)
            panel.refreshRecents()
            XCTAssertEqual(collection.numberOfSections, 9)
            XCTAssertEqual((panel.collectionView(collection, cellForItemAt: IndexPath(item: 0, section: 0)) as? EmojiPanelView.EmojiCell)?.label.text, picked)
        }
    }

    func testCombineBarSaysWhatComesOut() {
        let bar = EmojiCombineBar(catalogue: .bundled(isSupported: EmojiPanelView.canDraw), canDraw: EmojiPanelView.canDraw, theme: theme)
        bar.parts = ["🔥", "❤️"]
        XCTAssertEqual(bar.result.text, "❤️‍🔥")
        XCTAssertTrue(bar.result.isOneEmoji)
        bar.parts = ["🍕", "🚀"]
        XCTAssertFalse(bar.result.isOneEmoji)
    }

    func testTonePicker() {
        let hand = EmojiCatalogue.Emoji(text: "👋", tones: ["👋🏻", "👋🏼", "👋🏽", "👋🏾", "👋🏿"])
        let bounds = CGRect(x: 0, y: 0, width: 402, height: 248)
        let picker = EmojiTonePicker(emoji: hand, selected: "👋", above: CGRect(x: 10, y: 120, width: 37, height: 37), theme: theme, in: bounds)
        var picked: [String] = []
        picker.onPick = { picked.append($0) }
        picker.fingerLifted()
        XCTAssertEqual(picked, [], "lifted where it was: the bubble stays")
        for x in stride(from: CGFloat(0), to: 402, by: 10) where picked.isEmpty {
            picker.fingerMoved(to: CGPoint(x: x, y: 90))
            if x > 60 { picker.fingerLifted() }
        }
        XCTAssertEqual(picked.count, 1)
    }
}
