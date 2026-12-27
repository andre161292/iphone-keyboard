import UIKit
import KeyboardCore

/// Sits above the keys while emoji are searched: the field, and what was found for it. The field
/// is drawn, not a real one: a keyboard can't type into itself, the keys reach it through
/// `SearchText`.
final class EmojiSearchBar: UIView, UICollectionViewDataSource, UICollectionViewDelegate, UIGestureRecognizerDelegate {
    /// Field and results in a row each, or side by side where height is short.
    static let fullHeight: CGFloat = 86
    static let lowHeight: CGFloat = 44

    var onBack: (() -> Void)?
    var onClear: (() -> Void)?
    var onPick: ((String) -> Void)?
    /// An emoji with skin tones is being held; its cell in this view's coordinates.
    var onHold: ((UILongPressGestureRecognizer, _ emoji: String, _ cell: CGRect) -> Void)?
    /// Whether holding the emoji offers anything.
    var hasTones: ((String) -> Bool)?
    /// Shown instead of drawing the emoji as text.
    var picture: ((String) -> UIImage?)?

    private(set) var results: [String] = []
    private var before = ""
    private var after = ""
    private var held: (emoji: String, cell: CGRect)?
    private var theme: KeyboardTheme
    private let backButton = UIButton(type: .system)
    private let field = UIView()
    private let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
    private let label = UILabel()
    private let clearButton = UIButton(type: .system)
    private let emptyLabel = UILabel()
    private let layout = UICollectionViewFlowLayout()
    private let collection: UICollectionView

    init(theme: KeyboardTheme) {
        self.theme = theme
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.sectionInset = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        backButton.setImage(UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)), for: .normal)
        backButton.accessibilityLabel = "Zurück zu den Emojis"
        backButton.accessibilityIdentifier = "emoji-search-back"
        backButton.addTarget(self, action: #selector(backTapped), for: .touchUpInside)
        field.layer.cornerRadius = 9
        field.layer.cornerCurve = .continuous
        icon.contentMode = .scaleAspectFit
        // A long search shows its end, where the typing happens.
        label.lineBreakMode = .byTruncatingHead
        label.accessibilityIdentifier = "emoji-search-text"
        clearButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        clearButton.accessibilityLabel = "Suche leeren"
        clearButton.addTarget(self, action: #selector(clearTapped), for: .touchUpInside)
        emptyLabel.text = "Kein Emoji gefunden"
        emptyLabel.font = .systemFont(ofSize: 14)
        emptyLabel.textAlignment = .center
        emptyLabel.adjustsFontSizeToFitWidth = true
        collection.register(EmojiPanelView.EmojiCell.self, forCellWithReuseIdentifier: "cell")
        collection.dataSource = self
        collection.delegate = self
        collection.backgroundColor = .clear
        collection.showsHorizontalScrollIndicator = false
        collection.alwaysBounceHorizontal = true
        collection.hideEdgeEffects()
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(heldEmoji(_:)))
        hold.minimumPressDuration = 0.35
        hold.delegate = self
        collection.addGestureRecognizer(hold)
        [icon, label, clearButton].forEach(field.addSubview)
        [backButton, field, collection, emptyLabel].forEach(addSubview)
        apply(theme: theme)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(theme: KeyboardTheme) {
        self.theme = theme
        backButton.tintColor = theme.functionKeyText.withAlphaComponent(0.8)
        field.backgroundColor = theme.suggestionHighlight
        icon.tintColor = theme.hintText
        clearButton.tintColor = theme.hintText
        emptyLabel.textColor = theme.hintText
        showText()
        collection.reloadData()
    }

    func show(before: String, after: String) {
        self.before = before
        self.after = after
        showText()
    }

    /// `scrollsBack`: other emoji than before, so start with the best again.
    func show(results: [String], scrollsBack: Bool) {
        self.results = results
        emptyLabel.isHidden = !results.isEmpty
        collection.reloadData()
        if scrollsBack { collection.setContentOffset(.zero, animated: false) }
    }

    private func showText() {
        let font = UIFont.systemFont(ofSize: 16)
        let isEmpty = before.isEmpty && after.isEmpty
        let text = NSMutableAttributedString(string: before, attributes: [.font: font, .foregroundColor: theme.keyText])
        text.append(NSAttributedString(string: "|", attributes: [.font: font, .foregroundColor: theme.accent]))
        text.append(NSAttributedString(string: isEmpty ? "Emojis suchen" : after,
                                       attributes: [.font: font, .foregroundColor: isEmpty ? theme.hintText : theme.keyText]))
        label.attributedText = text
        label.accessibilityLabel = isEmpty ? "Emojis suchen" : before + after
        clearButton.isHidden = isEmpty
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let isLow = bounds.height < Self.fullHeight
        let row: CGFloat = isLow ? bounds.height : 42
        let fieldWidth = isLow ? (bounds.width * 0.4).rounded() - 40 : bounds.width - 48
        backButton.frame = CGRect(x: 2, y: 0, width: 38, height: row)
        field.frame = CGRect(x: 40, y: 4, width: max(0, fieldWidth), height: row - 8)
        icon.frame = CGRect(x: 8, y: (field.bounds.height - 16) / 2, width: 16, height: 16)
        clearButton.frame = CGRect(x: field.bounds.width - 34, y: 0, width: 34, height: field.bounds.height)
        label.frame = CGRect(x: 30, y: 0, width: max(0, field.bounds.width - 64), height: field.bounds.height)
        // The keys reach a little way up into this view (`KeyboardView.gridReachIntoStrip`).
        let bottom = bounds.height - (isLow ? 4 : 6)
        let frame = isLow ? CGRect(x: field.frame.maxX + 4, y: 2, width: max(0, bounds.width - field.frame.maxX - 4), height: max(1, bottom - 2))
            : CGRect(x: 0, y: row, width: bounds.width, height: max(1, bottom - row))
        if collection.frame != frame {
            layout.itemSize = CGSize(width: frame.height + 2, height: frame.height)
            collection.frame = frame
            collection.reloadData()
        }
        emptyLabel.frame = frame.insetBy(dx: 8, dy: 0)
    }

    // MARK: Actions

    @objc private func backTapped() { onBack?() }
    @objc private func clearTapped() { onClear?() }

    private func item(at point: CGPoint) -> (emoji: String, cell: CGRect)? {
        guard let indexPath = collection.indexPathForItem(at: point), results.indices.contains(indexPath.item),
              let cell = layout.layoutAttributesForItem(at: indexPath)?.frame else { return nil }
        return (results[indexPath.item], collection.convert(cell, to: self))
    }

    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer is UILongPressGestureRecognizer, recognizer.view === collection else { return super.gestureRecognizerShouldBegin(recognizer) }
        guard let item = item(at: recognizer.location(in: collection)) else { return false }
        return hasTones?(item.emoji) ?? false
    }

    @objc private func heldEmoji(_ recognizer: UILongPressGestureRecognizer) {
        if recognizer.state == .began { held = item(at: recognizer.location(in: collection)) }
        guard let held else { return }
        onHold?(recognizer, held.emoji, held.cell)
    }

    // MARK: Collection view

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { results.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath) as! EmojiPanelView.EmojiCell
        let emoji = results[indexPath.item]
        cell.show(emoji, picture: picture?(emoji), fontSize: (layout.itemSize.height * EmojiPictures.fontScale).rounded(.down))
        cell.highlightColor = theme.suggestionHighlight
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) { onPick?(results[indexPath.item]) }
}
