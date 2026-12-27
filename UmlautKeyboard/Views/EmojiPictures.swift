import UIKit
import KeyboardCore

/// Every emoji as a small picture in one file, drawn once by the app and read by the keyboard.
///
/// Text drawing keeps each emoji it ever drew in a cache that can't be emptied. Scrolling through
/// all of them that way costs more memory than a keyboard extension may use, and iOS kills it. A
/// picture is gone when its cell shows another emoji.
///
/// The file: the length of the index (4 bytes, little endian), the index (JSON), the pictures.
/// They are plain bitmaps, compressed with LZFSE: a column of PNGs takes too long to decode while
/// scrolling.
struct EmojiPictures {
    private struct Index: Codable {
        /// The iOS that drew them; another one may draw them differently.
        let system: String
        /// Pixels per side of the bitmaps.
        let side: Int
        /// Where each picture is: offset after the index, and length.
        let places: [String: [Int]]
    }

    /// Side of a picture in pixels: about the largest cell of the panel (40 pt) at 3x, and a row
    /// length that Core Animation can use as it is.
    static let side = 128
    private static let bytesPerRow = side * 4
    private static let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    /// How much of a cell an emoji fills, as a font size.
    static let fontScale: CGFloat = 0.84

    private let index: Index
    private let data: Data
    private let start: Int
    private let modified: Date?

    /// In the container the app shares with the keyboard; nil without one.
    static var sharedFile: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: KeyboardSettings.appGroup)?
            .appendingPathComponent("emoji", isDirectory: true).appendingPathComponent("pictures.bin")
    }

    private static func modificationDate(of file: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
    }

    /// nil while the app has not drawn the pictures yet. The file is mapped, not read: only the
    /// index takes memory.
    init?(file: URL) {
        guard let data = try? Data(contentsOf: file, options: .alwaysMapped), data.count > 4 else { return nil }
        let length = data.prefix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
        guard length <= data.count - 4,
              let index = try? JSONDecoder().decode(Index.self, from: data.subdata(in: 4..<4 + length)), index.side == Self.side else { return nil }
        self.index = index
        self.data = data
        start = 4 + length
        modified = Self.modificationDate(of: file)
    }

    /// The pictures in `file`, read again only if they changed since `current` was loaded.
    static func load(_ file: URL?, unlessIn current: EmojiPictures?) -> EmojiPictures? {
        guard let file else { return nil }
        if let current, current.modified == modificationDate(of: file) { return current }
        return EmojiPictures(file: file)
    }

    /// The memory belongs to the picture and goes with it.
    func picture(for emoji: String) -> UIImage? {
        guard let place = index.places[emoji], place.count == 2, place[0] >= 0, place[1] > 0,
              start + place[0] + place[1] <= data.count else { return nil }
        let from = start + place[0]
        guard let bitmap = try? (data.subdata(in: from..<from + place[1]) as NSData).decompressed(using: .lzfse),
              bitmap.length == Self.bytesPerRow * Self.side,
              let provider = CGDataProvider(data: bitmap),
              let image = CGImage(width: Self.side, height: Self.side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Self.bytesPerRow,
                                  space: Self.colorSpace, bitmapInfo: Self.bitmapInfo, provider: provider, decode: nil,
                                  shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: image)
    }

    // MARK: Drawing (app only)

    /// Draws the shared pictures in the background if they are missing, from another iOS, or if the
    /// list of emoji changed.
    static func updateSharedFile() {
        // Drawing would distort what the tests measure.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil, let file = sharedFile else { return }
        DispatchQueue.global(qos: .utility).async {
            let emoji = allEmoji()
            if let current = EmojiPictures(file: file), current.index.system == system, Set(current.index.places.keys) == Set(emoji) { return }
            try? write(emoji, to: file)
        }
    }

    private static var system: String { ProcessInfo.processInfo.operatingSystemVersionString }

    /// Without skin tones: the few that are in use are drawn as text.
    static func allEmoji() -> [String] {
        EmojiCatalogue.bundled(isSupported: EmojiPanelView.canDraw).categories.flatMap { $0.emoji.map(\.text) }
    }

    static func write(_ emoji: [String], to file: URL) throws {
        var places: [String: [Int]] = [:]
        var pictures = Data()
        for text in emoji where places[text] == nil {
            try autoreleasepool {
                let picture = try draw(text)
                places[text] = [pictures.count, picture.count]
                pictures.append(picture)
            }
        }
        let index = try JSONEncoder().encode(Index(system: system, side: side, places: places))
        var contents = Data((0..<4).map { UInt8(truncatingIfNeeded: index.count >> ($0 * 8)) })
        contents.append(index)
        contents.append(pictures)
        var folder = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A keyboard that has the old file open keeps it: the new one takes its place as a whole.
        try contents.write(to: file, options: .atomic)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
    }

    /// As large as the label of a cell would show it, which shrinks what is too wide.
    private static func draw(_ text: String) throws -> Data {
        let side = CGFloat(Self.side)
        func string(_ size: CGFloat) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: size)])
        }
        var drawn = string(side * fontScale)
        let width = drawn.size().width
        if width > side { drawn = string(side * fontScale * side / width) }
        let size = drawn.size()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        format.preferredRange = .standard
        let square = CGRect(x: 0, y: 0, width: side, height: side)
        let image = UIGraphicsImageRenderer(size: square.size, format: format).image { _ in
            drawn.draw(at: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2))
        }
        guard let source = image.cgImage,
              let context = CGContext(data: nil, width: Self.side, height: Self.side, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                                      space: colorSpace, bitmapInfo: bitmapInfo.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        context.draw(source, in: square)
        guard let bitmap = context.data else { throw CocoaError(.fileWriteUnknown) }
        return try NSData(bytes: bitmap, length: bytesPerRow * Self.side).compressed(using: .lzfse) as Data
    }
}
