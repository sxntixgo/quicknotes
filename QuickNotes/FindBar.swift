import SwiftUI
import AppKit
import Combine

/// State of the find bar; searches the editor's text view.
@MainActor
final class FindModel: ObservableObject {
    weak var editor: EditorController?

    @Published private(set) var isVisible = false
    @Published var showsReplace = false
    @Published var query = "" { didSet { if query != oldValue { refresh(keepingSelection: false) } } }
    @Published var replacement = ""
    @Published var matchCase = false { didSet { if matchCase != oldValue { refresh(keepingSelection: false) } } }
    @Published private(set) var matches: [NSRange] = []
    @Published private(set) var current: Int?
    /// Bumped to move keyboard focus into the find field.
    @Published private(set) var focusRequest = 0

    private var textView: NSTextView? { editor?.textView }

    var status: String {
        guard !query.isEmpty else { return "" }
        guard let current, !matches.isEmpty else { return "No results" }
        return "\(current + 1) of \(matches.count)"
    }

    func open(replace: Bool) {
        isVisible = true
        if replace { showsReplace = true }
        if let tv = textView, tv.selectedRange().length > 0 {
            let selected = (tv.string as NSString).substring(with: tv.selectedRange())
            if !selected.contains("\n") { query = selected }
        }
        refresh(keepingSelection: false)
        focusRequest += 1
    }

    func close() {
        isVisible = false
        clearHighlights()
        if let tv = textView { tv.window?.makeFirstResponder(tv) }
    }

    func toggleMatchCase() { matchCase.toggle() }

    func next() { step(+1) }
    func previous() { step(-1) }

    func replaceCurrent() {
        guard let editor, let i = current, i < matches.count else { return }
        let r = matches[i]
        let after = r.location + (replacement as NSString).length
        editor.apply(TextEdit(range: r, replacement: replacement, selection: NSRange(location: after, length: 0)),
                     name: "Replace")
        recompute()
        select(TextSearch.index(of: matches, from: after))
    }

    func replaceAll() {
        guard let editor, let tv = textView, !matches.isEmpty else { return }
        let (text, _) = TextSearch.replacingAll(query, with: replacement, in: tv.string, matchCase: matchCase)
        let caret = min(tv.selectedRange().location, (text as NSString).length)
        editor.apply(TextEdit(range: NSRange(location: 0, length: (tv.string as NSString).length),
                              replacement: text, selection: NSRange(location: caret, length: 0)),
                     name: "Replace All")
        recompute()
        select(TextSearch.index(of: matches, from: caret))
    }

    /// Re-runs the search. After an edit (`keepingSelection`) the current
    /// match is the one at or after the caret but isn't selected.
    func refresh(keepingSelection: Bool) {
        guard isVisible else { return }
        recompute()
        let from = textView?.selectedRange().location ?? 0
        let index = TextSearch.index(of: matches, from: from)
        if keepingSelection {
            current = index
            highlight()
        } else {
            select(index)
        }
    }

    // MARK: Private

    private func recompute() {
        matches = TextSearch.matches(of: query, in: textView?.string ?? "", matchCase: matchCase)
    }

    private func step(_ delta: Int) {
        guard !matches.isEmpty else { return }
        select(((current ?? -delta) + delta + matches.count) % matches.count)
    }

    /// Selects match `index` in the editor, scrolls to it and flashes it.
    private func select(_ index: Int?) {
        current = index
        highlight()
        guard let index, let tv = textView, index < matches.count else { return }
        let r = matches[index]
        tv.setSelectedRange(r)
        tv.scrollRangeToVisible(r)
        tv.showFindIndicator(for: r)
    }

    private func highlight() {
        guard let tv = textView, let lm = tv.layoutManager else { return }
        clearHighlights()
        for (i, r) in matches.enumerated() {
            let color = i == current ? NSColor.systemOrange.withAlphaComponent(0.55)
                                     : NSColor.systemYellow.withAlphaComponent(0.35)
            lm.addTemporaryAttribute(.backgroundColor, value: color, forCharacterRange: r)
        }
    }

    private func clearHighlights() {
        guard let tv = textView, let lm = tv.layoutManager else { return }
        lm.removeTemporaryAttribute(.backgroundColor,
                                    forCharacterRange: NSRange(location: 0, length: (tv.string as NSString).length))
    }
}

/// Find and replace, at the top right of the editor, built from standard
/// macOS controls: a search field, Previous/Next as one segmented control,
/// a Match Case toggle and a Done button, as in Safari's and Xcode's find bars.
struct FindBar: View {
    @ObservedObject var find: FindModel

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                Button {
                    find.showsReplace.toggle()
                } label: {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(find.showsReplace ? 90 : 0))
                }
                .buttonStyle(.borderless)
                .help(find.showsReplace ? "Hide Replace" : "Show Replace")
                .accessibilityLabel(find.showsReplace ? "Hide Replace" : "Show Replace")
                .accessibilityIdentifier("toggleReplace")

                FindSearchField(find: find)
                    .frame(width: 200)

                Toggle(isOn: $find.matchCase) { Text("Aa") }
                    .toggleStyle(.button)
                    .help("Match Case")
                    .accessibilityLabel("Match Case")
                    .accessibilityIdentifier("matchCase")

                ControlGroup {
                    Button { find.previous() } label: { Image(systemName: "chevron.left") }
                        .help("Previous Match (⇧⌘G)")
                        .accessibilityLabel("Previous Match")
                        .accessibilityIdentifier("findPrevious")
                    Button { find.next() } label: { Image(systemName: "chevron.right") }
                        .help("Next Match (⌘G or Return)")
                        .accessibilityLabel("Next Match")
                        .accessibilityIdentifier("findNext")
                }
                .disabled(find.matches.isEmpty)
                .fixedSize()

                Button("Done") { find.close() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("closeFind")
            }
            if find.showsReplace {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    TextField("Replace", text: $find.replacement)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                        .onSubmit { find.replaceCurrent() }
                        .accessibilityIdentifier("replaceField")
                    Button("Replace") { find.replaceCurrent() }
                        .disabled(find.current == nil)
                        .accessibilityIdentifier("replaceOne")
                        .gridCellColumns(2)
                    Button("All") { find.replaceAll() }
                        .disabled(find.matches.isEmpty)
                        .help("Replace All")
                        .accessibilityLabel("Replace All")
                        .accessibilityIdentifier("replaceAll")
                }
            }
        }
        .controlSize(.regular)
        .padding(10)
        .background(.bar, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
    }
}

/// An `NSSearchField` (magnifying glass, clear button, match count inside
/// the field). Return goes to the next match; Esc closes the find bar.
private struct FindSearchField: NSViewRepresentable {
    @ObservedObject var find: FindModel

    func makeCoordinator() -> Coordinator { Coordinator(find: find) }

    func makeNSView(context: Context) -> FocusingSearchField {
        let field = FocusingSearchField()
        field.placeholderString = "Find"
        field.sendsSearchStringImmediately = true
        field.delegate = context.coordinator
        field.setAccessibilityIdentifier("findField")
        (field.cell as? NSSearchFieldCell)?.searchMenuTemplate = nil
        return field
    }

    func updateNSView(_ field: FocusingSearchField, context: Context) {
        context.coordinator.find = find
        if field.stringValue != find.query { field.stringValue = find.query }
        if context.coordinator.focusRequest != find.focusRequest {
            context.coordinator.focusRequest = find.focusRequest
            field.requestFocus()
        }
    }

    /// Takes the keyboard focus when asked, waiting until it's in a window.
    final class FocusingSearchField: NSSearchField {
        private var wantsFocus = false

        func requestFocus() {
            wantsFocus = true
            DispatchQueue.main.async { [weak self] in self?.focusIfPossible() }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            focusIfPossible()
        }

        private func focusIfPossible() {
            guard wantsFocus, let window else { return }
            wantsFocus = false
            window.makeFirstResponder(self)
            currentEditor()?.selectAll(nil)
        }
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var find: FindModel
        var focusRequest = -1

        init(find: FindModel) { self.find = find }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSSearchField else { return }
            find.query = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)): find.next(); return true
            case #selector(NSResponder.cancelOperation(_:)): find.close(); return true
            default: return false
            }
        }
    }
}

/// The match count ("2 of 3"), shown under the find bar.
private struct FindStatus: View {
    @ObservedObject var find: FindModel

    var body: some View {
        Text(find.status)
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .accessibilityLabel("Matches")
            .accessibilityValue(find.status)
            .accessibilityIdentifier("findCount")
    }
}

/// Shows the find bar while it's open.
struct FindOverlay: View {
    @ObservedObject var find: FindModel

    var body: some View {
        if find.isVisible {
            VStack(alignment: .trailing, spacing: 4) {
                FindBar(find: find)
                if !find.query.isEmpty { FindStatus(find: find).padding(.trailing, 6) }
            }
            .padding(10)
        }
    }
}

/// Asks for a table's size. Rows include the header row.
struct TableDialog: View {
    let onInsert: (_ columns: Int, _ rows: Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var columns = "3"
    @State private var rows = "3"

    private static let columnRange = 1...20
    private static let rowRange = 1...100

    private var size: (Int, Int)? {
        guard let c = Int(columns), let r = Int(rows),
              Self.columnRange.contains(c), Self.rowRange.contains(r) else { return nil }
        return (c, r)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Insert Table").font(.headline)
            Grid(alignment: .leading, verticalSpacing: 10) {
                row("Columns", text: $columns, range: Self.columnRange, id: "tableColumns")
                row("Rows (including header)", text: $rows, range: Self.rowRange, id: "tableRows")
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Insert") {
                    guard let (c, r) = size else { return }
                    dismiss()
                    onInsert(c, r)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(size == nil)
                .accessibilityIdentifier("insertTable")
            }
        }
        .padding(20)
        .frame(width: 320)
    }

    private func row(_ title: String, text: Binding<String>, range: ClosedRange<Int>, id: String) -> some View {
        GridRow {
            Text(title)
            TextField(title, text: text)
                .labelsHidden()
                .frame(width: 56)
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier(id)
            Stepper(title, value: Binding(
                get: { Int(text.wrappedValue) ?? range.lowerBound },
                set: { text.wrappedValue = String(min(max($0, range.lowerBound), range.upperBound)) }
            ), in: range)
            .labelsHidden()
        }
    }
}
