import Foundation

/// The text of the emoji search field. An `InputController` types into it like into any app's
/// field, so shift, symbols, glides, held delete and the space bar's cursor all work there.
final class SearchText: TextProxy {
    private(set) var textBefore = ""
    private(set) var textAfter = ""
    var onChange: (() -> Void)?

    var text: String { textBefore + textAfter }

    func insert(_ text: String) {
        textBefore += text
        onChange?()
    }

    func deleteBackward() {
        guard !textBefore.isEmpty else { return }
        textBefore.removeLast()
        onChange?()
    }

    func moveCursor(by offset: Int) {
        let all = text
        let position = max(0, min(all.count, textBefore.count + offset))
        textBefore = String(all.prefix(position))
        textAfter = String(all.dropFirst(position))
        onChange?()
    }

    func clear() {
        textBefore = ""
        textAfter = ""
        onChange?()
    }
}
