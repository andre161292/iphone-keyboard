import SwiftUI
import KeyboardCore

/// „Tastenanordnung“ – picks between an even grid, rows offset like on an ordinary
/// keyboard and a honeycomb, each shown as a preview drawn with the keyboard's own geometry.
struct KeyArrangementView: View {

    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                ForEach(KeyArrangement.allCases) { arrangement in
                    option(arrangement, detail: detail(for: arrangement))
                    // Without the umlaut keys y sits below s anyway.
                    if arrangement == .staggered, settings.keyArrangement == .staggered,
                       settings.isEnabled(.german), settings.germanUmlautKeys {
                        compactShiftToggle
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Tastenanordnung")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var compactShiftToggle: some View {
        Toggle(isOn: $settings.compactShift.animation(.snappy)) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Schmale Umschalttaste")
                Text("Y steht direkt unter S, X unter D und so weiter. ⌫ wird dafür breiter.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityIdentifier("compact-shift")
    }

    private func detail(for arrangement: KeyArrangement) -> String {
        switch arrangement {
        case .grid:
            return "Die Reihen füllen die Breite gleichmäßig. Mit Umlaut-Tasten stehen die Buchstaben gerade untereinander."
        case .staggered:
            return "Die Reihen sind wie auf einer normalen Tastatur um eine halbe Taste verschoben, mit etwas Abstand neben ⇧ und ⌫. Umlaute, Komma und Punkt bleiben direkt erreichbar."
        case .honeycomb:
            return "Sechseckige Tasten, die ineinandergreifen. Die Reihenfolge der Buchstaben bleibt dieselbe, jede Reihe ist um eine halbe Wabe verschoben."
        }
    }

    private func option(_ arrangement: KeyArrangement, detail: String) -> some View {
        let isSelected = settings.keyArrangement == arrangement
        return Button {
            withAnimation(.snappy) { settings.keyArrangement = arrangement }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                KeyboardPreview(accent: settings.accent,
                                keySize: settings.keySize,
                                scheme: settings.theme.colorScheme,
                                showsCommaKey: settings.commaKey,
                                emojiOnCommaKey: settings.emojiOnCommaKey,
                                language: settings.currentLanguage,
                                showsLanguageName: settings.enabledLanguages.count > 1,
                                germanUmlautKeys: settings.germanUmlautKeys,
                                arrangement: arrangement,
                                numberRow: settings.numberRow,
                                emojiKey: settings.emojiKey,
                                compactShift: settings.compactShift)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(settings.accent.color, lineWidth: isSelected ? 3 : 0)
                    }
                HStack {
                    Text(arrangement.title).font(.headline)
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? settings.accent.color : Color.secondary)
                }
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(arrangement.title)
        .accessibilityHint(detail)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("arrangement-\(arrangement.rawValue)")
    }
}

#Preview {
    NavigationStack { KeyArrangementView() }
        .environmentObject(SettingsStore())
}
