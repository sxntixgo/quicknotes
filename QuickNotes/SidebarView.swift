import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var store: NoteStore
    @ObservedObject private var search = NoteSearchModel.shared
    @ObservedObject private var hotKey = HotKeySettings.shared
    @AppStorage(NoteDateFormat.storageKey) private var dateFormat: NoteDateFormat = .system
    @AppStorage(NoteDateFormat.showKey) private var showDates = true
    @ObservedObject private var shortcuts = FormatShortcuts.shared
    @State private var collapsed: Set<URL> = []
    @State private var errorMessage: String?
    @State private var shownPath: URL?

    /// The list sets its selection during a view update; switching notes
    /// publishes the store, so apply it on the next run-loop turn instead.
    /// Folder rows can't be opened, so selecting one is ignored.
    private var selection: Binding<URL?> {
        Binding(
            get: { store.selectedNoteID },
            set: { id in
                guard id == nil || store.notes.contains(where: { $0.id == id }) else { return }
                DispatchQueue.main.async { store.selectedNoteID = id }
            }
        )
    }

    var body: some View {
        Group {
            if search.isOpen && search.isActive { SearchResultsView(search: search) } else { notesList }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 6) {
                HStack(spacing: 2) {
                    VaultSwitcher(vaults: .shared)
                    Spacer()
                    headerButtons
                }
                if search.isOpen { SearchAllField(search: search) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
        }
        .onChange(of: store.notes) { if search.isActive { Task { await search.searchNow() } } }
        .navigationTitle("Notes")
    }

    private var notesList: some View {
        List(selection: selection) {
            ForEach(store.folders) { folder in
                DisclosureGroup(isExpanded: expanded(folder.id)) {
                    ForEach(folder.notes) { noteRow($0) }
                } label: {
                    folderRow(folder)
                }
            }
            ForEach(store.rootNotes) { noteRow($0) }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("notesList")
        .overlay {
            if store.notes.isEmpty && store.folders.isEmpty {
                VStack(spacing: 6) {
                    Text("No notes yet")
                        .foregroundStyle(.secondary)
                    Text("\(hotKey.shortcut.display) or ⌘N")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .alert("Full Path", isPresented: Binding(
            get: { shownPath != nil },
            set: { if !$0 { shownPath = nil } }
        ), presenting: shownPath) { url in
            Button("Copy") { NotePath.copy(url) }
            Button("OK", role: .cancel) {}
        } message: { url in
            Text(url.path)
        }
        .alert("Couldn’t Rename", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    /// New Folder and New Note, beside the vault name.
    private var headerButtons: some View {
        Group {
            Button {
                search.toggle()
            } label: {
                Label("Search All Notes", systemImage: "magnifyingglass")
            }
            .buttonStyle(.chrome(isOn: search.isOpen))
            .accessibilityIdentifier("searchAllButton")
            .help("Search All Notes (\(shortcuts[.searchAllNotes].display))")

            Button {
                store.newFolderAndRename()
            } label: {
                Label("New Folder", systemImage: "folder.badge.plus")
            }
            .accessibilityIdentifier("newFolderButton")
            .help("New Folder (\(shortcuts[.newFolder].display))")

            Button {
                store.newNoteInMainWindow(in: store.currentFolder)
            } label: {
                Label("New Note", systemImage: "square.and.pencil")
            }
            .accessibilityIdentifier("newNoteButton")
            .help("New Note (\(shortcuts[.newNote].display), or \(hotKey.shortcut.display) from anywhere)")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.chrome)
    }

    // MARK: Rows

    private func noteRow(_ note: Note) -> some View {
        Group {
            if store.renamingID == note.id {
                RenameField(name: note.title) { commitRename(note.id, $0) }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.title)
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    if showDates {
                        Text(dateFormat.string(from: note.modifiedDate))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .tag(note.id)
        .draggable(note.id)
        .contextMenu {
            Button("Rename") { store.renamingID = note.id }
            Menu("Move to") {
                let current = store.folder(containing: note.id)
                Button("Notes (top level)") { perform { _ = try store.move(note: note.id, to: nil) } }
                    .disabled(current == nil)
                if !store.folders.isEmpty { Divider() }
                ForEach(store.folders) { folder in
                    Button(folder.name) { perform { _ = try store.move(note: note.id, to: folder.id) } }
                        .disabled(current == folder.id)
                }
            }
            Divider()
            Button("Show in Finder") { NotePath.showInFinder(note.id) }
            Button("Show Full Path") { shownPath = note.id }
            Button("Copy Full Path") { NotePath.copy(note.id) }
            Divider()
            Button("Move to Trash", role: .destructive) { perform { try store.moveToTrash(note.id) } }
        }
    }

    private func folderRow(_ folder: NoteFolder) -> some View {
        Group {
            if store.renamingID == folder.id {
                RenameField(name: folder.name) { commitRename(folder.id, $0) }
            } else {
                Label(folder.name, systemImage: "folder")
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            perform { for url in urls { _ = try store.move(note: url, to: folder.id) } }
            return true
        }
        .contextMenu {
            Button("New Note in Folder") {
                collapsed.remove(folder.id)
                store.newNoteInMainWindow(in: folder.id)
            }
            Button("Rename") { store.renamingID = folder.id }
            Divider()
            Button("Show in Finder") { NotePath.showInFinder(folder.id) }
            Divider()
            Button("Move to Trash", role: .destructive) { perform { try store.moveToTrash(folder.id) } }
        }
    }

    // MARK: Helpers

    private func expanded(_ id: URL) -> Binding<Bool> {
        Binding(
            get: { !collapsed.contains(id) },
            set: { isOpen in if isOpen { collapsed.remove(id) } else { collapsed.insert(id) } }
        )
    }

    /// Commits an inline rename. Called once per edit (Return or focus loss).
    private func commitRename(_ id: URL, _ name: String?) {
        guard store.renamingID == id else { return }
        store.renamingID = nil
        guard let name else { return } // cancelled
        perform {
            if store.folders.contains(where: { $0.id == id }) {
                _ = try store.renameFolder(id, to: name)
            } else {
                _ = try store.rename(note: id, to: name)
            }
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() } catch { errorMessage = error.localizedDescription }
    }
}

/// Inline name editor. Return or clicking away commits; Escape cancels (nil).
private struct RenameField: View {
    @State var name: String
    let onCommit: (String?) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Name", text: $name)
            .textFieldStyle(.roundedBorder)
            .focused($focused)
            .accessibilityIdentifier("renameField")
            .onSubmit { onCommit(name) }
            .onExitCommand { onCommit(nil) }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { onCommit(name) }
            }
            .onAppear { focused = true }
    }
}

/// The search all notes field, under the vault name. × (or Esc, or the
/// shortcut again) closes it.
private struct SearchAllField: View {
    @ObservedObject var search: NoteSearchModel
    @ObservedObject private var shortcuts = FormatShortcuts.shared
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search All Notes", text: $search.query)
                .textFieldStyle(.plain)
                .focused($focused)
                .onExitCommand { search.close() }
                .accessibilityIdentifier("searchAllField")
            Button { search.close() } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.chrome)
            .help("Close Search (\(shortcuts[.searchAllNotes].display) or Esc)")
            .accessibilityLabel("Close Search")
            .accessibilityIdentifier("closeSearchAll")
        }
        .padding(.leading, 8)
        .background(Capsule().fill(.primary.opacity(0.07)))
        .overlay(Capsule().strokeBorder(focused ? Color.accentColor.opacity(0.6) : .clear))
        // Focus once the field is in the window (not while it's being added).
        .onAppear { DispatchQueue.main.async { focused = true } }
        .onChange(of: search.focusRequest) { DispatchQueue.main.async { focused = true } }
    }
}

/// Global search results: each note with its matching lines. Clicking a
/// line opens the note with that match selected.
private struct SearchResultsView: View {
    @ObservedObject var search: NoteSearchModel

    var body: some View {
        List {
            ForEach(search.results) { result in
                VStack(alignment: .leading, spacing: 3) {
                    Button { search.open(result.id, selecting: result.snippets.first?.range) } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(highlighted(result.title))
                                .font(.system(size: 13, weight: .medium))
                                .lineLimit(1)
                            Text(subtitle(result))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("searchResult.\(result.title)")
                    ForEach(result.snippets, id: \.range.location) { snippet in
                        Button { search.open(result.id, selecting: snippet.range) } label: {
                            Text(highlighted(snippet.line))
                                .font(.caption)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("searchSnippet")
                    }
                }
                .buttonStyle(.plain)
                .padding(.vertical, 2)
            }
        }
        .listStyle(.sidebar)
        .accessibilityIdentifier("searchResults")
        .overlay {
            if search.results.isEmpty && !search.isSearching {
                Text("No Results").foregroundStyle(.secondary)
            }
        }
    }

    private func subtitle(_ r: NoteSearch.Result) -> String {
        let count = r.matchCount == 0 ? "name matches" : r.matchCount == 1 ? "1 match" : "\(r.matchCount) matches"
        return [r.folder, count].compactMap { $0 }.joined(separator: " · ")
    }

    /// `text` with the search term in bold.
    private func highlighted(_ text: String) -> AttributedString {
        var s = AttributedString(text)
        let q = search.query.trimmingCharacters(in: .whitespacesAndNewlines)
        var from = s.startIndex
        while !q.isEmpty, let r = s[from...].range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) {
            s[r].inlinePresentationIntent = .stronglyEmphasized
            s[r].foregroundColor = .accentColor
            from = r.upperBound
        }
        return s
    }
}
