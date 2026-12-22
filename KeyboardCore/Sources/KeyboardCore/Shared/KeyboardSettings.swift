import Foundation

/// User preferences shared between the host app and the keyboard extension via the app group.
public final class KeyboardSettings: @unchecked Sendable {

    /// The app group shared by the host app and the extension. Its name comes from the build
    /// (`APP_GROUP` in `Config/Signing.xcconfig`, written to `UmlautAppGroup` in each Info.plist).
    /// Sideloading tools re-sign under the user's own team, which needs a group of its own
    /// (`<group>.<TEAMID>`): see `resolveAppGroup`.
    public static let appGroup: String = {
        return KeyboardSettings.resolveAppGroup(
            configured: configuredAppGroup,
            granted: Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
            bundleIdentifier: Bundle.main.bundleIdentifier,
            isAccessible: { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil })
    }()

    /// The group named by the build, whether or not this install may use it.
    private static let configuredAppGroup = Bundle.main.object(forInfoDictionaryKey: "UmlautAppGroup") as? String
        ?? "group.de.codext.umlaut"

    /// Whether this process is the keyboard extension rather than the app.
    static let isExtension = Bundle.main.bundleURL.pathExtension == "appex"

    /// The app group this process may really use.
    ///
    /// AltStore and SideStore list the group they granted under `ALTAppGroups` in each bundle's
    /// Info.plist. iloader doesn't; it renames the app to `<app id>.<TEAMID>` (the extension to
    /// `<app id>.<TEAMID>.keyboard`) and grants `group.<app id>.<TEAMID>`, so there the group
    /// follows from the bundle ID. It is only used when the system says it is accessible.
    static func resolveAppGroup(configured: String, granted: [String]?, bundleIdentifier: String?,
                                isAccessible: (String) -> Bool) -> String {
        if let listed = granted?.first(where: { $0.hasPrefix(configured) }) { return listed }
        guard var appID = bundleIdentifier else { return configured }
        let extensionSuffix = ".keyboard"
        if appID.hasSuffix(extensionSuffix) { appID.removeLast(extensionSuffix.count) }
        let derived = "group." + appID
        guard derived.hasPrefix(configured + "."), isAccessible(derived) else { return configured }
        return derived
    }

    public static let shared: KeyboardSettings = {
        let defaults = UserDefaults(suiteName: appGroup) ?? .standard
        // Both steps look at what is really stored, so they come before the defaults are
        // registered: those count as present in every `UserDefaults` of the process.
        if appGroup != configuredAppGroup, !isExtension, let old = UserDefaults(suiteName: configuredAppGroup) {
            moveValues(from: old, to: defaults)
        }
        keepClipboardHistoryInUse(defaults, hasChoice: defaults.object(forKey: Keys.clipboardHistory) != nil,
                                  wasUsed: ClipboardHistory.hasStoredIndex(appGroup: appGroup))
        return KeyboardSettings(defaults: defaults)
    }()

    /// Moves what the app stored before it found the group it was granted (iloader): it wrote to
    /// the configured group's name then, which stayed private to the app. Values already in
    /// `new` win. Nothing stays behind, least of all an API key in plain text; `AIKeyStore`
    /// moves that one on to the keychain.
    static func moveValues(from old: UserDefaults, to new: UserDefaults) {
        // Both see the same system-wide values; only the difference was stored in `old`.
        let present = Set(new.dictionaryRepresentation().keys)
        for (key, value) in old.dictionaryRepresentation() where !present.contains(key) {
            new.set(value, forKey: key)
            old.removeObject(forKey: key)
        }
        for provider in AIProvider.allCases { old.removeObject(forKey: AIKeyStore.plainPrefix + provider.rawValue) }
    }

    /// The clipboard history used to be on by default. Whoever used it without ever touching the
    /// switch keeps it; a stored choice is left alone.
    static func keepClipboardHistoryInUse(_ defaults: UserDefaults, hasChoice: Bool, wasUsed: Bool) {
        guard wasUsed, !hasChoice else { return }
        defaults.set(true, forKey: Keys.clipboardHistory)
    }

    public enum Theme: String, CaseIterable, Sendable, Identifiable {
        case system, light, dark
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .system: return "Automatisch"
            case .light: return "Hell"
            case .dark: return "Dunkel"
            }
        }
    }

    public enum Accent: String, CaseIterable, Sendable, Identifiable {
        case blue, indigo, teal, green, orange, pink, graphite
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .blue: return "Blau"
            case .indigo: return "Indigo"
            case .teal: return "Türkis"
            case .green: return "Grün"
            case .orange: return "Orange"
            case .pink: return "Pink"
            case .graphite: return "Graphit"
            }
        }
        /// sRGB components 0…1.
        public var rgb: (r: Double, g: Double, b: Double) {
            switch self {
            case .blue: return (0.0, 0.478, 1.0)
            case .indigo: return (0.345, 0.337, 0.839)
            case .teal: return (0.188, 0.690, 0.780)
            case .green: return (0.204, 0.780, 0.349)
            case .orange: return (1.0, 0.584, 0.0)
            case .pink: return (1.0, 0.176, 0.333)
            case .graphite: return (0.44, 0.46, 0.50)
            }
        }
    }

    public enum KeySize: String, CaseIterable, Sendable, Identifiable {
        case compact, regular, tall
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .compact: return "Kompakt"
            case .regular: return "Normal"
            case .tall: return "Groß"
            }
        }
        public var heightMultiplier: Double {
            switch self {
            case .compact: return 0.92
            case .regular: return 1.0
            case .tall: return 1.1
            }
        }
    }

    private let defaults: UserDefaults
    private let symbolsLock = NSLock()
    private var decodedSymbols: [KeyboardLanguage: (data: Data, value: SymbolConfiguration)] = [:]

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        defaults.register(defaults: [
            Keys.swipeTyping: true, Keys.autocorrect: true, Keys.autoCapitalize: true,
            Keys.predictions: true, Keys.doubleSpacePeriod: true, Keys.keyPreview: true,
            Keys.haptics: true, Keys.sound: true, Keys.swipeTrail: true, Keys.learnWords: true,
            Keys.theme: Theme.system.rawValue, Keys.accent: Accent.blue.rawValue, Keys.keySize: KeySize.regular.rawValue,
            Keys.longPressNumbers: true, Keys.longPressDelay: Self.defaultLongPressDelay, Keys.commaKey: true, Keys.emojiOnCommaKey: true, Keys.smartHitTargets: true, Keys.adaptiveTapMap: true, Keys.returnToLetters: true, Keys.onboardingDone: false,
            Keys.germanUmlautKeys: true, Keys.numberRow: false, Keys.emojiKey: false, Keys.compactShift: false, Keys.emojiScrollsHorizontally: true, Keys.emojiCombining: true, Keys.splitKeyboard: true,
            Keys.clipboardHistory: false, Keys.clipboardRetention: ClipboardRetention.day.rawValue,
            Keys.enabledLanguages: [KeyboardLanguage.default.rawValue], Keys.currentLanguage: KeyboardLanguage.default.rawValue,
        ])
    }

    enum Keys {
        static let enabledLanguages = "enabledLanguages"
        static let currentLanguage = "currentLanguage"
        static let swipeTyping = "swipeTyping"
        static let autocorrect = "autocorrect"
        static let autoCapitalize = "autoCapitalize"
        static let predictions = "predictions"
        static let doubleSpacePeriod = "doubleSpacePeriod"
        static let keyPreview = "keyPreview"
        static let haptics = "haptics"
        static let sound = "sound"
        static let swipeTrail = "swipeTrail"
        static let learnWords = "learnWords"
        static let theme = "theme"
        static let accent = "accent"
        static let keySize = "keySize"
        static let longPressNumbers = "longPressNumbers"
        static let longPressDelay = "longPressDelay"
        static let commaKey = "commaKey"
        static let emojiOnCommaKey = "emojiOnCommaKey"
        static let smartHitTargets = "smartHitTargets"
        static let adaptiveTapMap = "adaptiveTapMap"
        static let returnToLetters = "returnToLetters"
        static let onboardingDone = "onboardingDone"
        static let germanUmlautKeys = "germanUmlautKeys"
        static let keyArrangement = "keyArrangement"
        /// Before there was a third arrangement; read while `keyArrangement` was never set.
        static let staggeredRows = "staggeredRows"
        static let numberRow = "numberRow"
        static let emojiKey = "emojiKey"
        static let compactShift = "compactShift"
        static let symbols = "symbols."
        static let emojiScrollsHorizontally = "emojiScrollsHorizontally"
        static let emojiFavourites = "emojiFavourites"
        static let emojiCombining = "emojiCombining"
        static let emojiUsage = "emojiUsage"
        static let emojiTones = "emojiTones"
        /// The last 32 picked, from before they were counted.
        static let recentEmoji = "recentEmoji"
        static let splitKeyboard = "splitKeyboard"
        static let aiEnabled = "aiEnabled"
        static let aiDefaultModel = "aiDefaultModel"
        static let aiFeatureModelPrefix = "aiModel."
        static let aiAutocorrect = "aiAutocorrect"
        static let aiSuggestions = "aiSuggestions"
        static let aiRewriteTone = "aiRewriteTone"
        static let aiTranslationTarget = "aiTranslationTarget"
        static let clipboardHistory = "clipboardHistory"
        static let clipboardRetention = "clipboardRetention"
        static let clipboardChangeCount = "clipboardChangeCount"
    }

    public var swipeTyping: Bool { get { defaults.bool(forKey: Keys.swipeTyping) } set { defaults.set(newValue, forKey: Keys.swipeTyping) } }
    public var autocorrect: Bool { get { defaults.bool(forKey: Keys.autocorrect) } set { defaults.set(newValue, forKey: Keys.autocorrect) } }
    public var autoCapitalize: Bool { get { defaults.bool(forKey: Keys.autoCapitalize) } set { defaults.set(newValue, forKey: Keys.autoCapitalize) } }
    public var predictions: Bool { get { defaults.bool(forKey: Keys.predictions) } set { defaults.set(newValue, forKey: Keys.predictions) } }
    public var doubleSpacePeriod: Bool { get { defaults.bool(forKey: Keys.doubleSpacePeriod) } set { defaults.set(newValue, forKey: Keys.doubleSpacePeriod) } }
    public var keyPreview: Bool { get { defaults.bool(forKey: Keys.keyPreview) } set { defaults.set(newValue, forKey: Keys.keyPreview) } }
    public var haptics: Bool { get { defaults.bool(forKey: Keys.haptics) } set { defaults.set(newValue, forKey: Keys.haptics) } }
    public var sound: Bool { get { defaults.bool(forKey: Keys.sound) } set { defaults.set(newValue, forKey: Keys.sound) } }
    public var swipeTrail: Bool { get { defaults.bool(forKey: Keys.swipeTrail) } set { defaults.set(newValue, forKey: Keys.swipeTrail) } }
    public var learnWords: Bool { get { defaults.bool(forKey: Keys.learnWords) } set { defaults.set(newValue, forKey: Keys.learnWords) } }
    /// Seconds a finger rests on a key before its hold bubble opens.
    public var longPressDelay: Double {
        get { min(max(defaults.double(forKey: Keys.longPressDelay), Self.longPressDelayRange.lowerBound), Self.longPressDelayRange.upperBound) }
        set { defaults.set(newValue, forKey: Keys.longPressDelay) }
    }
    public static let defaultLongPressDelay = 0.42
    /// Below this quick taps would open the bubble, above it a hold feels broken.
    public static let longPressDelayRange = 0.2...0.9
    /// Holding a letter offers its symbol (or digit), see `Key.holdSymbol`.
    public var longPressNumbers: Bool { get { defaults.bool(forKey: Keys.longPressNumbers) } set { defaults.set(newValue, forKey: Keys.longPressNumbers) } }
    /// Shows a comma key left of the space bar.
    public var commaKey: Bool { get { defaults.bool(forKey: Keys.commaKey) } set { defaults.set(newValue, forKey: Keys.commaKey) } }
    /// One key for both: tapping the comma key types ",", holding it opens the emoji picker.
    /// Off shows a separate emoji key instead (where the bottom row has room for one).
    public var emojiOnCommaKey: Bool { get { defaults.bool(forKey: Keys.emojiOnCommaKey) } set { defaults.set(newValue, forKey: Keys.emojiOnCommaKey) } }
    /// Letter keys grow their touch area towards likely next letters (like the system keyboard).
    public var smartHitTargets: Bool { get { defaults.bool(forKey: Keys.smartHitTargets) } set { defaults.set(newValue, forKey: Keys.smartHitTargets) } }
    /// The keyboard learns where this user's fingers land on each letter key and shifts the hit
    /// targets accordingly (see `TapMap`).
    public var adaptiveTapMap: Bool { get { defaults.bool(forKey: Keys.adaptiveTapMap) } set { defaults.set(newValue, forKey: Keys.adaptiveTapMap) } }
    /// A space after a symbol, or an apostrophe, takes the keyboard from the symbols back to the
    /// letters. Off, it stays until „ABC“ is tapped.
    public var returnToLetters: Bool { get { defaults.bool(forKey: Keys.returnToLetters) } set { defaults.set(newValue, forKey: Keys.returnToLetters) } }
    public var onboardingDone: Bool { get { defaults.bool(forKey: Keys.onboardingDone) } set { defaults.set(newValue, forKey: Keys.onboardingDone) } }
    /// The German layout shows ü/ö/ä as keys of their own. Off, it has ten keys per row like the
    /// English one and the umlauts are reached by holding u/o/a (ß stays on s).
    public var germanUmlautKeys: Bool { get { defaults.bool(forKey: Keys.germanUmlautKeys) } set { defaults.set(newValue, forKey: Keys.germanUmlautKeys) } }
    /// Even grid, staggered rows or honeycomb (see `KeyArrangement`).
    public var keyArrangement: KeyArrangement {
        get {
            if let raw = defaults.string(forKey: Keys.keyArrangement), let stored = KeyArrangement(rawValue: raw) { return stored }
            return defaults.bool(forKey: Keys.staggeredRows) ? .staggered : .grid
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.keyArrangement) }
    }
    /// A row of digits above the letters; the keyboard grows by it.
    public var numberRow: Bool { get { defaults.bool(forKey: Keys.numberRow) } set { defaults.set(newValue, forKey: Keys.numberRow) } }
    /// An emoji key of its own to the right of the comma key.
    public var emojiKey: Bool { get { defaults.bool(forKey: Keys.emojiKey) } set { defaults.set(newValue, forKey: Keys.emojiKey) } }
    /// Staggered rows only: a narrower shift key, so that y sits right below s.
    public var compactShift: Bool { get { defaults.bool(forKey: Keys.compactShift) } set { defaults.set(newValue, forKey: Keys.compactShift) } }
    /// The user's own places for symbols on the keyboard of `language`. Read after every keystroke,
    /// so it is only decoded again when what is stored has changed.
    public func symbols(for language: KeyboardLanguage) -> SymbolConfiguration {
        guard let data = defaults.data(forKey: Keys.symbols + language.rawValue) else { return SymbolConfiguration() }
        symbolsLock.lock(); defer { symbolsLock.unlock() }
        if let cached = decodedSymbols[language], cached.data == data { return cached.value }
        let value = (try? JSONDecoder().decode(SymbolConfiguration.self, from: data)) ?? SymbolConfiguration()
        decodedSymbols[language] = (data, value)
        return value
    }

    public func setSymbols(_ symbols: SymbolConfiguration, for language: KeyboardLanguage) {
        let key = Keys.symbols + language.rawValue
        if symbols.isEmpty { defaults.removeObject(forKey: key) } else if let data = try? JSONEncoder().encode(symbols) { defaults.set(data, forKey: key) }
    }
    /// The emoji panel scrolls sideways like Apple's instead of up and down.
    public var emojiScrollsHorizontally: Bool { get { defaults.bool(forKey: Keys.emojiScrollsHorizontally) } set { defaults.set(newValue, forKey: Keys.emojiScrollsHorizontally) } }
    /// The emoji panel has a button to join several emoji into one.
    public var emojiCombining: Bool { get { defaults.bool(forKey: Keys.emojiCombining) } set { defaults.set(newValue, forKey: Keys.emojiCombining) } }
    public var emojiFavourites: EmojiFavourites {
        get { defaults.string(forKey: Keys.emojiFavourites).flatMap { EmojiFavourites(rawValue: $0) } ?? .mostUsed }
        set { defaults.set(newValue.rawValue, forKey: Keys.emojiFavourites) }
    }
    public var emojiUsage: EmojiUsage {
        get {
            defaults.data(forKey: Keys.emojiUsage).flatMap { try? JSONDecoder().decode(EmojiUsage.self, from: $0) }
                ?? EmojiUsage(recent: defaults.stringArray(forKey: Keys.recentEmoji) ?? [])
        }
        set { if let data = try? JSONEncoder().encode(newValue) { defaults.set(data, forKey: Keys.emojiUsage) } }
    }
    /// The skin tone last picked for an emoji, by its form without one.
    public var emojiTones: [String: String] {
        get { defaults.dictionary(forKey: Keys.emojiTones) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: Keys.emojiTones) }
    }
    /// Splits the keys into two halves on a wide foldable display (iPhone Duo held sideways),
    /// one under each thumb and none on the fold.
    public var splitKeyboard: Bool { get { defaults.bool(forKey: Keys.splitKeyboard) } set { defaults.set(newValue, forKey: Keys.splitKeyboard) } }

    // MARK: Clipboard

    /// The keyboard remembers what was copied (text and images) and offers it again from its
    /// action menu. Needs "Full Access", like everything else the extension shares with the app.
    /// Off by default: copied passwords and codes can't be told apart reliably from other text.
    public var clipboardHistory: Bool { get { defaults.bool(forKey: Keys.clipboardHistory) } set { defaults.set(newValue, forKey: Keys.clipboardHistory) } }
    /// How long copied items are kept.
    public var clipboardRetention: ClipboardRetention {
        get { ClipboardRetention(rawValue: defaults.string(forKey: Keys.clipboardRetention) ?? "") ?? .day }
        set { defaults.set(newValue.rawValue, forKey: Keys.clipboardRetention) }
    }
    /// `UIPasteboard.changeCount` of the last clip either process captured, so the app and the
    /// keyboard never read the same clip twice (reading shows the system's paste banner).
    public var clipboardChangeCount: Int { get { defaults.integer(forKey: Keys.clipboardChangeCount) } set { defaults.set(newValue, forKey: Keys.clipboardChangeCount) } }

    public var theme: Theme {
        get { Theme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .system }
        set { defaults.set(newValue.rawValue, forKey: Keys.theme) }
    }
    public var accent: Accent {
        get { Accent(rawValue: defaults.string(forKey: Keys.accent) ?? "") ?? .blue }
        set { defaults.set(newValue.rawValue, forKey: Keys.accent) }
    }
    public var keySize: KeySize {
        get { KeySize(rawValue: defaults.string(forKey: Keys.keySize) ?? "") ?? .regular }
        set { defaults.set(newValue.rawValue, forKey: Keys.keySize) }
    }

    // MARK: AI

    /// Master switch for the assistant: the AI button in the strip and the passive features.
    public var aiEnabled: Bool { get { defaults.bool(forKey: Keys.aiEnabled) } set { defaults.set(newValue, forKey: Keys.aiEnabled) } }
    /// Every finished sentence is checked in the background; a correction appears in the strip.
    public var aiAutocorrect: Bool { get { defaults.bool(forKey: Keys.aiAutocorrect) } set { defaults.set(newValue, forKey: Keys.aiAutocorrect) } }
    /// After a pause at a word boundary the strip offers AI continuations.
    public var aiSuggestions: Bool { get { defaults.bool(forKey: Keys.aiSuggestions) } set { defaults.set(newValue, forKey: Keys.aiSuggestions) } }

    /// The model used by every feature without an override of its own.
    public var aiDefaultModel: AIModel? {
        get { defaults.string(forKey: Keys.aiDefaultModel).flatMap(AIModel.init(id:)) }
        set { defaults.set(newValue?.id, forKey: Keys.aiDefaultModel) }
    }

    /// A feature's own model, or nil while it follows the default.
    public func aiModelOverride(for feature: AIFeature) -> AIModel? {
        defaults.string(forKey: Keys.aiFeatureModelPrefix + feature.rawValue).flatMap(AIModel.init(id:))
    }

    public func setAIModelOverride(_ model: AIModel?, for feature: AIFeature) {
        defaults.set(model?.id, forKey: Keys.aiFeatureModelPrefix + feature.rawValue)
    }

    /// The model a feature runs on: its override, else the default.
    public func aiModel(for feature: AIFeature) -> AIModel? {
        aiModelOverride(for: feature) ?? aiDefaultModel
    }

    /// Last tone picked in the panel, so the next rewrite starts from it.
    public var aiRewriteTone: AIRewriteTone {
        get { AIRewriteTone(rawValue: defaults.string(forKey: Keys.aiRewriteTone) ?? "") ?? .neutral }
        set { defaults.set(newValue.rawValue, forKey: Keys.aiRewriteTone) }
    }

    /// Last translation target, or the natural one for the typing language.
    public var aiTranslationTarget: AITranslationTarget {
        get { AITranslationTarget(rawValue: defaults.string(forKey: Keys.aiTranslationTarget) ?? "") ?? .suggested(for: currentLanguage) }
        set { defaults.set(newValue.rawValue, forKey: Keys.aiTranslationTarget) }
    }

    // MARK: Languages

    /// The languages the keyboard switches between, in the order they are cycled. Never empty:
    /// an empty or unknown list falls back to the default language.
    public var enabledLanguages: [KeyboardLanguage] {
        get {
            let stored = defaults.stringArray(forKey: Keys.enabledLanguages) ?? []
            var seen = Set<KeyboardLanguage>()
            let languages = stored.compactMap(KeyboardLanguage.init(rawValue:)).filter { seen.insert($0).inserted }
            return languages.isEmpty ? [.default] : languages
        }
        set {
            var seen = Set<KeyboardLanguage>()
            let languages = newValue.filter { seen.insert($0).inserted }
            defaults.set((languages.isEmpty ? [.default] : languages).map(\.rawValue), forKey: Keys.enabledLanguages)
        }
    }

    /// The language the keyboard is typing in. Always one of `enabledLanguages`: a language that
    /// was switched off in the app falls back to the first enabled one.
    public var currentLanguage: KeyboardLanguage {
        get {
            let enabled = enabledLanguages
            guard let stored = defaults.string(forKey: Keys.currentLanguage).flatMap(KeyboardLanguage.init(rawValue:)),
                  enabled.contains(stored) else { return enabled[0] }
            return stored
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.currentLanguage) }
    }

    /// Whether the keyboard offers a way to switch languages (two or more enabled).
    public var hasMultipleLanguages: Bool { enabledLanguages.count > 1 }

    /// The language after the current one in the enabled list, wrapping around.
    public func nextLanguage(after language: KeyboardLanguage) -> KeyboardLanguage {
        let enabled = enabledLanguages
        guard let i = enabled.firstIndex(of: language) else { return enabled[0] }
        return enabled[(i + 1) % enabled.count]
    }

    /// Switches a language on or off, keeping at least one enabled and the current language valid.
    public func setLanguage(_ language: KeyboardLanguage, enabled: Bool) {
        var languages = enabledLanguages
        if enabled {
            if !languages.contains(language) { languages.append(language) }
        } else {
            guard languages.count > 1 else { return }
            languages.removeAll { $0 == language }
        }
        enabledLanguages = languages
        // The getter already falls back; this clears the stale value out of the defaults.
        if let stored = defaults.string(forKey: Keys.currentLanguage).flatMap(KeyboardLanguage.init(rawValue:)),
           !languages.contains(stored) {
            currentLanguage = languages[0]
        }
    }
}
