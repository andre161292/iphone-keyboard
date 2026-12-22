import Foundation
import CoreGraphics

/// Puts the keys of a layout on a honeycomb (`KeyArrangement.honeycomb`). The order stays that of
/// the layout family; every key is a whole number of cells wide, except where a row has to end
/// flush with the edge of the keyboard. Neighbouring rows are offset by half a cell throughout,
/// counted from the bottom row (see `HoneycombGeometry`).
enum HoneycombArrangement {
    static func apply(to layout: KeyboardLayout, numberRow: Bool) -> KeyboardLayout {
        // The digit block and the numeric pads stay a grid.
        guard KeyboardGeometry.splits(layout.layer) else { return layout }
        let addsDigits = numberRow && layout.layer == .letters
        var digits = KeyRow(LayoutParts.digitRow, leadingInset: 0.5)
        digits.heightFactor = LayoutParts.numberRowHeight
        var rows = layout.rows
        rows[0].trailingInset = 0
        rows[1].leadingInset = 0.5
        rows[1].trailingInset = 0
        var columns = max(CGFloat(rows[0].keys.count), CGFloat(rows[1].keys.count) + 0.5)
        if addsDigits { columns = max(columns, CGFloat(digits.keys.count) + 0.5) }
        rows[2] = flankedRow(rows[2], columns: columns)
        rows[3] = bottomRow(rows[3], columns: columns)
        if addsDigits { rows.insert(digits, at: 0) }
        return KeyboardLayout(layer: layout.layer, rows: rows, columns: columns, isHoneycomb: true)
    }

    /// The keys between shift / #+= and backspace start on a whole cell, as near to the middle as
    /// that allows; backspace takes what is left.
    private static func flankedRow(_ row: KeyRow, columns: CGFloat) -> KeyRow {
        let middle = row.keys.dropFirst().dropLast().map { $0.resized(1) }
        let free = columns - CGFloat(middle.count)
        let left = max(1, (free / 2 - 0.5).rounded(.up))
        return KeyRow([row.keys[0].resized(left)] + middle + [row.keys[row.keys.count - 1].resized(free - left)])
    }

    /// The bottom row is half a cell off the one above, so the first key ends on a half.
    private static func bottomRow(_ row: KeyRow, columns: CGFloat) -> KeyRow {
        let endsOnAHalf = columns != columns.rounded(.down)
        return KeyRow(row.keys.map { key in
            switch key.action {
            case .switchLayer: return key.resized(1.5)
            case .newline: return key.resized(endsOnAHalf ? 2 : 1.5)
            default: return key.resized(1)      // the space bar takes the rest
            }
        })
    }
}
