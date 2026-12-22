import Foundation
import CoreGraphics

/// Offsets the rows of a layout against each other like on an ordinary keyboard
/// (`KeyArrangement.staggered`). No key is added or removed: ü/ö/ä, comma and period stay
/// where the layout family puts them.
enum StaggeredArrangement {
    /// How far the home row sits to the right of the top row, in letter keys.
    static let rowOffset: CGFloat = 0.5
    /// Extra gap between shift / backspace and the keys in the middle, in letter keys
    /// (measured on Apple's iOS 27 keyboard).
    static let flankGap: CGFloat = 0.2

    /// `compactShift`: shift is only as wide as it takes for the bottom letters to start right
    /// below the second key of the home row (y below s), and backspace takes the rest. Without it
    /// both are equally wide. Rows of ten letters come out the same either way.
    static func apply(to layout: KeyboardLayout, compactShift: Bool = false) -> KeyboardLayout {
        // The numeric pads are a grid on every keyboard.
        guard KeyboardGeometry.splits(layout.layer) else { return layout }
        var rows = layout.rows
        var columns = layout.columns
        // Rows of ten and nine letters are offset already; the two rows of eleven with ü/ö/ä
        // need half a key more width for it.
        if layout.layer == .letters, rows[1].leadingInset == 0 {
            rows[0].trailingInset = rowOffset
            rows[1].leadingInset = rowOffset
            columns += rowOffset
        }
        let start: CGFloat? = compactShift && layout.layer == .letters ? rows[1].leadingInset + 1 : nil
        rows = rows.map { $0.stretchesFlankKeys ? spread($0, columns: columns, start: start) : $0 }
        return KeyboardLayout(layer: layout.layer, rows: rows, columns: columns)
    }

    /// Shift / #+= and backspace at the edges, a wider gap between them and the keys in the middle.
    /// The middle begins at `start`, or is centred.
    private static func spread(_ row: KeyRow, columns: CGFloat, start: CGFloat?) -> KeyRow {
        let middle = row.keys.dropFirst().dropLast().reduce(0) { $0 + $1.width }
        let left = start ?? (columns - middle) / 2
        let last = row.keys.count - 1
        var result = row
        result.keys[0] = row.keys[0].resized(left - flankGap)
        result.keys[last] = row.keys[last].resized(columns - left - middle - flankGap)
        result.stretchesFlankKeys = false
        result.spreadsFlankKeys = true
        return result
    }
}
