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

    /// A match to select once `note` has loaded (from global search).
    var pendingSelection: (note: URL, range: NSRange)?

    /// Selects `range`, scrolls to it and flashes it.
    func select(_ range: NSRange) {
        guard let tv = textView, NSMaxRange(range) <= (tv.string as NSString).length else { return }
        tv.setSelectedRange(range)
        tv.scrollRangeToVisible(range)
        tv.window?.makeFirstResponder(tv)
        tv.showFindIndicator(for: range)
    }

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
        scroll.backgroundColor = EditorPalette.current.background

        // TextKit 1, so the outline can map character ranges to positions.
        let tv = NoteTextView(usingTextLayoutManager: false)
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
        tv.insertionPointColor = EditorPalette.current.text
        context.coordinator.observeStyle(tv, scroll: scroll)

        scroll.documentView = tv
        controller.textView = tv
        MainWindow.editor = controller
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scroll.documentView as? NSTextView else { return }
        controller.textView = tv
        (tv as? NoteTextView)?.noteURL = noteID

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
            if let pending = controller.pendingSelection, pending.note == noteID {
                controller.pendingSelection = nil
                let controller = controller
                DispatchQueue.main.async { controller.select(pending.range) }
            }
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

        nonisolated(unsafe) private var styleObserver: (any NSObjectProtocol)?

        /// Restyles the note when Settings → Styles changes.
        func observeStyle(_ tv: NSTextView, scroll: NSScrollView) {
            styleObserver = NotificationCenter.default.addObserver(
                forName: .noteStyleChanged, object: nil, queue: .main
            ) { [weak self, weak tv, weak scroll] _ in
                MainActor.assumeIsolated {
                    guard let self, let tv else { return }
                    scroll?.backgroundColor = EditorPalette.current.background
                    tv.insertionPointColor = EditorPalette.current.text
                    self.restyleAll(tv)
                }
            }
        }

        deinit {
            if let styleObserver { NotificationCenter.default.removeObserver(styleObserver) }
        }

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

/// Pasting an image saves it beside the note and inserts a link to it
/// (`PastedImage`); everything else pastes as plain text.
final class NoteTextView: NSTextView {
    var noteURL: URL?

    /// A plain-text view disables Paste when the clipboard holds only an
    /// image; QuickNotes can paste that.
    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(paste(_:)), isEditable, noteURL != nil,
           PastedImage.hasImage(on: .general) {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }

    // MARK: Cursor

    /// Views drawn over the text (the find bar) get the arrow cursor rather
    /// than the I-beam: the text view's tracking area still covers them.
    override func mouseMoved(with event: NSEvent) {
        if let cover = coveringView(at: event) { if !Self.isTextInput(cover) { NSCursor.arrow.set() }; return }
        super.mouseMoved(with: event)
    }

    override func cursorUpdate(with event: NSEvent) {
        if let cover = coveringView(at: event) { if !Self.isTextInput(cover) { NSCursor.arrow.set() }; return }
        super.cursorUpdate(with: event)
    }

    /// The view on top at the event's location, if it isn't this text view.
    private func coveringView(at event: NSEvent) -> NSView? {
        guard let content = window?.contentView else { return nil }
        let point = content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
        guard let hit = content.hitTest(point), hit !== self, !hit.isDescendant(of: self) else { return nil }
        return hit
    }

    private static func isTextInput(_ view: NSView) -> Bool {
        view is NSTextField || view is NSText
    }

    override func paste(_ sender: Any?) {
        if let noteURL, let markdown = PastedImage.markdown(from: .general, besideNote: noteURL) {
            insertText(markdown, replacementRange: selectedRange())
        } else {
            super.paste(sender)
        }
    }
}

extension FocusedValues {
    /// The main window's editor, for the Format and Find menus.
    @Entry var editor: EditorController?
}
