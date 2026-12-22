import SwiftUI
import KeyboardCore

/// „Sonderzeichen anordnen“ – the keyboard on top: a tap picks a key, dragging one key onto another
/// swaps their symbols. Below it what the picked key offers, and the symbols to add.
struct SymbolArrangementView: View {

    @EnvironmentObject private var settings: SettingsStore
    @State var language: KeyboardLanguage
    @State private var layer: KeyboardLayer = .letters
    @State private var selection: SymbolConfiguration.Slot?
    /// Symbols that are on a key already are only offered on request.
    @State private var offersUsedSymbols = false
    /// Symbol layers: the palette changes what the key types instead of what it offers on a hold.
    @State private var replacesKey = false
    @State private var customSymbol = ""
    /// A symbol typed in by hand that is on another key already.
    @State private var pendingSymbol: String?
    @State private var isConfirmingReset = false

    private var editor: SymbolEditor {
        SymbolEditor(options: LayoutOptions(needsGlobeKey: false, showsCommaKey: settings.commaKey, emojiOnCommaKey: settings.emojiOnCommaKey,
                                            language: language, germanUmlautKeys: settings.germanUmlautKeys,
                                            arrangement: settings.keyArrangement, numberRow: settings.numberRow,
                                            emojiKeyAfterComma: settings.emojiKey, compactShift: settings.compactShift),
                     configuration: settings.symbols[language] ?? SymbolConfiguration())
    }

    private func change(_ body: (inout SymbolEditor) -> Void) {
        var e = editor
        body(&e)
        withAnimation(.snappy) { settings.setSymbols(e.configuration, for: language) }
    }

    var body: some View {
        let editor = self.editor
        let uses = editor.uses(around: layer)
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                if settings.enabledLanguages.count > 1 {
                    Picker("Sprache", selection: $language) {
                        ForEach(KeyboardLanguage.allCases.filter { settings.isEnabled($0) }) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Picker("Seite", selection: $layer) {
                    Text("Buchstaben").tag(KeyboardLayer.letters)
                    Text("Symbole 1").tag(KeyboardLayer.symbols)
                    Text("Symbole 2").tag(KeyboardLayer.extraSymbols)
                }
                .pickerStyle(.segmented)
                SymbolBoard(editor: editor, layer: layer, accent: settings.accent.color, keySize: settings.keySize, selection: $selection) { a, b in
                    change { $0.swap(a, b) }
                    selection = b
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: 620)
            Divider()
            List {
                if let slot = selection, let key = editor.key(at: slot) {
                    holdSection(slot, key: key, editor: editor, uses: uses)
                    paletteSections(slot, key: key, uses: uses)
                } else {
                    hintSection
                }
                overviewSection(editor)
            }
        }
        .background(Color(.systemGroupedBackground))
        .background(ContentSwipeBackDisabler())
        .navigationTitle("Sonderzeichen")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: layer) { _, _ in selection = nil; replacesKey = false }
        .onChange(of: language) { _, _ in selection = nil; replacesKey = false }
        .confirmationDialog(pendingTitle(editor, uses: uses), isPresented: Binding(get: { pendingSymbol != nil }, set: { if !$0 { pendingSymbol = nil } }),
                            titleVisibility: .visible, presenting: pendingSymbol) { symbol in
            Button("Hier zusätzlich belegen") { use(symbol) }
            Button("Abbrechen", role: .cancel) {}
        }
        .confirmationDialog("Alle Sonderzeichen für \(language.title) zurücksetzen?", isPresented: $isConfirmingReset, titleVisibility: .visible) {
            Button("Zurücksetzen", role: .destructive) { change { $0.resetAll() } }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    // MARK: Sections

    private var hintSection: some View {
        Section {
            Label("Tippe auf eine Taste, um sie zu ändern.", systemImage: "hand.tap")
            Label("Ziehe eine Taste auf eine andere, um ihre Zeichen zu tauschen.", systemImage: "arrow.left.arrow.right")
        } footer: {
            Text("Bei Buchstaben tauschen nur die kleinen Zeichen den Platz, Akzente bleiben. Auf den Symbolseiten tauschen die ganzen Tasten. Ein Punkt oben links zeigt, dass ein Zeichen auf mehreren Tasten liegt. Mit und ohne Zahlenreihe haben die Buchstaben eigene Belegungen.")
        }
    }

    private func holdSection(_ slot: SymbolConfiguration.Slot, key: Key, editor: SymbolEditor, uses: [String: [SymbolConfiguration.Slot]]) -> some View {
        Section {
            if !key.isLetter {
                Picker("Auswahl ändert", selection: $replacesKey) {
                    Text("Halten-Menü").tag(false)
                    Text("Taste selbst").tag(true)
                }
                .pickerStyle(.segmented)
            }
            if key.hold.isEmpty {
                Text("Halten bietet hier noch nichts an.").foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(key.hold, id: \.self) { symbol in
                        holdChip(symbol, slot: slot, key: key)
                    }
                }
                .padding(.vertical, 4)
            }
            let repeats = repeated(key, slot: slot, editor: editor, uses: uses)
            if !repeats.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(repeats) { item in
                        Label("\(Key.displayed(item.symbol))  liegt auch auf \(item.places)", systemImage: "square.on.square")
                            .foregroundStyle(.orange)
                    }
                }
                .font(.footnote)
            }
            if editor.isChanged(slot) {
                Button("Taste zurücksetzen", role: .destructive) { change { $0.reset(slot) } }
            }
        } header: {
            Text(key.isLetter ? "Taste \(key.label.uppercased()) halten" : "Taste \(key.label)").textCase(nil)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Das erste Zeichen ist vorausgewählt. Ziehen ändert die Reihenfolge, Antippen zeigt weitere Möglichkeiten.")
                if key.isLetter, !settings.longPressNumbers {
                    Text("„Sonderzeichen durch langes Drücken“ ist ausgeschaltet: Bei Buchstaben erscheinen nur die Akzente.").foregroundStyle(.orange)
                }
            }
        }
    }

    private func holdChip(_ symbol: String, slot: SymbolConfiguration.Slot, key: Key) -> some View {
        let isFirst = key.hold.first == symbol
        return Menu {
            if !isFirst, let first = key.hold.first {
                Button("Nach vorn", systemImage: "arrow.left.to.line") { change { $0.moveInHold(symbol, to: first, at: slot) } }
            }
            Button("Entfernen", systemImage: "trash", role: .destructive) { change { $0.removeFromHold(symbol, at: slot) } }
        } label: {
            SymbolChip(symbol: symbol, fill: isFirst ? settings.accent.color : Color(.tertiarySystemFill), text: isFirst ? .white : .primary)
        }
        .buttonStyle(.plain)
        .draggable(symbol)
        .dropDestination(for: String.self) { items, _ in
            guard let moved = items.first, key.hold.contains(moved) else { return false }
            change { $0.moveInHold(moved, to: symbol, at: slot) }
            return true
        }
        .accessibilityLabel(isFirst ? "\(symbol), vorausgewählt" : symbol)
    }

    @ViewBuilder
    private func paletteSections(_ slot: SymbolConfiguration.Slot, key: Key, uses: [String: [SymbolConfiguration.Slot]]) -> some View {
        Section {
            Toggle("Auch bereits verwendete anbieten", isOn: $offersUsedSymbols.animation(.snappy))
                .accessibilityIdentifier("offer-used-symbols")
            HStack {
                TextField("Anderes Zeichen eingeben", text: $customSymbol)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit(addCustomSymbol)
                Button("Hinzufügen", action: addCustomSymbol)
                    .buttonStyle(.borderless)
                    .disabled(SymbolEditor.symbol(from: customSymbol) == nil)
            }
        } header: {
            Text(changesKey(key) ? "Neues Zeichen für die Taste" : "Zeichen hinzufügen").textCase(nil)
        } footer: {
            Text(layer == .letters
                 ? "Vorgeschlagen werden Zeichen, die noch auf keinem Buchstaben liegen."
                 : "Vorgeschlagen werden Zeichen, die auf keiner der beiden Symbolseiten liegen.")
        }
        ForEach(SymbolEditor.catalogue) { group in
            let symbols = group.symbols.filter { $0 != key.label && (changesKey(key) || !key.hold.contains($0)) && (offersUsedSymbols || uses[$0] == nil) }
            if !symbols.isEmpty {
                Section(group.title) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 42), spacing: 8)], spacing: 8) {
                        ForEach(symbols, id: \.self) { symbol in
                            Button { use(symbol) } label: {
                                SymbolChip(symbol: symbol, fill: Color(.tertiarySystemFill), text: .primary, note: uses[symbol].map { places($0) })
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(uses[symbol].map { "\(symbol), liegt auf \(places($0))" } ?? symbol)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    @ViewBuilder
    private func overviewSection(_ editor: SymbolEditor) -> some View {
        let missing = editor.unreachable
        if !missing.isEmpty || !editor.configuration.isEmpty {
            Section {
                if !missing.isEmpty {
                    Label("Auf keiner Taste mehr: \(missing.joined(separator: "  "))", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                if !editor.configuration.isEmpty {
                    Button("Alle zurücksetzen", role: .destructive) { isConfirmingReset = true }
                        .accessibilityIdentifier("reset-symbols")
                }
            }
        }
    }

    // MARK: Actions and texts

    private func changesKey(_ key: Key) -> Bool { !key.isLetter && replacesKey }

    private func use(_ symbol: String) {
        guard let slot = selection, let key = editor.key(at: slot) else { return }
        change { e in
            if changesKey(key) { e.setCharacter(symbol, at: slot) } else { e.addToHold(symbol, at: slot) }
        }
        customSymbol = ""
    }

    /// A symbol typed in by hand goes on the key at once unless it is on another one: then the
    /// user is asked, because the palette would not have offered it.
    private func addCustomSymbol() {
        guard let symbol = SymbolEditor.symbol(from: customSymbol) else { return }
        if !offersUsedSymbols, let slots = editor.uses(around: layer)[symbol], slots.contains(where: { $0 != selection }) {
            pendingSymbol = symbol
        } else {
            use(symbol)
        }
    }

    private func pendingTitle(_ editor: SymbolEditor, uses: [String: [SymbolConfiguration.Slot]]) -> String {
        guard let pendingSymbol else { return "" }
        return "\(pendingSymbol) liegt schon auf \(places((uses[pendingSymbol] ?? []).filter { $0 != selection }))."
    }

    private struct Repeat: Identifiable {
        let symbol: String
        let places: String
        var id: String { symbol }
    }

    /// What the key has that other keys have too, the symbol it types included.
    private func repeated(_ key: Key, slot: SymbolConfiguration.Slot, editor: SymbolEditor,
                          uses: [String: [SymbolConfiguration.Slot]]) -> [Repeat] {
        ((key.isLetter ? [] : [key.label]) + key.hold).compactMap { symbol in
            let others = (uses[symbol] ?? []).filter { $0 != slot }
            return others.isEmpty ? nil : Repeat(symbol: symbol, places: places(others))
        }
    }

    private func places(_ slots: [SymbolConfiguration.Slot]) -> String {
        slots.compactMap { editor.label(at: $0) }.map { layer == .letters ? $0.uppercased() : $0 }.joined(separator: ", ")
    }
}

/// Since iOS 26 a swipe to the right anywhere in a page goes back, which would take over dragging a
/// key to the right. Off while this is on screen; the swipe from the screen's edge stays.
private struct ContentSwipeBackDisabler: UIViewControllerRepresentable {
    final class Controller: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            setSwipeBack(enabled: false)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            setSwipeBack(enabled: true)
        }

        private func setSwipeBack(enabled: Bool) {
            if #available(iOS 26.0, *) { navigationController?.interactiveContentPopGestureRecognizer?.isEnabled = enabled }
        }
    }

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}
}

/// A symbol on a small tile; `note` says which keys have it already.
private struct SymbolChip: View {
    let symbol: String
    let fill: Color
    let text: Color
    var note: String?

    var body: some View {
        VStack(spacing: 0) {
            Text(Key.displayed(symbol)).font(.title3)
            if let note {
                Text(note).font(.system(size: 9)).foregroundStyle(.orange).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 42)
        .foregroundStyle(text)
        .background(fill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// The keyboard as it is set up, drawn with its own geometry. Keys that can't be changed are dimmed.
private struct SymbolBoard: View {
    typealias Slot = SymbolConfiguration.Slot

    let editor: SymbolEditor
    let layer: KeyboardLayer
    let accent: Color
    let keySize: KeyboardSettings.KeySize
    @Binding var selection: Slot?
    let onSwap: (Slot, Slot) -> Void

    /// The key being dragged and where the finger is.
    @State private var drag: (from: Slot, location: CGPoint)?

    var body: some View {
        let layout = editor.layout(for: layer)
        // Ids are unique within a layer, so they lead from a key back to its slot.
        let slots = Dictionary(uniqueKeysWithValues: editor.slots(in: layer).map { ($0.keyID, $0) })
        let repeated = editor.repeatedSlots(around: layer)
        GeometryReader { proxy in
            let scale = proxy.size.width / 390
            let geometry = KeyboardGeometry(layout: layout, size: proxy.size,
                                            metrics: .init(horizontalGap: 6 * scale, verticalGap: 11 * scale, sideInset: 3 * scale, topInset: 8 * scale, bottomInset: 4 * scale))
            let target = drag.flatMap { d in geometry.keyFrame(at: d.location).flatMap { slots[$0.key.id] } }
            ZStack {
                ForEach(geometry.keyFrames, id: \.key.id) { keyFrame in
                    let slot = slots[keyFrame.key.id]
                    cap(keyFrame, slot: slot, scale: scale, isTarget: slot != nil && drag != nil && slot == target && slot != drag?.from,
                        isRepeated: slot.map { repeated.contains($0) } ?? false)
                        .frame(width: keyFrame.frame.width, height: keyFrame.frame.height)
                        .position(x: keyFrame.frame.midX, y: keyFrame.frame.midY)
                }
                if let drag, let symbol = editor.movableSymbol(at: drag.from) {
                    // Above the finger, which would hide it.
                    SymbolChip(symbol: symbol, fill: accent, text: .white)
                        .frame(width: 46)
                        .shadow(radius: 5, y: 3)
                        .position(x: drag.location.x, y: drag.location.y - 46)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard hypot(value.translation.width, value.translation.height) > 10 || drag != nil else { return }
                    if drag == nil {
                        guard let slot = geometry.keyFrame(at: value.startLocation).flatMap({ slots[$0.key.id] }), editor.canMove(slot) else { return }
                        drag = (slot, value.location)
                    } else {
                        drag?.location = value.location
                    }
                }
                .onEnded { value in
                    let slot = geometry.keyFrame(at: value.location).flatMap { slots[$0.key.id] }
                    if let from = drag?.from {
                        // Let go outside the keyboard: nothing moves.
                        if let slot, slot != from, CGRect(origin: .zero, size: proxy.size).contains(value.location) { onSwap(from, slot) }
                    } else if let slot, hypot(value.translation.width, value.translation.height) <= 10 {
                        selection = slot == selection ? nil : slot
                    }
                    drag = nil
                })
        }
        .aspectRatio(390 / (216 * keySize.heightMultiplier * (editor.options.numberRow ? 1.25 : 1)), contentMode: .fit)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func cap(_ keyFrame: KeyFrame, slot: Slot?, scale: CGFloat, isTarget: Bool, isRepeated: Bool) -> some View {
        let key = keyFrame.key
        let isSelected = slot != nil && slot == selection
        let shape = CapShape(outline: keyFrame.capPath(cornerRadius: 5 * scale).map { Path($0) }, cornerRadius: 7 * scale)
        let label = key.isLetter ? key.label.uppercased() : key.label
        return ZStack {
            shape.fill(isSelected ? AnyShapeStyle(accent) : AnyShapeStyle(Color(.systemGray4)))
            if isTarget { shape.stroke(accent, style: StrokeStyle(lineWidth: 2.5, dash: [5, 3])) }
            Group {
                if let symbol = key.symbolName {
                    Image(systemName: symbol).font(.system(size: 15 * scale))
                } else if key.action != .space {
                    Text(Key.displayed(label)).font(.system(size: (label.count > 1 ? 13 : 19) * scale)).lineLimit(1).minimumScaleFactor(0.5)
                }
            }
            .offset(y: key.hold.isEmpty ? 0 : 3 * scale)
            if slot != nil, let hint = key.holdHint {
                Text(Key.displayed(hint))
                    .font(.system(size: 10.5 * scale, weight: .semibold))
                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.white) : AnyShapeStyle(accent))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: keyFrame.tip > 0 ? .top : .topTrailing)
                    .padding(.top, keyFrame.tip > 0 ? keyFrame.tip * 0.4 : 1)
                    .padding(.trailing, keyFrame.tip > 0 ? 0 : 3 * scale)
            }
            if isRepeated {
                Circle().fill(.orange).frame(width: 6 * scale, height: 6 * scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, 4 * scale)
                    .padding(.top, keyFrame.tip > 0 ? keyFrame.tip : 4 * scale)
            }
        }
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .opacity(slot == nil ? 0.35 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(slot == nil)
        .accessibilityLabel(label)
        .accessibilityValue((isRepeated ? "mehrfach belegt, " : "") + (key.hold.isEmpty ? "nichts auf Halten" : "Halten: " + key.hold.joined(separator: " ")))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("board-\(key.id)")
        .accessibilityAction { if let slot { selection = slot } }
    }
}

#Preview {
    NavigationStack { SymbolArrangementView(language: .german) }
        .environmentObject(SettingsStore())
}
