import UIKit
import CoreText
import KeyboardCore

protocol EmojiPanelDelegate: AnyObject {
    func emojiPanel(_ panel: EmojiPanelView, didPick emoji: String)
    func emojiPanelDidTapBackspace(_ panel: EmojiPanelView)
    func emojiPanelDidTapLetters(_ panel: EmojiPanelView)
    func emojiPanelDidTapSearch(_ panel: EmojiPanelView)
}

extension EmojiCatalogue.Category {
    var title: String {
        switch self {
        case .people: return "Smileys & Personen"
        case .nature: return "Tiere & Natur"
        case .food: return "Essen & Trinken"
        case .activity: return "Aktivität"
        case .travel: return "Reisen & Orte"
        case .objects: return "Objekte"
        case .symbols: return "Symbole"
        case .flags: return "Flaggen"
        }
    }

    var symbol: String {
        switch self {
        case .people: return "face.smiling"
        case .nature: return "pawprint"
        case .food: return "fork.knife"
        case .activity: return "soccerball"
        case .travel: return "car"
        case .objects: return "lightbulb"
        case .symbols: return "heart"
        case .flags: return "flag"
        }
    }
}

/// Emoji picker after Apple's: one long strip of emoji that scrolls sideways (or up and down, a
/// setting), the category's name above, the categories below. Holding an emoji that comes in skin
/// tones offers them; the one picked is remembered for that emoji.
final class EmojiPanelView: UIView, UICollectionViewDataSource, UICollectionViewDelegate, UIGestureRecognizerDelegate {
    private struct Section {
        let title: String
        let symbol: String
        let emoji: [String]
    }

    weak var delegate: EmojiPanelDelegate?
    private var theme: KeyboardTheme
    private let settings: KeyboardSettings
    private let catalogue = EmojiCatalogue.bundled(isSupported: EmojiPanelView.canDraw)
    private let layout = UICollectionViewFlowLayout()
    private let collection: UICollectionView
    /// Names of the categories above the sideways strip; each travels with its emoji and stops at
    /// the edge while they are on screen.
    private let titleStrip = UIView()
    private var titleLabels: [UILabel] = []
    private let categoryBar = UIStackView()
    private var categoryButtons: [UIButton] = []
    private var sections: [Section] = []
    private var tones: [String: String] = [:]
    private var selectedCategory = 0
    private var scrollsHorizontally = true
    private var fontSize: CGFloat = 30
    private let picturesFile: URL?
    /// What the cells show; until the app has drawn it they draw the emoji as text.
    private var pictures: EmojiPictures?
    /// Where each section begins along the scroll direction, known after a layout pass.
    private var sectionStarts: [CGFloat] = []
    private var tonePicker: EmojiTonePicker?
    private var deleteTimer: Timer?
    /// Shown while emoji are being combined; what is picked goes there instead of into the text.
    private var combineBar: EmojiCombineBar?
    private var combineButton: UIButton?
    /// Looks like a search field and opens the search; where height is short a button in the bar
    /// below takes its place.
    private let searchField = UIButton(type: .system)
    private var searchButton: UIButton?
    /// Loaded with the first search.
    private lazy var search = EmojiSearch.bundled(catalogue: catalogue)
    /// Called after every pick, also one that goes to the combination.
    var onPick: (() -> Void)?

    private static let titleHeight: CGFloat = 22
    private static let barHeight: CGFloat = 40
    private static let searchHeight: CGFloat = 38
    private static let edge: CGFloat = 6
    private static let favouritesLimit = 40

    init(theme: KeyboardTheme, settings: KeyboardSettings = .shared, picturesFile: URL? = EmojiPictures.sharedFile) {
        self.theme = theme
        self.picturesFile = picturesFile
        self.settings = settings
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        collection = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        collection.register(EmojiCell.self, forCellWithReuseIdentifier: "cell")
        collection.register(HeaderView.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "header")
        collection.dataSource = self
        collection.delegate = self
        collection.backgroundColor = .clear
        collection.showsVerticalScrollIndicator = false
        collection.showsHorizontalScrollIndicator = false
        collection.hideEdgeEffects()
        addSubview(collection)
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.35
        hold.delegate = self
        collection.addGestureRecognizer(hold)

        titleStrip.isUserInteractionEnabled = false
        titleStrip.clipsToBounds = true
        addSubview(titleStrip)

        searchField.accessibilityIdentifier = "emoji-search"
        searchField.addTarget(self, action: #selector(searchTapped), for: .touchUpInside)
        addSubview(searchField)

        categoryBar.axis = .horizontal
        categoryBar.distribution = .fillEqually
        categoryBar.alignment = .fill
        addSubview(categoryBar)
        refreshRecents()
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Whether the system has a picture for `emoji`: one that is too new is drawn in another font
    /// (a box), or falls apart into the emoji it is joined from.
    nonisolated static func canDraw(_ emoji: String) -> Bool {
        func measure(_ text: String) -> (width: Double, isEmoji: Bool) {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 30)]))
            let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
            let isEmoji = !runs.isEmpty && runs.allSatisfy { run in
                let attributes = CTRunGetAttributes(run) as NSDictionary
                guard let font = attributes[kCTFontAttributeName] else { return false }
                return (CTFontCopyPostScriptName(font as! CTFont) as String).contains("AppleColorEmoji")
            }
            return (CTLineGetTypographicBounds(line, nil, nil, nil), isEmoji)
        }
        let result = measure(emoji)
        return result.isEmoji && result.width < measure("😀").width * 1.5
    }

    // MARK: Content

    /// Called whenever the panel opens: picks up settings and what was used meanwhile. While it is
    /// open the favourites stay put, so nothing moves under the finger.
    func refreshRecents() {
        closeTonePicker()
        endCombining()
        scrollsHorizontally = settings.emojiScrollsHorizontally
        tones = settings.emojiTones
        pictures = EmojiPictures.load(picturesFile, unlessIn: pictures)
        let kind = settings.emojiFavourites
        let favourites = settings.emojiUsage.list(kind, limit: Self.favouritesLimit)
        sections = catalogue.categories.map { entry in
            Section(title: entry.category.title, symbol: entry.category.symbol, emoji: entry.emoji.map(\.text))
        }
        if !favourites.isEmpty { sections.insert(Section(title: kind.title, symbol: "clock", emoji: favourites), at: 0) }

        titleLabels.forEach { $0.removeFromSuperview() }
        titleLabels = sections.map { section in
            let label = UILabel()
            label.font = .systemFont(ofSize: 12, weight: .semibold)
            label.text = section.title.uppercased()
            label.sizeToFit()
            titleStrip.addSubview(label)
            return label
        }
        titleStrip.isHidden = !scrollsHorizontally
        layout.scrollDirection = scrollsHorizontally ? .horizontal : .vertical
        layout.headerReferenceSize = scrollsHorizontally ? .zero : CGSize(width: 0, height: Self.titleHeight)
        collection.alwaysBounceHorizontal = scrollsHorizontally
        collection.alwaysBounceVertical = !scrollsHorizontally
        buildCategoryBar()
        selectedCategory = 0
        apply(theme: theme)
        collection.setContentOffset(.zero, animated: false)
        setNeedsLayout()
    }

    /// The favourites show what was picked, the other sections each emoji in its remembered tone.
    private func text(at indexPath: IndexPath) -> String {
        let emoji = sections[indexPath.section].emoji[indexPath.item]
        return sections[indexPath.section].symbol == "clock" ? emoji : tones[emoji] ?? emoji
    }

    private func buildCategoryBar() {
        categoryBar.arrangedSubviews.forEach { $0.removeFromSuperview() }
        categoryButtons = []
        let abc = makeBarButton(title: "ABC", symbol: nil)
        abc.addTarget(self, action: #selector(lettersTapped), for: .touchUpInside)
        categoryBar.addArrangedSubview(abc)
        let find = makeBarButton(title: nil, symbol: "magnifyingglass")
        find.accessibilityLabel = "Emojis suchen"
        find.addTarget(self, action: #selector(searchTapped), for: .touchUpInside)
        find.isHidden = !searchField.isHidden
        categoryBar.addArrangedSubview(find)
        searchButton = find
        for (i, section) in sections.enumerated() {
            let b = makeBarButton(title: nil, symbol: section.symbol)
            b.tag = i
            b.accessibilityLabel = section.title
            b.addTarget(self, action: #selector(categoryTapped(_:)), for: .touchUpInside)
            categoryBar.addArrangedSubview(b)
            categoryButtons.append(b)
        }
        combineButton = nil
        if settings.emojiCombining {
            let b = makeBarButton(title: nil, symbol: "plus.square.on.square")
            b.accessibilityLabel = "Emojis kombinieren"
            b.accessibilityIdentifier = "emoji-combine"
            b.addTarget(self, action: #selector(combineTapped), for: .touchUpInside)
            categoryBar.addArrangedSubview(b)
            combineButton = b
        }
        let del = makeBarButton(title: nil, symbol: "delete.left")
        del.accessibilityLabel = "Löschen"
        del.addTarget(self, action: #selector(deletePressed), for: .touchDown)
        del.addTarget(self, action: #selector(deleteReleased), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        categoryBar.addArrangedSubview(del)
    }

    private func makeBarButton(title: String?, symbol: String?) -> UIButton {
        let b = UIButton(type: .system)
        if let title { b.setTitle(title, for: .normal); b.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium) }
        if let symbol { b.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .regular)), for: .normal) }
        return b
    }

    func apply(theme: KeyboardTheme) {
        self.theme = theme
        backgroundColor = .clear
        for b in categoryBar.arrangedSubviews {
            guard let b = b as? UIButton else { continue }
            b.tintColor = theme.functionKeyText.withAlphaComponent(0.8)
            b.layer.cornerCurve = .continuous
            b.layer.cornerRadius = 8
        }
        titleLabels.forEach { $0.textColor = theme.hintText }
        var field = UIButton.Configuration.plain()
        field.image = UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular))
        field.imagePadding = 6
        field.attributedTitle = AttributedString("Emojis suchen", attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 16)]))
        field.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8)
        field.baseForegroundColor = theme.hintText
        field.background.backgroundColor = theme.suggestionHighlight
        field.background.cornerRadius = 9
        searchField.configuration = field
        searchField.contentHorizontalAlignment = .leading
        combineBar?.apply(theme: theme)
        highlightCategory()
        collection.reloadData()
    }

    /// The active category gets a soft pill in the bar (first bar button is ABC, last is delete).
    private func highlightCategory() {
        for (i, b) in categoryButtons.enumerated() {
            b.backgroundColor = i == selectedCategory ? theme.suggestionHighlight : .clear
        }
        combineButton?.backgroundColor = combineBar == nil ? .clear : theme.accent
        combineButton?.tintColor = combineBar == nil ? theme.functionKeyText.withAlphaComponent(0.8) : theme.onAccent
    }

    // MARK: Layout

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    /// Rows (sideways) or columns of square cells that fill `length`, as near to `ideal` as that
    /// allows, with nothing between them.
    static func cells(filling length: CGFloat, ideal: CGFloat) -> (count: Int, side: CGFloat) {
        let count = max(1, Int((length / ideal).rounded()))
        return (count, max(1, (length / CGFloat(count)).rounded(.down)))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let insets = safeAreaInsets
        let width = max(0, bounds.width - insets.left - insets.right)
        let contentHeight = max(0, bounds.height - insets.bottom)
        // The matches need a row of their own; a low keyboard keeps that for the emoji.
        let combineHeight: CGFloat = combineBar == nil ? 0 : (contentHeight > 220 ? EmojiCombineBar.fullHeight : EmojiCombineBar.lowHeight)
        combineBar?.frame = CGRect(x: insets.left, y: 0, width: width, height: combineHeight)
        let showsSearch = combineBar == nil && contentHeight >= 220
        if searchField.isHidden == showsSearch { searchField.isHidden = !showsSearch }
        if let searchButton, searchButton.isHidden != showsSearch { searchButton.isHidden = showsSearch }
        searchField.frame = CGRect(x: insets.left + 8, y: 3, width: max(0, width - 16), height: Self.searchHeight - 6)
        let titleTop = combineHeight + (showsSearch ? Self.searchHeight : 0)
        let top = titleTop + (scrollsHorizontally ? Self.titleHeight : 0)
        let frame = CGRect(x: insets.left, y: top, width: width, height: max(0, contentHeight - Self.barHeight - top))
        titleStrip.frame = CGRect(x: insets.left, y: titleTop, width: width, height: Self.titleHeight)
        categoryBar.frame = CGRect(x: insets.left + 4, y: contentHeight - Self.barHeight, width: width - 8, height: Self.barHeight - 4)

        let ideal: CGFloat = traitCollection.userInterfaceIdiom == .pad ? 50 : 38
        let side: CGFloat
        if scrollsHorizontally {
            let rows = Self.cells(filling: frame.height, ideal: ideal)
            side = rows.side
            // The rest goes below: spread between the rows it would shift a column that isn't full.
            layout.sectionInset = UIEdgeInsets(top: 0, left: Self.edge, bottom: max(0, frame.height - side * CGFloat(rows.count)), right: 12)
        } else {
            let columns = Self.cells(filling: width - Self.edge * 2, ideal: ideal)
            side = columns.side
            let rest = max(0, width - side * CGFloat(columns.count))
            layout.sectionInset = UIEdgeInsets(top: 2, left: rest / 2, bottom: 6, right: rest / 2)
        }
        fontSize = (side * EmojiPictures.fontScale).rounded(.down)
        if layout.itemSize.width != side || collection.frame != frame {
            closeTonePicker()
            layout.itemSize = CGSize(width: side, height: side)
            collection.frame = frame
            collection.reloadData()
        }
        collection.layoutIfNeeded()
        sectionStarts = sections.indices.map { i in
            guard let first = layout.layoutAttributesForItem(at: IndexPath(item: 0, section: i))?.frame else { return 0 }
            return scrollsHorizontally ? first.minX - Self.edge : first.minY - layout.sectionInset.top - Self.titleHeight
        }
        if tonePicker?.superview === self { tonePicker?.frame = bounds }
        scrollViewDidScroll(collection)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard sectionStarts.count == sections.count, !sections.isEmpty else { return }
        let offset = scrollsHorizontally ? scrollView.contentOffset.x : scrollView.contentOffset.y
        // Track which category is at the edge so its bar button stays highlighted.
        let current = sectionStarts.lastIndex { $0 <= offset + 1 } ?? 0
        if current != selectedCategory {
            selectedCategory = current
            highlightCategory()
        }
        guard scrollsHorizontally else { return }
        for (i, label) in titleLabels.enumerated() {
            let start = sectionStarts[i] - offset + Self.edge + 2
            let end = i + 1 < sectionStarts.count ? sectionStarts[i + 1] - offset - 8 : .greatestFiniteMagnitude
            label.frame.origin = CGPoint(x: min(max(start, Self.edge + 2), end - label.bounds.width), y: (Self.titleHeight - label.bounds.height) / 2 + 2)
        }
    }

    // MARK: Actions

    @objc private func lettersTapped() { delegate?.emojiPanelDidTapLetters(self) }

    @objc private func deletePressed() {
        // While combining it takes back the last part.
        if let combineBar, !combineBar.parts.isEmpty {
            combineBar.parts.removeLast()
            return
        }
        delegate?.emojiPanelDidTapBackspace(self)
        deleteTimer?.invalidate()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] timer in
                guard let self, self.window != nil, !self.isHidden else { timer.invalidate(); return }
                self.delegate?.emojiPanelDidTapBackspace(self)
            }
        }
    }

    @objc private func deleteReleased() {
        deleteTimer?.invalidate()
        deleteTimer = nil
    }

    @objc private func categoryTapped(_ sender: UIButton) {
        guard sectionStarts.indices.contains(sender.tag) else { return }
        let start = sectionStarts[sender.tag]
        if scrollsHorizontally {
            collection.setContentOffset(CGPoint(x: min(start, max(0, collection.contentSize.width - collection.bounds.width)), y: 0), animated: true)
        } else {
            collection.setContentOffset(CGPoint(x: 0, y: min(start, max(0, collection.contentSize.height - collection.bounds.height))), animated: true)
        }
    }

    // MARK: Search

    @objc private func searchTapped() { delegate?.emojiPanelDidTapSearch(self) }

    var isCombining: Bool { combineBar != nil }

    /// What the search shows for `query`, in the remembered skin tones; the favourites before
    /// anything is typed.
    func results(for query: String, language: KeyboardLanguage) -> [String] {
        guard !query.allSatisfy(\.isWhitespace) else {
            return settings.emojiUsage.list(settings.emojiFavourites, limit: Self.favouritesLimit)
        }
        return search.emoji(matching: query, language: language, limit: 80).map { tones[$0] ?? $0 }
    }

    func picture(for emoji: String) -> UIImage? { pictures?.picture(for: emoji) }

    func hasTones(_ emoji: String) -> Bool { catalogue.entry(for: emoji)?.tones.isEmpty == false }

    // MARK: Combining

    @objc private func combineTapped() {
        guard combineBar == nil else { endCombining(); return }
        closeTonePicker()
        let bar = EmojiCombineBar(catalogue: catalogue, canDraw: Self.canDraw, theme: theme)
        bar.onCancel = { [weak self] in self?.endCombining() }
        bar.onInsert = { [weak self] text, isOneEmoji in
            self?.endCombining()
            self?.insert(text, remembers: isOneEmoji)
        }
        insertSubview(bar, belowSubview: collection)
        combineBar = bar
        highlightCategory()
        setNeedsLayout()
    }

    private func endCombining() {
        guard combineBar != nil else { return }
        combineBar?.removeFromSuperview()
        combineBar = nil
        highlightCategory()
        setNeedsLayout()
    }

    func pick(_ emoji: String) {
        defer { onPick?() }
        if let combineBar {
            if combineBar.parts.count < EmojiCatalogue.maxParts { combineBar.parts.append(emoji) }
        } else {
            insert(emoji, remembers: true)
        }
    }

    private func insert(_ emoji: String, remembers: Bool) {
        guard remembers else { delegate?.emojiPanel(self, didPick: emoji); return }
        var usage = settings.emojiUsage
        usage.record(emoji)
        settings.emojiUsage = usage
        delegate?.emojiPanel(self, didPick: emoji)
    }

    // MARK: Skin tones

    private func entry(at point: CGPoint) -> (indexPath: IndexPath, emoji: EmojiCatalogue.Emoji)? {
        guard let indexPath = collection.indexPathForItem(at: point),
              let emoji = catalogue.entry(for: sections[indexPath.section].emoji[indexPath.item]), !emoji.tones.isEmpty else { return nil }
        return (indexPath, emoji)
    }

    /// Only emoji with skin tones can be held; on any other a long touch still types it.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer is UILongPressGestureRecognizer, recognizer.view === collection else { return super.gestureRecognizerShouldBegin(recognizer) }
        return entry(at: recognizer.location(in: collection)) != nil
    }

    @objc private func held(_ recognizer: UILongPressGestureRecognizer) {
        var held: (emoji: String, cell: CGRect)?
        if recognizer.state == .began {
            guard let (indexPath, _) = entry(at: recognizer.location(in: collection)),
                  let cell = layout.layoutAttributesForItem(at: indexPath)?.frame else { return }
            held = (text(at: indexPath), collection.convert(cell, to: self))
        }
        chooseTone(recognizer, held: held, in: self)
    }

    var isChoosingTone: Bool { tonePicker != nil }

    /// Follows a hold through its states. `held`: the emoji and where it is in `host`, which the
    /// tones are shown over; needed when the hold begins.
    func chooseTone(_ recognizer: UILongPressGestureRecognizer, held: (emoji: String, cell: CGRect)?, in host: UIView) {
        switch recognizer.state {
        case .began:
            guard let held, let emoji = catalogue.entry(for: held.emoji) else { return }
            closeTonePicker()
            let picker = EmojiTonePicker(emoji: emoji, selected: held.emoji, above: held.cell, theme: theme, in: host.bounds)
            picker.onPick = { [weak self] choice in
                guard let self else { return }
                self.tones[emoji.text] = choice == emoji.text ? nil : choice
                self.settings.emojiTones = self.tones
                self.closeTonePicker()
                self.collection.reloadData()
                self.pick(choice)
            }
            picker.onCancel = { [weak self] in self?.closeTonePicker() }
            host.addSubview(picker)
            tonePicker = picker
        case .changed: tonePicker?.fingerMoved(to: recognizer.location(in: host))
        case .ended: tonePicker?.fingerLifted()
        case .cancelled, .failed: closeTonePicker()
        default: break
        }
    }

    func closeTonePicker() {
        tonePicker?.removeFromSuperview()
        tonePicker = nil
    }

    // MARK: Collection view

    func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { sections[section].emoji.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath) as! EmojiCell
        let emoji = text(at: indexPath)
        cell.show(emoji, picture: picture(for: emoji), fontSize: fontSize)
        cell.highlightColor = theme.suggestionHighlight
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        let h = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: indexPath) as! HeaderView
        h.label.text = sections[indexPath.section].title.uppercased()
        h.label.textColor = theme.hintText
        return h
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) { pick(text(at: indexPath)) }

    final class EmojiCell: UICollectionViewCell {
        private let label = UILabel()
        private let pictureView = UIImageView()
        private(set) var emoji = ""
        var highlightColor: UIColor = .clear
        override init(frame: CGRect) {
            super.init(frame: frame)
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            pictureView.contentMode = .scaleAspectFit
            contentView.addSubview(label)
            contentView.addSubview(pictureView)
            isAccessibilityElement = true
            accessibilityTraits = .button
            contentView.layer.cornerRadius = 8
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() {
            super.layoutSubviews()
            label.frame = contentView.bounds
            pictureView.frame = contentView.bounds
        }

        /// Without a picture the emoji is drawn as text.
        func show(_ emoji: String, picture: UIImage?, fontSize: CGFloat) {
            self.emoji = emoji
            accessibilityLabel = emoji
            pictureView.image = picture
            label.text = picture == nil ? emoji : nil
            label.font = .systemFont(ofSize: fontSize)
        }

        override func prepareForReuse() {
            super.prepareForReuse()
            pictureView.image = nil
        }
        override var isHighlighted: Bool { didSet { contentView.backgroundColor = isHighlighted ? highlightColor : .clear } }
    }

    final class HeaderView: UICollectionReusableView {
        let label = UILabel()
        override init(frame: CGRect) {
            super.init(frame: frame)
            label.font = .systemFont(ofSize: 12, weight: .semibold)
            addSubview(label)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() { super.layoutSubviews(); label.frame = bounds.insetBy(dx: 10, dy: 0) }
    }
}
