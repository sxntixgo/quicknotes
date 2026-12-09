import SwiftUI
import Combine

/// The sidebar's "search all notes" field and its results. Searching runs
/// in the background once typing pauses.
@MainActor
final class NoteSearchModel: ObservableObject {
    static let shared = NoteSearchModel(store: .shared)
    static let typingPause: Duration = .milliseconds(150)

    @Published var query = "" { didSet { if query != oldValue { schedule() } } }
    @Published private(set) var results: [NoteSearch.Result] = []
    @Published private(set) var isSearching = false
    /// Whether the search field is showing (magnifying glass button, ⇧⌘L).
    @Published private(set) var isOpen = false
    /// Bumped to move the keyboard focus to the search field.
    @Published private(set) var focusRequest = 0

    var isActive: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private let store: NoteStore
    private var task: Task<Void, Never>?

    init(store: NoteStore) { self.store = store }

    func open() {
        isOpen = true
        focusRequest += 1
    }

    /// Hides the field and its results, back to the notes list.
    func close() {
        isOpen = false
        query = ""
    }

    /// The button and the shortcut both open and close the field.
    func toggle() { isOpen ? close() : open() }

    /// Runs the search now (tests, and after the notes change).
    func searchNow() async {
        task?.cancel()
        await run(query)
    }

    private func schedule() {
        task?.cancel()
        let query = self.query
        task = Task { [weak self] in
            try? await Task.sleep(for: Self.typingPause)
            guard !Task.isCancelled else { return }
            await self?.run(query)
        }
    }

    private func run(_ query: String) async {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            results = []
            isSearching = false
            return
        }
        isSearching = true
        let notes = store.notes
        var folders: [URL: String] = [:]
        for folder in store.folders { for note in folder.notes { folders[note.id] = folder.name } }
        let open = store.selectedNoteID, text = store.text
        let found = await Task.detached(priority: .userInitiated) {
            NoteSearch.search(query, in: NoteSearch.sources(for: notes, folders: folders, openNote: open, openText: text))
        }.value
        guard !Task.isCancelled, query == self.query else { return }
        results = found
        isSearching = false
    }

    /// Opens `note` in the editor and selects `range` (a match), or just
    /// opens it for a file-name match.
    func open(_ note: URL, selecting range: NSRange?) {
        if UserDefaults.standard.string(forKey: ViewMode.storageKey) == ViewMode.preview.rawValue {
            UserDefaults.standard.set(ViewMode.edit.rawValue, forKey: ViewMode.storageKey)
        }
        let editor = MainWindow.editor
        if store.selectedNoteID == note {
            if let range { editor?.select(range) }
        } else {
            editor?.pendingSelection = range.map { (note, $0) }
            store.selectedNoteID = note
        }
    }
}
