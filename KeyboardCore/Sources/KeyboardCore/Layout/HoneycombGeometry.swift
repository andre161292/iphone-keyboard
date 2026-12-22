import Foundation
import CoreGraphics

/// Places a honeycomb layout. The edge between two rows is a zigzag both share: the points of one
/// row reach into the notches of the other. A key one cell wide is a hexagon standing on its
/// point; a wider one follows the same zigzag, so nothing is left open between them.
///
/// The corners are the 120° of a regular hexagon. The upright sides are as long as the height
/// asks for, because regular cells would leave a phone keyboard far too low.
struct HoneycombGeometry {
    let keyFrames: [KeyFrame]
    /// Cell width and distance between two rows of ordinary height.
    let pitchX: CGFloat
    let pitchY: CGFloat
    /// Gap between two caps, the same in every direction.
    let gap: CGFloat

    init(layout: KeyboardLayout, size: CGSize, metrics: KeyboardGeometry.Metrics, splitGap: CGFloat) {
        let usableWidth = size.width - metrics.sideInset * 2 - splitGap
        let usableHeight = size.height - metrics.topInset - metrics.bottomInset
        let rowCount = layout.rows.reduce(CGFloat(0)) { $0 + $1.heightFactor }
        let pitch = usableWidth / layout.columns
        // Height of the slanted part: 30° from the horizontal, flatter where the rows are low.
        let tip = min(pitch / 2 * CGFloat(3).squareRoot() / 3, usableHeight * 0.45 / (rowCount + 0.45))
        let fullPitch = (usableHeight - tip) / rowCount
        let gap = metrics.horizontalGap * 0.8
        let slope = tip / (pitch / 2)
        // Moves the slanted edges as far apart as the upright ones.
        let inset = gap / 2 * (1 + slope * slope).squareRoot()
        let middle = metrics.sideInset + usableWidth / 2

        var frames: [KeyFrame] = []
        var nextY = metrics.topInset
        for (index, row) in layout.rows.enumerated() {
            let y = nextY, rowPitch = fullPitch * row.heightFactor
            nextY += rowPitch
            let fixed = row.keys.reduce(CGFloat(0)) { $0 + ($1.action == .space ? 0 : $1.width) }
            let spaceWidth = max(1, layout.columns - row.leadingInset - fixed)
            var x = metrics.sideInset + row.leadingInset * pitch
            var cells: [(key: Key, cap: CGRect)] = []
            for key in row.keys {
                let width = (key.action == .space ? spaceWidth : key.width) * pitch
                cells.append((key, CGRect(x: x, y: y, width: width, height: rowPitch + tip)))
                x += width
            }
            if splitGap > 0 { cells = KeyboardGeometry.split(cells, at: middle, gap: splitGap, keyGap: 0, unit: pitch) }

            // Notches sit on whole cells in one row and on halves in the next.
            let phase: CGFloat = (layout.rows.count - 1 - index) % 2 == 0 ? 0.5 : 0
            for (i, (key, cell)) in cells.enumerated() {
                let shift = splitGap > 0 && cell.midX > middle ? splitGap : 0
                let edge = Zigzag(notch: metrics.sideInset + phase * pitch + shift, pitch: pitch, height: tip)
                let left = cell.minX + gap / 2, right = cell.maxX - gap / 2
                let corners = [left] + edge.corners(between: left, and: right) + [right]
                let upper: [CGPoint] = corners.map { CGPoint(x: $0, y: y + edge.depth(at: $0) + inset) }
                let bottom = y + rowPitch + tip - inset
                let lower: [CGPoint] = corners.reversed().map { CGPoint(x: $0, y: bottom - edge.depth(at: $0)) }
                let hitLeft = i == 0 ? 0 : (cells[i - 1].cap.maxX + cell.minX) / 2
                let hitRight = i == cells.count - 1 ? size.width : (cell.maxX + cells[i + 1].cap.minX) / 2
                frames.append(KeyFrame(
                    key: key,
                    frame: CGRect(x: left, y: y + inset, width: right - left, height: rowPitch + tip - inset * 2),
                    hitFrame: CGRect(x: hitLeft, y: y, width: hitRight - hitLeft, height: rowPitch + tip).integral,
                    outline: upper + lower,
                    tip: tip * (1 - gap / pitch)))
            }
        }
        keyFrames = frames
        pitchX = pitch
        pitchY = fullPitch
        self.gap = gap
    }

    /// The upper edge of a row: 0 at the points, `height` in the notches between two cells. The
    /// lower edge is the same turned over.
    private struct Zigzag {
        /// Where one of the notches is.
        let notch: CGFloat
        let pitch: CGFloat
        let height: CGFloat

        func depth(at x: CGFloat) -> CGFloat {
            let cell = (x - notch) / pitch
            return abs(cell - cell.rounded(.down) - 0.5) * 2 * height
        }

        func corners(between left: CGFloat, and right: CGFloat) -> [CGFloat] {
            let half = pitch / 2
            let first = Int(((left + 0.5 - notch) / half).rounded(.up)), last = Int(((right - 0.5 - notch) / half).rounded(.down))
            return first <= last ? (first...last).map { notch + CGFloat($0) * half } : []
        }
    }
}

extension KeyFrame {
    /// The cap's shape with rounded corners, relative to `frame`'s origin; nil for the ordinary
    /// rounded rectangle.
    public func capPath(cornerRadius: CGFloat) -> CGPath? {
        guard outline.count > 2, let last = outline.last else { return nil }
        let points = outline.map { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) }
        let shortest = zip(outline, outline.dropFirst() + [outline[0]]).map { hypot($0.x - $1.x, $0.y - $1.y) }.min() ?? 0
        let radius = min(cornerRadius, shortest * 0.5)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: (last.x + outline[0].x) / 2 - frame.minX, y: (last.y + outline[0].y) / 2 - frame.minY))
        for (i, point) in points.enumerated() {
            path.addArc(tangent1End: point, tangent2End: points[(i + 1) % points.count], radius: radius)
        }
        path.closeSubpath()
        return path
    }

    /// Distance from `point` to the visible cap, 0 on it.
    func distance(to point: CGPoint) -> CGFloat {
        var inside = false
        var nearest = CGFloat.infinity
        var a = outline[outline.count - 1]
        for b in outline {
            if (a.y > point.y) != (b.y > point.y), point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            let dx = b.x - a.x, dy = b.y - a.y
            let length = dx * dx + dy * dy
            let t = length > 0 ? min(max(((point.x - a.x) * dx + (point.y - a.y) * dy) / length, 0), 1) : 0
            nearest = min(nearest, hypot(point.x - a.x - t * dx, point.y - a.y - t * dy))
            a = b
        }
        return inside ? 0 : nearest
    }
}
