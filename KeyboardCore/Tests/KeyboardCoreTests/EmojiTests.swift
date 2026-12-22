import XCTest
@testable import KeyboardCore

final class EmojiTests: XCTestCase {
    private let all = EmojiCatalogue.bundled { _ in true }

    func testTheBundledListIsCompleteAndHasNoRepeats() {
        XCTAssertEqual(all.categories.map(\.category), EmojiCatalogue.Category.allCases)
        let texts = all.categories.flatMap { $0.emoji.map(\.text) }
        XCTAssertGreaterThan(texts.count, 1800)
        XCTAssertEqual(texts.count, Set(texts).count)
        for emoji in all.categories.flatMap(\.emoji) { XCTAssertTrue([0, 5, 25].contains(emoji.tones.count), emoji.text) }
        for text in ["😀", "❤️", "#️⃣", "🇩🇪", "🏴󠁧󠁢󠁳󠁣󠁴󠁿"] { XCTAssertNotNil(all.entry(for: text), text) }
    }

    func testNewEmojiOnlyAppearWhenTheSystemHasThem() {
        let old = EmojiCatalogue.bundled { _ in false }
        XCTAssertNil(old.entry(for: "\u{1FACD}"), "orca, Emoji 17")
        XCTAssertNotNil(all.entry(for: "\u{1FACD}"))
        XCTAssertNotNil(old.entry(for: "🫨"), "Emoji 15.0 is in every supported iOS")
    }

    func testSkinTones() {
        XCTAssertEqual(all.entry(for: "👋")?.tones, ["👋🏻", "👋🏼", "👋🏽", "👋🏾", "👋🏿"])
        XCTAssertEqual(all.entry(for: "👋🏽")?.text, "👋", "found by any of its tones")
        XCTAssertEqual(all.entry(for: "😀")?.tones, [])
        // Two people: rows by the first tone, columns by the second, the same tone twice on the diagonal.
        let pair = all.entry(for: "👫")!.tones
        XCTAssertEqual(pair[0], "👫🏻")
        XCTAssertEqual(pair[1], "👩🏻‍🤝‍👨🏼")
        XCTAssertEqual(pair[6], "👫🏼")
    }

    func testCombining() {
        XCTAssertEqual(all.combine(["❤️", "🔥"]).text, "❤️‍🔥")
        XCTAssertTrue(all.combine(["🔥", "❤️"]).isKnown, "in any order")
        XCTAssertEqual(all.combine(["🔥", "❤️"]).text, "❤️‍🔥")
        XCTAssertEqual(all.combine(["👩🏽", "💻"]).text, "👩🏽‍💻")
        XCTAssertEqual(all.combine(["🏳️", "🌈"]).text, "🏳️‍🌈")
        let odd = all.combine(["🍕", "🚀"])
        XCTAssertFalse(odd.isKnown)
        XCTAssertEqual(odd.text, "🍕\u{200D}🚀")
        XCTAssertFalse(all.combine(["❤️"]).isKnown)
        XCTAssertEqual(all.combine([]).text, "")
        XCTAssertTrue(all.combinations(with: ["❤️"], limit: 40).contains("❤️‍🔥"))
        XCTAssertTrue(all.combinations(with: ["👩🏽"], limit: 60).contains("👩‍💻"), "whatever the tone")
        XCTAssertEqual(all.combinations(with: ["🍕"], limit: 40), [])
        XCTAssertEqual(all.combinations(with: ["👩"], limit: 3).count, 3)
    }

    func testSearch() {
        let search = EmojiSearch.bundled(catalogue: all)
        func find(_ query: String, _ language: KeyboardLanguage = .german) -> [String] { search.emoji(matching: query, language: language, limit: 60) }
        XCTAssertEqual(find("Rotes Herz").first, "❤️")
        XCTAssertTrue(find("herz").prefix(8).contains("❤️"))
        XCTAssertEqual(find("auto").first, "🚗")
        XCTAssertEqual(find("Deutschland").first, "🇩🇪")
        XCTAssertEqual(find("feu").first, "🔥", "the start of a word is enough")
        XCTAssertTrue(find("lächeln").contains("🙂"))
        XCTAssertEqual(find("laecheln"), find("lächeln"))
        XCTAssertTrue(find("dog").contains("🐶"), "English words are found while typing German")
        XCTAssertEqual(find("dog", .english).first, "🐕")
        XCTAssertEqual(find("xqzw"), [])
        XCTAssertEqual(find("  "), [])
        XCTAssertEqual(search.emoji(matching: "h", language: .german, limit: 5).count, 5)
        let old = EmojiCatalogue.bundled { _ in false }
        XCTAssertFalse(EmojiSearch.bundled(catalogue: old).emoji(matching: "orca", language: .english, limit: 60).contains("\u{1FACD}"))
    }

    func testFavourites() {
        var usage = EmojiUsage(recent: ["😀", "🔥", "😀"])
        XCTAssertEqual(usage.list(.lastUsed, limit: 9), ["😀", "🔥"])
        usage.record("🎉")
        usage.record("🔥")
        XCTAssertEqual(usage.list(.lastUsed, limit: 9), ["🔥", "🎉", "😀"])
        XCTAssertEqual(usage.list(.mostUsed, limit: 9), ["🔥", "🎉", "😀"], "equally often: the later first")
        usage.record("😀"); usage.record("😀")
        XCTAssertEqual(usage.list(.mostUsed, limit: 2), ["😀", "🔥"])
        for _ in 0..<600 { usage.record("👍") }
        XCTAssertEqual(usage.list(.mostUsed, limit: 1), ["👍"])
        XCTAssertLessThanOrEqual(usage.counts.values.reduce(0, +), EmojiUsage.maxTotal)
    }

    func testSettings() {
        let defaults = UserDefaults(suiteName: "emoji-\(UUID())")!
        defaults.set(["😀", "🔥"], forKey: "recentEmoji")
        let settings = KeyboardSettings(defaults: defaults)
        XCTAssertTrue(settings.emojiScrollsHorizontally)
        XCTAssertEqual(settings.emojiFavourites, .mostUsed)
        XCTAssertEqual(settings.emojiUsage.list(.lastUsed, limit: 9), ["😀", "🔥"], "what was used before stays")
        var usage = settings.emojiUsage
        usage.record("🎉")
        settings.emojiUsage = usage
        XCTAssertEqual(settings.emojiUsage, usage)
        settings.emojiTones = ["👋": "👋🏽"]
        XCTAssertEqual(settings.emojiTones["👋"], "👋🏽")
    }
}
