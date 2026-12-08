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

/// Find and replace, floating at the top right of the editor.
struct FindBar: View {
    @ObservedObject var find: FindModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    find.showsReplace.toggle()
                } label: {
                    Image(systemName: find.showsReplace ? "chevron.down" : "chevron.right")
                        .frame(width: 12)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(find.showsReplace ? "Hide Replace" : "Show Replace")
                .accessibilityIdentifier("toggleReplace")

                TextField("Find", text: $find.query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                    .focused($focused)
                    .onSubmit { find.next() }
                    .accessibilityIdentifier("findField")

                Button { find.toggleMatchCase() } label: {
                    Text("Aa").font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(find.matchCase ? Color.accentColor : Color.secondary)
                .help(find.matchCase ? "Match Case: on" : "Match Case: off")
                .accessibilityLabel("Match Case")
                .accessibilityValue(find.matchCase ? "on" : "off")
                .accessibilityIdentifier("matchCase")

                Text(find.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .frame(width: 70, alignment: .trailing)
                    .accessibilityLabel("Matches")
                    .accessibilityValue(find.status)
                    .accessibilityIdentifier("findCount")

                Button { find.previous() } label: { Image(systemName: "chevron.up") }
                    .buttonStyle(.borderless)
                    .disabled(find.matches.isEmpty)
                    .help("Previous Match (⇧⌘G)")
                    .accessibilityIdentifier("findPrevious")
                Button { find.next() } label: { Image(systemName: "chevron.down") }
                    .buttonStyle(.borderless)
                    .disabled(find.matches.isEmpty)
                    .help("Next Match (⌘G or Return)")
                    .accessibilityIdentifier("findNext")
                Button { find.close() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.borderless)
                    .help("Close (Esc)")
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("closeFind")
            }
            if find.showsReplace {
                HStack(spacing: 6) {
                    Spacer().frame(width: 18)
                    TextField("Replace", text: $find.replacement)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 180)
                        .onSubmit { find.replaceCurrent() }
                        .accessibilityIdentifier("replaceField")
                    Button("Replace") { find.replaceCurrent() }
                        .disabled(find.current == nil)
                        .accessibilityIdentifier("replaceOne")
                    Button("All") { find.replaceAll() }
                        .disabled(find.matches.isEmpty)
                        .help("Replace All")
                        .accessibilityIdentifier("replaceAll")
                }
                .controlSize(.small)
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
        .shadow(radius: 4, y: 2)
        .onChange(of: find.focusRequest, initial: true) { focused = true }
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
