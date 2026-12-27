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
        func emojiPanelDidTapSearch(_ panel: EmojiPanelView) {}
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
            XCTAssertEqual((panel.collectionView(collection, cellForItemAt: IndexPath(item: 0, section: 0)) as? EmojiPanelView.EmojiCell)?.emoji, picked)
        }
    }

    func testPicturesAreReadBackAndUsed() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID())/pictures.bin")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        XCTAssertNil(EmojiPictures(file: file))
        try EmojiPictures.write(["😀", "❤️‍🔥"], to: file)
        let pictures = try XCTUnwrap(EmojiPictures(file: file))
        for text in ["😀", "❤️‍🔥"] {
            let image = try XCTUnwrap(pictures.picture(for: text)?.cgImage, text)
            XCTAssertEqual(image.width, EmojiPictures.side)
            let bytes = try XCTUnwrap(image.dataProvider?.data as Data?)
            func alpha(_ x: Int, _ y: Int) -> UInt8 { bytes[y * image.bytesPerRow + x * 4 + 3] }
            XCTAssertEqual(alpha(EmojiPictures.side / 2, EmojiPictures.side / 2), 255, "\(text) covers the middle")
            XCTAssertEqual(alpha(0, 0), 0, "\(text) leaves the corner free")
        }
        XCTAssertNil(pictures.picture(for: "🍕"))
        try Data([255, 255, 255, 255, 0]).write(to: file)
        XCTAssertNil(EmojiPictures(file: file), "a damaged file")
    }

    func testCombineBarSaysWhatComesOut() {
        let bar = EmojiCombineBar(catalogue: .bundled(isSupported: EmojiPanelView.canDraw), canDraw: EmojiPanelView.canDraw, theme: theme)
        bar.parts = ["🔥", "❤️"]
        XCTAssertEqual(bar.result.text, "❤️‍🔥")
        XCTAssertTrue(bar.result.isOneEmoji)
        bar.parts = ["🍕", "🚀"]
        XCTAssertFalse(bar.result.isOneEmoji)
    }

    func testSearchTypesIntoItsFieldAndNotIntoTheText() throws {
        let proxy = FakeTextProxy()
        let traits = UITraitCollection(userInterfaceIdiom: .phone)
        let coordinator = KeyboardCoordinator(settings: settings, proxy: proxy, engine: nil, traits: traits, tapMap: nil)
        let view = coordinator.view
        let screen = CGSize(width: 402, height: 874)
        func resize() { view.frame = CGRect(x: 0, y: 0, width: 402, height: coordinator.updateEnvironment(traits: traits, screenSize: screen)); view.layoutIfNeeded() }
        coordinator.onHeightChange = resize
        resize()
        let height = view.bounds.height
        view.isEmojiVisible = true
        coordinator.beginEmojiSearch()
        XCTAssertFalse(view.grid.isHidden)
        XCTAssertTrue(view.suggestionBar.isHidden)
        XCTAssertEqual(view.emojiPanel?.isHidden, true)
        XCTAssertGreaterThan(view.bounds.height, height)
        let keys = GermanLayouts.letters().allKeys
        for letter in ["h", "e", "r", "z"] {
            coordinator.keyGrid(view.grid, didTap: try XCTUnwrap(keys.first { $0.action == .character(letter) }))
        }
        let bar = try XCTUnwrap(view.emojiSearchBar)
        XCTAssertTrue(bar.results.contains("❤️"))
        XCTAssertEqual(proxy.text, "")
        bar.onPick?("❤️")
        XCTAssertEqual(proxy.text, "❤️")
        XCTAssertTrue(view.isEmojiSearching, "stays open for more")
        coordinator.keyGrid(view.grid, didTap: try XCTUnwrap(keys.first { $0.action == .newline }))
        XCTAssertFalse(view.isEmojiSearching)
        XCTAssertEqual(view.emojiPanel?.isHidden, false)
        XCTAssertEqual(view.bounds.height, height)
        XCTAssertEqual(proxy.text, "❤️", "the return key only closes the search")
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
