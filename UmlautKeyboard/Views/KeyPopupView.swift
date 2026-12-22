import UIKit
import KeyboardCore

/// The bubble that appears above a key: a magnified preview on tap, or a row of alternates on
/// long-press. Drawn as a single shape (bubble + stem) like the system keyboard, and popped in
/// with a small spring from the key it belongs to.
final class KeyPopupView: UIView {
    private let shape = CAShapeLayer()
    private let rim = CAShapeLayer()
    private var labels: [UILabel] = []
    private(set) var options: [String] = []
    private(set) var selectedIndex = 0
    private var theme: KeyboardTheme
    private var keyFrame: CGRect = .zero
    private var isExpanded = false
    private var optionWidth: CGFloat = 0
    private var bubbleRect: CGRect = .zero
    /// A honeycomb key ends in a point this far below `keyFrame`; the outline covers it too.
    private var keyTip: CGFloat = 0
    private var isShowing = false

    /// Option that is drawn as a gear instead of text (the settings entry on the period key).
    /// A private-use character, so it can never collide with something a key types.
    static let settingsOption = "\u{E000}settings"
    private static let settingsImage = UIImage(systemName: "gearshape")

    /// Corner radius of the bubble.
    private static let bubbleRadius: CGFloat = 11
    /// How far the shoulders flare out from the stem into the bubble's bottom edge.
    private static let stemShoulder: CGFloat = 6
    /// Horizontal padding between the bubble's edge and the option cells. It is exactly the room a
    /// shoulder plus a corner needs, so an option cell sitting flush against the key gives a stem
    /// with vertical sides.
    private static let sidePadding = bubbleRadius + stemShoulder

    init(theme: KeyboardTheme) {
        self.theme = theme
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.addSublayer(shape)
        layer.addSublayer(rim)
        shape.fillColor = theme.popupBackground.cgColor
        shape.shadowColor = UIColor.black.cgColor
        shape.shadowOpacity = theme.isDark ? 0.55 : 0.22
        shape.shadowRadius = 6
        shape.shadowOffset = CGSize(width: 0, height: 2)
        rim.fillColor = nil
        rim.lineWidth = 1
        rim.strokeColor = theme.popupRim.cgColor
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The bubble is drawn over neighbouring keys (and over the grid as a whole, since its frame
    /// covers the grid). It must never own a touch: whatever is tapped while it is up belongs to
    /// the key underneath, so the next keystroke is not swallowed.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }

    /// `options` holds the row next to the key first, then the one above it (if any), each from
    /// left to right.
    private var lowerCount = 0
    private var growsLeft = false
    private var hasTwoRows: Bool { lowerCount < options.count }
    private var columnCount: Int { max(lowerCount, options.count - lowerCount) }

    /// The column a row begins in: the shorter row leaves its gap at the end away from the key.
    private func firstColumn(upper: Bool) -> Int {
        growsLeft ? columnCount - (upper ? options.count - lowerCount : lowerCount) : 0
    }

    /// Gap between the bubble and the key it grows out of.
    private static let stemHeight: CGFloat = 7

    /// How far a bubble without enough room above may reach down over its key. The outline covers
    /// the key anyway, so nothing more is hidden, and the stem still has room to form.
    private static let maxKeyOverlap: CGFloat = 12

    /// Where the bubble sits vertically: a little taller than the key, but never above
    /// `container`'s top, because the keyboard cannot draw above its own view. In the top row it
    /// first moves down over the key and only then gets shorter.
    static func bubbleSpan(for keyFrame: CGRect, in container: CGRect) -> (y: CGFloat, height: CGFloat) {
        let wanted = keyFrame.height * 1.15
        let room = keyFrame.minY - stemHeight - (container.minY + 2)
        let height = max(min(wanted, room + maxKeyOverlap), min(wanted, 30))
        let overlap = min(max(height - room, 0), maxKeyOverlap)
        return (keyFrame.minY - stemHeight + overlap - height, height)
    }

    /// Shows a single magnified character above `keyFrame` (coordinates in the superview).
    func showPreview(text: String, keyFrame: CGRect, keyTip: CGFloat = 0, in container: CGRect) {
        self.keyTip = keyTip
        isExpanded = false
        self.keyFrame = keyFrame
        options = [text]
        selectedIndex = 0
        let w = max(keyFrame.width * 1.6, 48)
        let (y, h) = Self.bubbleSpan(for: keyFrame, in: container)
        var x = keyFrame.midX - w / 2
        x = min(max(x, container.minX + 2), container.maxX - w - 2)
        bubbleRect = CGRect(x: x, y: y, width: w, height: h)
        rebuildLabels(fontSize: min(34, h * 0.62))
        layoutBubble()
        present()
    }

    /// Shows alternates in a row; `preferLeft` puts the extra options toward the left edge for keys on the right side.
    /// With `lowerRowCount` only that many stay in the row next to the key and the rest form a
    /// second one above; both start at the key.
    func showAlternates(_ alternates: [String], keyFrame: CGRect, keyTip: CGFloat = 0, in container: CGRect, preferLeft: Bool,
                        lowerRowCount: Int? = nil) {
        self.keyTip = keyTip
        isExpanded = true
        self.keyFrame = keyFrame
        options = alternates
        selectedIndex = 0
        optionWidth = max(keyFrame.width * 1.1, 38)
        let pad = Self.sidePadding
        lowerCount = min(max(lowerRowCount ?? alternates.count, 1), alternates.count)
        growsLeft = preferLeft
        // A long row gets narrower cells rather than moving away from the key: the option
        // selected first has to stay under the finger.
        let reach = preferLeft ? keyFrame.maxX - container.minX : container.maxX - keyFrame.minX
        optionWidth = min(optionWidth, max((reach - pad - 2) / CGFloat(columnCount), 24))
        // What still doesn't fit on that side goes to the other side of the key, nearest first.
        let fitting = hasTwoRows ? columnCount : min(max(Int((reach - pad - 2) / optionWidth + 0.001), 1), columnCount)
        let w = optionWidth * CGFloat(columnCount) + pad * 2
        var (y, h) = Self.bubbleSpan(for: keyFrame, in: container)
        let fontSize = min(24, h * 0.5)
        if hasTwoRows {
            let second = h - 8
            y -= second
            h += second
        }
        // The cell nearest the key lines up with the key itself, so the stem grows straight out of it.
        var x = preferLeft ? keyFrame.maxX - pad - optionWidth * CGFloat(fitting) : keyFrame.minX - pad - optionWidth * CGFloat(columnCount - fitting)
        x = min(max(x, container.minX + 2), container.maxX - w - 2)
        if fitting < columnCount {
            let near = Array(alternates.prefix(fitting)), far = Array(alternates.dropFirst(fitting))
            options = preferLeft ? Array(near.reversed()) + far : Array(far.reversed()) + near
            selectedIndex = preferLeft ? fitting - 1 : far.count
        } else if preferLeft {
            options = Array(alternates.prefix(lowerCount).reversed()) + Array(alternates.dropFirst(lowerCount).reversed())
            selectedIndex = lowerCount - 1
        }
        bubbleRect = CGRect(x: x, y: y, width: w, height: h)
        rebuildLabels(fontSize: fontSize)
        layoutBubble()
        present()
    }

    /// Updates the highlighted alternate for a finger at `point` (superview coordinates).
    /// Returns true if the selection changed.
    @discardableResult
    func select(at point: CGPoint) -> Bool {
        guard isExpanded, options.count > 1 else { return false }
        let rel = point.x - bubbleRect.minX - Self.sidePadding
        let column = Int(floor(rel / optionWidth))
        let upper = hasTwoRows && point.y < bubbleRect.midY
        let row = upper ? lowerCount..<options.count : 0..<lowerCount
        let idx = row.lowerBound + max(0, min(row.count - 1, column - firstColumn(upper: upper)))
        guard idx != selectedIndex else { return false }
        selectedIndex = idx
        updateHighlights()
        return true
    }

    var selectedOption: String? { options.indices.contains(selectedIndex) ? options[selectedIndex] : nil }

    /// The bubble-and-stem outline, so tests can check the shape is well formed.
    var outlinePath: CGPath? { shape.path }

    /// The y the bubble's bottom edge and the stem's shoulders share.
    var stemTop: CGFloat { bubbleRect.maxY }

    func hide() {
        guard isShowing else { return }
        isShowing = false
        options = []
        UIView.animate(withDuration: 0.1, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseIn]) {
            self.alpha = 0
        } completion: { _ in
            if !self.isShowing { self.isHidden = true }
        }
    }

    // MARK: Presentation

    /// Scales the bubble up from the key it grows out of: a quick, springy pop like the system.
    private func present() {
        let wasShowing = isShowing
        isShowing = true
        isHidden = false
        layer.removeAllAnimations()
        // Anchor the scale at the key's bottom centre without moving the view.
        let anchor = CGPoint(x: bounds.width > 0 ? keyFrame.midX / bounds.width : 0.5,
                             y: bounds.height > 0 ? keyFrame.maxY / bounds.height : 1)
        let f = frame
        layer.anchorPoint = anchor
        frame = f
        if wasShowing {
            // Sliding from key to key: keep the bubble fully visible, no re-pop.
            transform = .identity
            alpha = 1
            return
        }
        transform = CGAffineTransform(scaleX: 0.7, y: 0.6)
        alpha = 0
        UIView.animate(withDuration: 0.26, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 4,
                       options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.transform = .identity
        }
        UIView.animate(withDuration: 0.06, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.alpha = 1
        }
    }

    /// Labels are kept and retitled: the preview shows on every letter tap, and creating a
    /// label per tap is work the main thread does not need between two fast touches.
    private func rebuildLabels(fontSize: CGFloat) {
        while labels.count > options.count { labels.removeLast().removeFromSuperview() }
        while labels.count < options.count {
            let l = UILabel()
            l.textAlignment = .center
            l.adjustsFontSizeToFitWidth = true
            l.minimumScaleFactor = 0.5
            l.layer.cornerRadius = 7
            l.layer.cornerCurve = .continuous
            l.layer.masksToBounds = true
            addSubview(l)
            labels.append(l)
        }
        let font = UIFont.systemFont(ofSize: fontSize, weight: .regular)
        for (l, text) in zip(labels, options) {
            if l.font != font { l.font = font }
            if text != Self.settingsOption { l.text = Key.displayed(text) }
        }
        updateHighlights()
    }

    private func updateHighlights() {
        // Hiding clears the options but keeps the labels for the next tap.
        for (i, (l, option)) in zip(labels, options).enumerated() {
            let selected = isExpanded && i == selectedIndex
            let color = selected ? theme.onAccent : theme.keyText
            l.backgroundColor = selected ? theme.accent : .clear
            l.textColor = color
            if option == Self.settingsOption { l.attributedText = Self.gear(color: color, font: l.font) }
        }
    }

    /// The gear as an inline image, sized and coloured like the text options around it.
    private static func gear(color: UIColor, font: UIFont) -> NSAttributedString {
        let attachment = NSTextAttachment()
        let config = UIImage.SymbolConfiguration(pointSize: font.pointSize * 0.85, weight: .regular)
        attachment.image = settingsImage?.withConfiguration(config).withTintColor(color, renderingMode: .alwaysOriginal)
        if let size = attachment.image?.size {
            attachment.bounds = CGRect(x: 0, y: (font.capHeight - size.height) / 2, width: size.width, height: size.height)
        }
        return NSAttributedString(attachment: attachment)
    }

    private func layoutBubble() {
        let r = Self.bubbleRadius
        let path = UIBezierPath()
        let b = bubbleRect
        let k = keyFrame
        let kr = theme.cornerRadius
        let stemTop = b.maxY
        // Bubble
        path.move(to: CGPoint(x: b.minX + r, y: b.minY))
        path.addLine(to: CGPoint(x: b.maxX - r, y: b.minY))
        path.addQuadCurve(to: CGPoint(x: b.maxX, y: b.minY + r), controlPoint: CGPoint(x: b.maxX, y: b.minY))
        path.addLine(to: CGPoint(x: b.maxX, y: stemTop - r))
        path.addQuadCurve(to: CGPoint(x: b.maxX - r, y: stemTop), controlPoint: CGPoint(x: b.maxX, y: stemTop))
        // Stem down to the key. The shoulders flare out from the stem into the bubble's bottom
        // edge, so they have to sit inside the straight part of it: if a shoulder were allowed
        // past a corner the path would double back on itself and the bubble would draw notched.
        let shoulder = Self.stemShoulder
        var innerLeft = b.minX + r + shoulder
        var innerRight = b.maxX - r - shoulder
        if innerLeft > innerRight { innerLeft = b.midX; innerRight = b.midX }
        var stemLeft = min(max(k.minX, innerLeft), innerRight)
        let stemRight = max(min(k.maxX, innerRight), innerLeft)
        if stemLeft > stemRight { stemLeft = stemRight }
        path.addLine(to: CGPoint(x: stemRight + shoulder, y: stemTop))
        path.addQuadCurve(to: CGPoint(x: stemRight, y: stemTop + 8), controlPoint: CGPoint(x: stemRight, y: stemTop))
        if keyTip > 0 {
            path.addLine(to: CGPoint(x: k.maxX, y: k.maxY))
            path.addLine(to: CGPoint(x: k.midX, y: k.maxY + keyTip))
            path.addLine(to: CGPoint(x: k.minX, y: k.maxY))
        } else {
            path.addLine(to: CGPoint(x: k.maxX, y: k.maxY - kr))
            path.addQuadCurve(to: CGPoint(x: k.maxX - kr, y: k.maxY), controlPoint: CGPoint(x: k.maxX, y: k.maxY))
            path.addLine(to: CGPoint(x: k.minX + kr, y: k.maxY))
            path.addQuadCurve(to: CGPoint(x: k.minX, y: k.maxY - kr), controlPoint: CGPoint(x: k.minX, y: k.maxY))
        }
        path.addLine(to: CGPoint(x: stemLeft, y: stemTop + 8))
        path.addQuadCurve(to: CGPoint(x: stemLeft - shoulder, y: stemTop), controlPoint: CGPoint(x: stemLeft, y: stemTop))
        path.addLine(to: CGPoint(x: b.minX + r, y: stemTop))
        path.addQuadCurve(to: CGPoint(x: b.minX, y: stemTop - r), controlPoint: CGPoint(x: b.minX, y: stemTop))
        path.addLine(to: CGPoint(x: b.minX, y: b.minY + r))
        path.addQuadCurve(to: CGPoint(x: b.minX + r, y: b.minY), controlPoint: CGPoint(x: b.minX, y: b.minY))
        path.close()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.path = path.cgPath
        shape.shadowPath = path.cgPath
        shape.fillColor = theme.popupBackground.cgColor
        rim.path = path.cgPath
        CATransaction.commit()

        if isExpanded {
            for (i, l) in labels.enumerated() {
                let upper = i >= lowerCount
                let column = firstColumn(upper: upper) + (upper ? i - lowerCount : i)
                let height = (b.height - 8) / (hasTwoRows ? 2 : 1)
                l.frame = CGRect(x: b.minX + Self.sidePadding + CGFloat(column) * optionWidth,
                                 y: b.minY + 4 + (hasTwoRows && !upper ? height : 0), width: optionWidth, height: height)
            }
        } else {
            labels.first?.frame = b.insetBy(dx: 2, dy: 2)
        }
    }

    func apply(theme: KeyboardTheme) {
        self.theme = theme
        shape.fillColor = theme.popupBackground.cgColor
        shape.shadowOpacity = theme.isDark ? 0.55 : 0.22
        rim.strokeColor = theme.popupRim.cgColor
        updateHighlights()
    }
}
