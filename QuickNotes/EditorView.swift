import SwiftUI
import AppKit
import Combine

/// Lets views outside the editor (the outline) drive the text view.
@MainActor
final class EditorController: ObservableObject {
    fileprivate(set) weak var textView: NSTextView?
    /// Format → Table… asks for a size first.
    @Published var showTableDialog = false
    let find = FindModel()

    init() { find.editor = self }

    var isEditing: Bool { textView?.window != nil }

    // MARK: Formatting

    func perform(_ action: FormatAction) {
        if action == .table { showTableDialog = isEditing; return }
        guard let tv = textView else { return }
        apply(MarkdownFormatting.edit(for: action, in: tv.string, selection: tv.selectedRange()), name: action.title)
    }

    func insertTable(columns: Int, rows: Int) {
        guard let tv = textView else { return }
        apply(MarkdownFormatting.insertTable(columns: columns, rows: rows, in: tv.string, selection: tv.selectedRange()),
              name: "Table")
    }

    /// Applies an edit as one undoable change and selects `edit.selection`.
    func apply(_ edit: TextEdit, name: String) {
        guard let tv = textView, NSMaxRange(edit.range) <= (tv.string as NSString).length else { return }
        guard tv.shouldChangeText(in: edit.range, replacementString: edit.replacement) else { return }
        tv.textStorage?.replaceCharacters(in: edit.range, with: edit.replacement)
        tv.didChangeText()
        tv.undoManager?.setActionName(name)
        tv.setSelectedRange(edit.selection)
        tv.scrollRangeToVisible(edit.selection)
        tv.window?.makeFirstResponder(tv)
    }

    fileprivate func textDidChange() { find.refresh(keepingSelection: true) }

    /// Moves the caret to `range`, scrolls it to the top of the editor and
    /// flashes it.
    func reveal(_ range: NSRange) {
        guard let tv = textView, let lm = tv.layoutManager, let tc = tv.textContainer,
              NSMaxRange(range) <= (tv.string as NSString).length else { return }
        lm.ensureLayout(for: tc)
        let glyphs = lm.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        let rect = lm.boundingRect(forGlyphRange: glyphs, in: tc)
        tv.scroll(NSPoint(x: 0, y: max(rect.minY + tv.textContainerOrigin.y - 8, 0)))
        tv.setSelectedRange(NSRange(location: range.location, length: 0))
        tv.window?.makeFirstResponder(tv)
        tv.showFindIndicator(for: range)
    }
}

/// Plain-text Markdown editor with live syntax styling. The file on disk
/// stays plain text; styling is display-only.
struct MarkdownEditor: NSViewRepresentable {
    @Binding var text: String
    /// Identity of the open note; a change resets caret/scroll and focuses.
    let noteID: URL
    let controller: EditorController

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor

        // TextKit 1, so the outline can map character ranges to positions.
        let tv = NSTextView(usingTextLayoutManager: false)
        tv.minSize = .zero
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.textContainerInset = NSSize(width: 12, height: 12)
        tv.isRichText = false
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.usesFindBar = false // QuickNotes has its own find bar (FindBar)
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.drawsBackground = false
        tv.typingAttributes = MarkdownHighlighter.baseAttributes
        tv.delegate = context.coordinator
        tv.textStorage?.delegate = context.coordinator
        tv.setAccessibilityIdentifier("noteEditor")

        scroll.documentView = tv
        controller.textView = tv
        MainWindow.editor = controller
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scroll.documentView as? NSTextView else { return }
        controller.textView = tv

        let switchedNote = context.coordinator.noteID != noteID
        if switchedNote || tv.string != text {
            tv.string = text
            context.coordinator.restyleAll(tv)
        }
        if switchedNote {
            context.coordinator.noteID = noteID
            tv.undoManager?.removeAllActions()
            tv.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
            tv.scroll(.zero)
            DispatchQueue.main.async { tv.window?.makeFirstResponder(tv) }
        }
        if switchedNote {
            let find = controller.find
            DispatchQueue.main.async { find.refresh(keepingSelection: false) }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
        var parent: MarkdownEditor
        var noteID: URL?
        private let styler = EditorStyler()
        /// Text edited since the last restyle (new range, length change);
        /// nil plus `needsFullRestyle` when several edits piled up.
        private var pendingEdit: (range: NSRange, delta: Int)?
        private var needsFullRestyle = false

        init(_ parent: MarkdownEditor) { self.parent = parent }

        func restyleAll(_ tv: NSTextView) {
            guard let storage = tv.textStorage else { return }
            pendingEdit = nil
            needsFullRestyle = false
            styler.restyleAll(storage)
            tv.typingAttributes = MarkdownHighlighter.baseAttributes
        }

        func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                         range editedRange: NSRange, changeInLength delta: Int) {
            guard editedMask.contains(.editedCharacters) else { return } // our own styling
            if pendingEdit == nil, !needsFullRestyle {
                pendingEdit = (editedRange, delta)
            } else {
                pendingEdit = nil
                needsFullRestyle = true
            }
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            // Don't restyle mid-composition (e.g. dead keys, IME input).
            if !tv.hasMarkedText(), let storage = tv.textStorage {
                if let edit = pendingEdit, !needsFullRestyle {
                    pendingEdit = nil
                    styler.restyle(storage, edited: edit.range, changeInLength: edit.delta)
                    tv.typingAttributes = MarkdownHighlighter.baseAttributes
                } else if needsFullRestyle || pendingEdit != nil {
                    restyleAll(tv)
                }
            }
            parent.text = tv.string
            parent.controller.textDidChange()
        }
    }
}

extension FocusedValues {
    /// The main window's editor, for the Format and Find menus.
    @Entry var editor: EditorController?
}
