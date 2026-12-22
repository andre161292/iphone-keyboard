import Foundation

/// The rules behind the app's „Sonderzeichen“ screen: reads and changes a `SymbolConfiguration`
/// and knows where a symbol is used already.
///
/// A symbol may sit on several keys. Letters and symbol layers are looked at separately: with the
/// built-in arrangement nearly every symbol is on a letter *and* on a symbol key, which is the point
/// of both and nothing to report.
public struct SymbolEditor: Sendable {
    public typealias Slot = SymbolConfiguration.Slot

    public let options: LayoutOptions
    public private(set) var configuration: SymbolConfiguration

    /// `options.symbols` is ignored in favour of `configuration`.
    public init(options: LayoutOptions, configuration: SymbolConfiguration) {
        var o = options
        o.symbols = SymbolConfiguration()
        o.isEmailOrURL = false
        self.options = o
        self.configuration = configuration
    }

    // MARK: Reading

    /// The layout with the user's changes.
    public func layout(for layer: KeyboardLayer) -> KeyboardLayout { layout(for: layer, configuration: configuration) }

    private func layout(for layer: KeyboardLayer, configuration: SymbolConfiguration) -> KeyboardLayout {
        var o = options
        o.symbols = configuration
        return KeyboardLayouts.layout(for: layer, options: o)
    }

    /// The keys of a layer that can be changed, in reading order.
    public func slots(in layer: KeyboardLayer) -> [Slot] { keys(in: layer, configuration: configuration).map { $0.slot } }

    private func keys(in layer: KeyboardLayer, configuration: SymbolConfiguration) -> [(slot: Slot, key: Key)] {
        let addsDigits = options.numberRow && layer == .letters
        let rows = layout(for: layer, configuration: configuration).rows.dropFirst(addsDigits ? 1 : 0)
        return rows.enumerated().flatMap { r, row in
            row.keys.compactMap { key in
                Slot(key: key, row: r, layer: layer, numberRow: options.numberRow).map { ($0, key) }
            }
        }
    }

    public func key(at slot: Slot) -> Key? { keys(in: Self.layer(of: slot), configuration: configuration).first { $0.slot == slot }?.key }

    private func builtInKey(at slot: Slot) -> Key? {
        keys(in: Self.layer(of: slot), configuration: SymbolConfiguration()).first { $0.slot == slot }?.key
    }

    /// The keys of a layer that can't be changed but type a symbol: the bottom row and the digits
    /// above the letters.
    private func fixedKeys(in layer: KeyboardLayer) -> [(slot: Slot, key: Key)] {
        let page: Slot.Page
        switch layer {
        case .symbols: page = .symbols
        case .extraSymbols: page = .extraSymbols
        default: page = options.numberRow ? .lettersBelowDigits : .letters
        }
        let changeable = Set(slots(in: layer).map { $0.keyID })
        return layout(for: layer).allKeys.compactMap { key in
            guard key.character != nil, !key.isFunction, !changeable.contains(key.id) else { return nil }
            return (Slot(page: page, keyID: key.id), key)
        }
    }

    /// What the key at `slot` types, the fixed keys in `uses` included.
    public func label(at slot: Slot) -> String? { layout(for: Self.layer(of: slot)).allKeys.first { $0.id == slot.keyID }?.label }

    public func isChanged(_ slot: Slot) -> Bool { !configuration[slot].isEmpty }

    public static func layer(of slot: Slot) -> KeyboardLayer {
        switch slot.page {
        case .letters, .lettersBelowDigits: return .letters
        case .symbols: return .symbols
        case .extraSymbols: return .extraSymbols
        }
    }

    /// The layers whose symbols are compared with those of `layer`.
    private static func area(of layer: KeyboardLayer) -> [KeyboardLayer] { layer == .letters ? [.letters] : [.symbols, .extraSymbols] }

    /// Every symbol in the area of `layer` with the keys it is on, typed or on a hold. Of the fixed
    /// keys next to the letters and of the comma only what they type counts: the bubble of the
    /// period repeats most symbols on purpose.
    public func uses(around layer: KeyboardLayer) -> [String: [Slot]] {
        var result: [String: [Slot]] = [:]
        for l in Self.area(of: layer) {
            for (slot, key) in keys(in: l, configuration: configuration) {
                for symbol in (key.isLetter ? [] : [key.label]) + key.hold where result[symbol]?.last != slot { result[symbol, default: []].append(slot) }
            }
            for (slot, key) in fixedKeys(in: l) {
                let hold = l == .letters || key.id == LayoutParts.comma.id ? [] : key.hold
                for symbol in [key.label] + hold { result[symbol, default: []].append(slot) }
            }
        }
        return result
    }

    /// What a key trades in `swap`: the symbol (not an accent) a letter shows, or what a key of the
    /// symbol layers types.
    private static func mainSymbol(of key: Key) -> String? {
        key.isLetter ? key.hold.first { $0.first?.isLetter == false } : key.label
    }

    /// Keys whose main symbol – typed on the symbol layers, small on the cap of a letter – is the
    /// main symbol of another key too.
    public func repeatedSlots(around layer: KeyboardLayer) -> Set<Slot> {
        var bySymbol: [String: [Slot]] = [:]
        for l in Self.area(of: layer) {
            for (slot, key) in keys(in: l, configuration: configuration) + fixedKeys(in: l) {
                if let symbol = Self.mainSymbol(of: key) { bySymbol[symbol, default: []].append(slot) }
            }
        }
        return Set(bySymbol.values.filter { $0.count > 1 }.joined())
    }

    /// Everyday symbols that no key of any layer types or offers any more.
    public var unreachable: [String] {
        var reachable = Set<String>()
        for layer in [KeyboardLayer.letters, .symbols, .extraSymbols, .digits] {
            for key in layout(for: layer).allKeys { reachable.insert(key.label); reachable.formUnion(key.hold) }
        }
        return Self.everyday.filter { !reachable.contains($0) }
    }

    static let everyday = "!\"#$%&'()*+,-./:;<=>?@[\\]^_`{|}~€§°".map { String($0) }

    /// Symbols of one kind to pick from.
    public struct Group: Identifiable, Sendable {
        public let title: String
        public let symbols: [String]
        public var id: String { title }

        init(_ title: String, _ symbols: String) {
            self.title = title
            self.symbols = symbols.map { String($0) }
        }
    }

    /// What the app offers. Any other character can be typed in.
    public static let catalogue: [Group] = [
        Group("Satzzeichen", "!?.,:;…'\"„“”‚‘’«»‹›¡¿‽-–—_·•/\\|()[]{}<>⟨⟩"),
        Group("Zeichen", "@#&*%‰§¶°^~`†‡©®™№℅′″✓✗"),
        Group("Rechnen", "+±×÷=≠≈≤≥√∞∆πΠμΩ∑∅"),
        Group("Währungen", "€$£¥¢₱₹₺₽₩"),
        Group("Ziffern", "1234567890¹²³⁴⁵⁶⁷⁸⁹⁰ⁿ½⅓⅔¼¾⅕⅖⅗⅘⅙⅚⅐⅛⅜⅝⅞⅑⅒"),
        Group("Pfeile und Figuren", "←→↑↓↔⇒★☆♪♥♠♦♣"),
        Group("Buchstaben", "äöüßàáâãåāæąçćčďđéèêëēėęğíìîïīłñńňóòôõøōœřśšşťúùûūůýÿžźż"),
    ]

    /// One visible character, or nil: what a text field may add.
    public static func symbol(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count == 1 ? trimmed : nil
    }

    // MARK: Changing

    /// Sets what a hold offers. Repeats within the list and the key's own character are dropped.
    public mutating func setHold(_ hold: [String], at slot: Slot) {
        guard let key = self.key(at: slot) else { return }
        var seen: Set<String> = [key.label]
        let list = Array(hold.filter { seen.insert($0).inserted }.prefix(SymbolConfiguration.maxHoldCount))
        configuration[slot].hold = list == builtInKey(at: slot)?.hold ? nil : list
    }

    /// Adds a symbol at the end; false when it is there already or the bubble is full.
    @discardableResult
    public mutating func addToHold(_ symbol: String, at slot: Slot) -> Bool {
        guard let key = self.key(at: slot), key.label != symbol, !key.hold.contains(symbol),
              key.hold.count < SymbolConfiguration.maxHoldCount else { return false }
        setHold(key.hold + [symbol], at: slot)
        return true
    }

    public mutating func removeFromHold(_ symbol: String, at slot: Slot) {
        guard let key = self.key(at: slot) else { return }
        setHold(key.hold.filter { $0 != symbol }, at: slot)
    }

    /// Moves `symbol` to the place `target` has in the list.
    public mutating func moveInHold(_ symbol: String, to target: String, at slot: Slot) {
        guard var hold = self.key(at: slot)?.hold, let from = hold.firstIndex(of: symbol), let to = hold.firstIndex(of: target), from != to else { return }
        hold.remove(at: from)
        hold.insert(symbol, at: to)
        setHold(hold, at: slot)
    }

    /// Changes what a key of the symbol layers types.
    public mutating func setCharacter(_ symbol: String, at slot: Slot) {
        guard let key = self.key(at: slot), !key.isLetter else { return }
        let hold = key.hold
        configuration[slot].character = symbol == builtInKey(at: slot)?.label ? nil : symbol
        setHold(hold, at: slot)     // it may have been on the key's own hold
    }

    /// Whether `slot` has something that `swap` could take elsewhere.
    public func canMove(_ slot: Slot) -> Bool { movableSymbol(at: slot) != nil }

    public func movableSymbol(at slot: Slot) -> String? { key(at: slot).flatMap(Self.mainSymbol) }

    /// Two keys trade places. Letters trade the small symbol on their caps, the accents stay; a
    /// letter without one just takes it. Keys of the symbol layers trade all they have.
    public mutating func swap(_ a: Slot, _ b: Slot) {
        guard a != b, Self.layer(of: a) == Self.layer(of: b), let first = self.key(at: a), let second = self.key(at: b) else { return }
        if first.isLetter {
            func replacing(_ key: Key, with symbol: String?) -> [String] {
                var hold = key.hold
                let index = Self.mainSymbol(of: key).flatMap { own in hold.firstIndex(of: own) }
                if let index { hold.remove(at: index) }
                if let symbol {
                    hold.removeAll { $0 == symbol }
                    hold.insert(symbol, at: min(index ?? key.holdSymbolIndex, hold.count))
                }
                return hold
            }
            let one = replacing(first, with: Self.mainSymbol(of: second)), other = replacing(second, with: Self.mainSymbol(of: first))
            setHold(one, at: a)
            setHold(other, at: b)
        } else {
            setCharacter(second.label, at: a)
            setCharacter(first.label, at: b)
            setHold(second.hold, at: a)
            setHold(first.hold, at: b)
        }
    }

    public mutating func reset(_ slot: Slot) { configuration[slot] = SymbolConfiguration.Entry() }

    public mutating func resetAll() { configuration = SymbolConfiguration() }
}
