import SwiftUI
import KeyboardCore

/// „Tastenanordnung“ – picks between an even grid and rows offset like on an ordinary
/// keyboard, each shown as a preview drawn with the keyboard's own geometry.
struct KeyArrangementView: View {

    @EnvironmentObject private var settings: SettingsStore

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                option(staggered: false, title: "Raster",
                       detail: "Die Reihen füllen die Breite gleichmäßig. Mit Umlaut-Tasten stehen die Buchstaben gerade untereinander.")
                option(staggered: true, title: "Versetzt",
                       detail: "Die Reihen sind wie auf einer normalen Tastatur um eine halbe Taste verschoben, mit etwas Abstand neben ⇧ und ⌫. Umlaute, Komma und Punkt bleiben direkt erreichbar.")
            }
            .padding(20)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Tastenanordnung")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func option(staggered: Bool, title: String, detail: String) -> some View {
        let isSelected = settings.staggeredRows == staggered
        return Button {
            withAnimation(.snappy) { settings.staggeredRows = staggered }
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
                                staggeredRows: staggered,
                                numberRow: settings.numberRow,
                                emojiKey: settings.emojiKey)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(settings.accent.color, lineWidth: isSelected ? 3 : 0)
                    }
                HStack {
                    Text(title).font(.headline)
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
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(staggered ? "arrangement-staggered" : "arrangement-grid")
    }
}

#Preview {
    NavigationStack { KeyArrangementView() }
        .environmentObject(SettingsStore())
}
