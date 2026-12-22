import UIKit
import KeyboardCore

/// The skin tones of one emoji in a bubble above it (or below). The finger that opened it can slide onto a
/// tone and let go; lifted where it was, the bubble stays for a tap. It covers the whole panel, so
/// a tap anywhere else closes it.
final class EmojiTonePicker: UIView {
    var onPick: ((String) -> Void)?
    var onCancel: (() -> Void)?

    private let options: [String]
    private let bubble = UIView()
    private var labels: [UILabel] = []
    private var highlighted: Int?
    private let theme: KeyboardTheme
    private static let padding: CGFloat = 6

    /// The emoji without a tone and its five tones share a row. With two people the tones form a
    /// square – rows for the first person, columns for the second – below the one without.
    init(emoji: EmojiCatalogue.Emoji, selected: String, above cell: CGRect, theme: KeyboardTheme, in bounds: CGRect) {
        options = [emoji.text] + emoji.tones
        self.theme = theme
        super.init(frame: bounds)
        let isSquare = emoji.tones.count > 5
        let columns = isSquare ? 5 : options.count
        let rows = isSquare ? 1 + (emoji.tones.count + 4) / 5 : 1
        let side = min(42, (bounds.height - Self.padding * 2 - 4) / CGFloat(rows), (bounds.width - Self.padding * 2 - 8) / CGFloat(columns)).rounded(.down)
        let size = CGSize(width: side * CGFloat(columns) + Self.padding * 2, height: side * CGFloat(rows) + Self.padding * 2)
        let x = min(max(cell.midX - size.width / 2, 4), bounds.width - size.width - 4)
        // Below where there is no room above, so it doesn't open under the finger.
        let above = cell.minY - size.height - 4, below = cell.maxY + 4
        let y = above < 2 && below + size.height <= bounds.height - 2 ? below : max(above, 2)
        bubble.frame = CGRect(origin: CGPoint(x: x, y: min(y, bounds.height - size.height - 2)), size: size)
        bubble.backgroundColor = theme.popupBackground
        bubble.layer.cornerRadius = 12
        bubble.layer.cornerCurve = .continuous
        bubble.layer.borderColor = theme.popupRim.cgColor
        bubble.layer.borderWidth = 0.5
        bubble.layer.shadowColor = UIColor.black.cgColor
        bubble.layer.shadowOpacity = theme.isDark ? 0.55 : 0.22
        bubble.layer.shadowRadius = 8
        bubble.layer.shadowOffset = CGSize(width: 0, height: 2)
        addSubview(bubble)
        for (i, option) in options.enumerated() {
            let label = UILabel()
            label.text = option
            label.textAlignment = .center
            label.font = .systemFont(ofSize: (side * 0.8).rounded(.down))
            label.adjustsFontSizeToFitWidth = true
            label.layer.cornerRadius = 8
            label.layer.masksToBounds = true
            label.isAccessibilityElement = true
            label.accessibilityTraits = .button
            let column = isSquare ? (i == 0 ? 2 : (i - 1) % 5) : i, row = isSquare && i > 0 ? 1 + (i - 1) / 5 : 0
            label.frame = CGRect(x: Self.padding + CGFloat(column) * side, y: Self.padding + CGFloat(row) * side, width: side, height: side)
            if option == selected { label.backgroundColor = theme.suggestionHighlight }
            bubble.addSubview(label)
            labels.append(label)
        }
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
        accessibilityViewIsModal = true
    }

    required init?(coder: NSCoder) { fatalError() }

    private func option(at point: CGPoint) -> Int? {
        let p = convert(point, to: bubble)
        return labels.firstIndex { $0.frame.contains(p) }
    }

    func fingerMoved(to point: CGPoint) {
        let new = option(at: point)
        guard new != highlighted else { return }
        if let highlighted { labels[highlighted].backgroundColor = .clear }
        if let new { labels[new].backgroundColor = theme.accent }
        highlighted = new
    }

    func fingerLifted() {
        if let highlighted { onPick?(options[highlighted]) }
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        if let i = option(at: recognizer.location(in: self)) { onPick?(options[i]) } else { onCancel?() }
    }

    override func accessibilityPerformEscape() -> Bool {
        onCancel?()
        return true
    }
}
