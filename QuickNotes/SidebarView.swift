import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var store: NoteStore
    @ObservedObject private var hotKey = HotKeySettings.shared
    @AppStorage(NoteDateFormat.storageKey) private var dateFormat: NoteDateFormat = .system
    /// False while the sidebar is collapsed: its toolbar buttons go too
    /// (otherwise they linger in the window toolbar behind a » menu).
    var isVisible = true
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
        .navigationTitle("Notes")
        .toolbar {
            if isVisible { sidebarButtons }
        }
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

    @ToolbarContentBuilder
    private var sidebarButtons: some ToolbarContent {
        ToolbarItemGroup {
            Button {
                store.newFolderAndRename()
            } label: {
                Label("New Folder", systemImage: "folder.badge.plus")
            }
            .accessibilityIdentifier("newFolderButton")
            .help("New Folder (⇧⌘N)")

            Button {
                store.newNoteInMainWindow(in: store.currentFolder)
            } label: {
                Label("New Note", systemImage: "square.and.pencil")
            }
            .accessibilityIdentifier("newNoteButton")
            .help("New Note (⌘N, or \(hotKey.shortcut.display) from anywhere)")
        }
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
                    Text(dateFormat.string(from: note.modifiedDate))
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
