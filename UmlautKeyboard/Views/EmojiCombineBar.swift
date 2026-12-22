import UIKit
import KeyboardCore

/// Joins several emoji into one Unicode sequence: the parts picked so far, what comes out of them,
/// and below that the emoji they could still become. Only some combinations have a picture of their
/// own; the others show up as separate emoji, which the preview and the line under the parts say
/// before anything is typed.
final class EmojiCombineBar: UIView {
    static let fullHeight: CGFloat = 80
    static let lowHeight: CGFloat = 44

    /// The text, and whether it is drawn as a single emoji.
    var onInsert: ((String, Bool) -> Void)?
    var onCancel: (() -> Void)?
    var parts: [String] = [] { didSet { update() } }

    private let catalogue: EmojiCatalogue
    private let canDraw: (String) -> Bool
    private var theme: KeyboardTheme
    private let cancelButton = UIButton(type: .system)
    private let partsLabel = UILabel()
    private let statusLabel = UILabel()
    private let previewLabel = UILabel()
    private let insertButton = UIButton(type: .system)
    private let matches = UIScrollView()
    private(set) var result: (text: String, isOneEmoji: Bool) = ("", false)

    init(catalogue: EmojiCatalogue, canDraw: @escaping (String) -> Bool, theme: KeyboardTheme) {
        self.catalogue = catalogue
        self.canDraw = canDraw
        self.theme = theme
        super.init(frame: .zero)
        clipsToBounds = true
        cancelButton.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)), for: .normal)
        cancelButton.accessibilityLabel = "Kombinieren beenden"
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        partsLabel.font = .systemFont(ofSize: 20)
        partsLabel.adjustsFontSizeToFitWidth = true
        partsLabel.minimumScaleFactor = 0.5
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.adjustsFontSizeToFitWidth = true
        statusLabel.minimumScaleFactor = 0.8
        previewLabel.font = .systemFont(ofSize: 32)
        previewLabel.textAlignment = .center
        previewLabel.adjustsFontSizeToFitWidth = true
        previewLabel.minimumScaleFactor = 0.3
        previewLabel.accessibilityIdentifier = "emoji-combine-preview"
        insertButton.setTitle("Einfügen", for: .normal)
        insertButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        insertButton.layer.cornerRadius = 8
        insertButton.layer.cornerCurve = .continuous
        insertButton.accessibilityIdentifier = "emoji-combine-insert"
        insertButton.addTarget(self, action: #selector(insertTapped), for: .touchUpInside)
        matches.showsHorizontalScrollIndicator = false
        matches.hideEdgeEffects()
        [cancelButton, partsLabel, statusLabel, previewLabel, insertButton, matches].forEach(addSubview)
        apply(theme: theme)
        update()
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(theme: KeyboardTheme) {
        self.theme = theme
        cancelButton.tintColor = theme.functionKeyText.withAlphaComponent(0.8)
        partsLabel.textColor = theme.keyText
        insertButton.backgroundColor = theme.accent
        insertButton.setTitleColor(theme.onAccent, for: .normal)
        update()
    }

    private func update() {
        let combined = catalogue.combine(parts)
        result = (combined.text, parts.count > 1 && (combined.isKnown || canDraw(combined.text)))
        partsLabel.text = parts.joined(separator: " + ")
        previewLabel.text = parts.count > 1 ? combined.text : ""
        previewLabel.accessibilityLabel = parts.count > 1 ? "Vorschau: \(combined.text)" : "Noch keine Vorschau"
        switch parts.count {
        case 0: statusLabel.text = "Wähle mehrere Emojis aus."
        case 1: statusLabel.text = "Wähle ein weiteres Emoji."
        default: statusLabel.text = result.isOneEmoji ? "Ergibt ein Emoji" : "Kein gemeinsames Bild – erscheint getrennt"
        }
        statusLabel.textColor = result.isOneEmoji ? theme.accent : theme.hintText
        insertButton.isEnabled = parts.count > 1
        insertButton.alpha = insertButton.isEnabled ? 1 : 0.4

        matches.subviews.filter { $0 is UIButton }.forEach { $0.removeFromSuperview() }
        for text in catalogue.combinations(with: parts, limit: 40) {
            let b = UIButton(type: .custom)
            b.setTitle(text, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 25)
            b.addTarget(self, action: #selector(matchTapped(_:)), for: .touchUpInside)
            matches.addSubview(b)
        }
        matches.contentOffset = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let row = Self.lowHeight
        cancelButton.frame = CGRect(x: 2, y: 0, width: 38, height: row)
        insertButton.frame = CGRect(x: bounds.width - 86, y: 7, width: 80, height: row - 14)
        previewLabel.frame = CGRect(x: insertButton.frame.minX - 66, y: 0, width: 60, height: row)
        let textWidth = max(0, previewLabel.frame.minX - 46)
        partsLabel.frame = CGRect(x: 42, y: 3, width: textWidth, height: 24)
        statusLabel.frame = CGRect(x: 42, y: 27, width: textWidth, height: 14)
        matches.isHidden = bounds.height < Self.fullHeight
        matches.frame = CGRect(x: 0, y: row, width: bounds.width, height: Self.fullHeight - row)
        let buttons = matches.subviews.filter { $0 is UIButton }
        for (i, b) in buttons.enumerated() { b.frame = CGRect(x: 8 + CGFloat(i) * 38, y: 0, width: 38, height: matches.frame.height) }
        matches.contentSize = CGSize(width: 16 + CGFloat(buttons.count) * 38, height: matches.frame.height)
    }

    @objc private func cancelTapped() { onCancel?() }
    @objc private func insertTapped() { if parts.count > 1 { onInsert?(result.text, result.isOneEmoji) } }
    @objc private func matchTapped(_ sender: UIButton) { if let text = sender.title(for: .normal) { onInsert?(text, true) } }
}
