import XCTest
import KeyboardCore
@testable import Umlaut

/// What scrolling through all emoji costs, as pictures and as text. What text drawing caches stays
/// until the process ends, so each test needs its own: run them with `scripts/measure_emoji_memory.sh`.
@MainActor
final class EmojiMemoryTests: XCTestCase {
    // The simulator reaches the Mac's /tmp, which outlives the test's process.
    private static let pictures = URL(fileURLWithPath: "/tmp/umlaut-emoji-memory/pictures.bin")
    private static let report = URL(fileURLWithPath: "/tmp/umlaut-emoji-memory.txt")

    override func setUpWithError() throws {
        try XCTSkipUnless(FileManager.default.fileExists(atPath: Self.report.path), "only through scripts/measure_emoji_memory.sh")
    }

    func testDrawPictures() throws {
        let start = Date(), before = footprint()
        let emoji = EmojiPictures.allEmoji()
        try EmojiPictures.write(emoji, to: Self.pictures)
        let size = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: Self.pictures.path)[.size] as? Int)
        note(String(format: "app draws %d emoji: %.1f s, file %.1f MB, memory +%.1f MB",
                    emoji.count, Date().timeIntervalSince(start), Double(size) / 1_048_576, footprint() - before))
    }

    func testScrollAsPictures() throws {
        let pictures = try XCTUnwrap(EmojiPictures(file: Self.pictures))
        let emoji = EmojiPictures.allEmoji(), start = CACurrentMediaTime()
        for text in emoji { autoreleasepool { XCTAssertNotNil(pictures.picture(for: text), text) } }
        note(String(format: "reading a picture: %.2f ms", (CACurrentMediaTime() - start) * 1000 / Double(emoji.count)))
        XCTAssertLessThan(try scroll(name: "pictures", file: Self.pictures), 20)
    }

    func testScrollAsText() throws { _ = try scroll(name: "text", file: nil) }

    /// Scrolls to the end and back three times like a finger does; returns the MB gained by it at most.
    private func scroll(name: String, file: URL?) throws -> Double {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let settings = KeyboardSettings(defaults: UserDefaults(suiteName: "emoji-memory-\(UUID())")!)
        let theme = KeyboardTheme.current(traits: UITraitCollection(userInterfaceStyle: .light), settings: settings)
        settle(1)
        let closed = footprint()
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 430, height: 290)
        let panel = EmojiPanelView(theme: theme, settings: settings, picturesFile: file)
        panel.frame = window.bounds
        window.addSubview(panel)
        window.isHidden = false
        settle(1)
        let opened = footprint()
        let collection = try XCTUnwrap(panel.subviews.compactMap { $0 as? UICollectionView }.first)
        let end = collection.contentSize.width - collection.bounds.width
        XCTAssertGreaterThan(end, 5000)
        var peak = opened, seen = Set<String>(), times: [Double] = [], line = ""
        for pass in 1...3 {
            for x in stride(from: CGFloat(0), through: end, by: 100) {
                let start = CACurrentMediaTime()
                collection.setContentOffset(CGPoint(x: pass % 2 == 1 ? x : end - x, y: 0), animated: false)
                collection.layoutIfNeeded()
                CATransaction.flush()
                times.append((CACurrentMediaTime() - start) * 1000)
                settle(0.01)
                for case let cell as EmojiPanelView.EmojiCell in collection.visibleCells { seen.insert(cell.emoji) }
                peak = max(peak, footprint())
            }
            line += String(format: ", pass %d +%.1f", pass, footprint() - opened)
        }
        XCTAssertGreaterThan(seen.count, 1700)
        note(String(format: "%@ (%.0fx): opening +%.1f MB%@, peak +%.1f MB, %d emoji seen",
                    name, scene.screen.scale, opened - closed, line, peak - opened, seen.count))
        let sorted = times.sorted()
        let slowest = times.enumerated().sorted { $0.element > $1.element }.prefix(5).map { String(format: "%.0f ms (step %d)", $0.element, $0.offset) }
        note(String(format: "  %d steps of 100 pt: median %.1f ms, 95%% under %.1f ms, slowest ", times.count, sorted[times.count / 2], sorted[times.count * 95 / 100])
             + slowest.joined(separator: ", "))
        window.isHidden = true
        return peak - opened
    }

    private func settle(_ seconds: TimeInterval) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }

    private func note(_ text: String) {
        print(text)
        guard let handle = try? FileHandle(forWritingTo: Self.report) else { return XCTFail("no report") }
        handle.seekToEndOfFile()
        handle.write(Data((text + "\n").utf8))
        try? handle.close()
    }

    private func footprint() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }
}
