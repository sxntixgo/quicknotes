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

/// Find and replace, at the top right of the editor. The find row holds the
/// field, Match Case, previous/next, the match count and close (×); the
/// replace row lines up under it with Replace and Replace All. Buttons use
/// the same style as the toolbar and the formatting bar.
struct FindBar: View {
    @ObservedObject var find: FindModel
    @ObservedObject private var shortcuts = FormatShortcuts.shared

    private static let fieldWidth: CGFloat = 220

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Button {
                    find.showsReplace.toggle()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .rotationEffect(.degrees(find.showsReplace ? 90 : 0))
                }
                .help(find.showsReplace ? "Hide Replace" : "Show Replace")
                .accessibilityLabel(find.showsReplace ? "Hide Replace" : "Show Replace")
                .accessibilityIdentifier("toggleReplace")

                FindTextField(find: find, role: .find)
                    .frame(width: Self.fieldWidth)

                Button { find.matchCase.toggle() } label: {
                    Text("Aa").font(.system(size: 13, weight: .medium))
                }
                .buttonStyle(.chrome(isOn: find.matchCase))
                .help("Match Case")
                .accessibilityLabel("Match Case")
                .accessibilityIdentifier("matchCase")

                Group {
                    Button { find.previous() } label: { Image(systemName: "chevron.up") }
                        .help("Previous Match (\(shortcuts[AppShortcut.findPrevious].display))")
                        .accessibilityLabel("Previous Match")
                        .accessibilityIdentifier("findPrevious")
                    Button { find.next() } label: { Image(systemName: "chevron.down") }
                        .help("Next Match (\(shortcuts[AppShortcut.findNext].display) or Return)")
                        .accessibilityLabel("Next Match")
                        .accessibilityIdentifier("findNext")
                }
                .disabled(find.matches.isEmpty)

                FindStatus(find: find)
                    .frame(minWidth: 64, alignment: .center)

                Spacer(minLength: 0)

                Button { find.close() } label: { Image(systemName: "xmark") }
                    .keyboardShortcut(.cancelAction)
                    .help("Close (Esc)")
                    .accessibilityLabel("Close Find")
                    .accessibilityIdentifier("closeFind")
            }
            if find.showsReplace {
                HStack(spacing: 4) {
                    Color.clear.frame(width: 28, height: 1)
                    FindTextField(find: find, role: .replace)
                        .frame(width: Self.fieldWidth)
                    Button("Replace") { find.replaceCurrent() }
                        .buttonStyle(.chromeText)
                        .disabled(find.current == nil)
                        .accessibilityIdentifier("replaceOne")
                    Button("Replace All") { find.replaceAll() }
                        .buttonStyle(.chromeText)
                        .disabled(find.matches.isEmpty)
                        .accessibilityIdentifier("replaceAll")
                    Spacer(minLength: 0)
                }
            }
        }
        .buttonStyle(.chrome)
        .fixedSize()
        .padding(8)
        .background(.bar, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
    }
}

/// The find and replace fields: `NSSearchField`s, so both have the same
/// rounded shape and clear button. Return finds the next match (or
/// replaces it, in the replace field); Esc closes the find bar.
private struct FindTextField: NSViewRepresentable {
    enum Role { case find, replace }

    @ObservedObject var find: FindModel
    let role: Role

    func makeCoordinator() -> Coordinator { Coordinator(find: find, role: role) }

    func makeNSView(context: Context) -> FocusingSearchField {
        let field = FocusingSearchField()
        field.sendsSearchStringImmediately = true
        field.delegate = context.coordinator
        let cell = field.cell as? NSSearchFieldCell
        cell?.searchMenuTemplate = nil
        switch role {
        case .find:
            field.placeholderString = "Find"
            field.setAccessibilityIdentifier("findField")
        case .replace:
            field.placeholderString = "Replace"
            field.setAccessibilityIdentifier("replaceField")
            cell?.searchButtonCell?.image = NSImage(systemSymbolName: "arrow.2.squarepath",
                                                    accessibilityDescription: "Replace")
        }
        return field
    }

    func updateNSView(_ field: FocusingSearchField, context: Context) {
        context.coordinator.find = find
        let value = role == .find ? find.query : find.replacement
        if field.stringValue != value { field.stringValue = value }
        if role == .find, context.coordinator.focusRequest != find.focusRequest {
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
        let role: Role
        var focusRequest = -1

        init(find: FindModel, role: Role) {
            self.find = find
            self.role = role
        }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSSearchField else { return }
            switch role {
            case .find: find.query = field.stringValue
            case .replace: find.replacement = field.stringValue
            }
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                role == .find ? find.next() : find.replaceCurrent()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                find.close()
                return true
            default:
                return false
            }
        }
    }
}

/// The match count ("2 of 3"), in the find row.
private struct FindStatus: View {
    @ObservedObject var find: FindModel

    var body: some View {
        Text(find.status)
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)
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
            FindBar(find: find).padding(10)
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
