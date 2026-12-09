import Foundation
import Combine

/// The open note's text, observed only by the views that show it (editor,
/// preview, outline), so typing doesn't redraw the sidebar or Settings.
@MainActor
final class NoteDocument: ObservableObject {
    @Published fileprivate(set) var text = ""
}

@MainActor
final class NoteStore: ObservableObject {
    /// Shared instance so the main window, Settings and AppDelegate (global
    /// shortcut) all read/write the same notes and the same open note.
    static let shared = UITestSupport.isActive
        ? NoteStore(folderURL: UITestSupport.makeSeededNotesFolder(), persistsFolder: false, remembersOpenNote: .standard)
        : NoteStore(folderURL: defaultFolder, persistsFolder: false, remembersOpenNote: .standard)

    /// The built-in vault's folder: Documents/QuickNotes (inside the app's
    /// sandbox container). `VaultStore` switches to other folders.
    static var defaultFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("QuickNotes", isDirectory: true)
    }

    /// Notes directly in the notes folder.
    @Published private(set) var rootNotes: [Note] = []
    /// Subfolders of the notes folder ("projects"), each with its notes.
    @Published private(set) var folders: [NoteFolder] = []
    /// Every note, in folders or not.
    var notes: [Note] { rootNotes + folders.flatMap(\.notes) }

    /// The note or folder whose name is being edited in the sidebar.
    @Published var renamingID: URL?
    @Published var folderURL: URL {
        didSet {
            if persistsFolder { UserDefaults.standard.set(folderURL.path, forKey: Self.defaultsKey) }
            refresh()
            reopenLastNote()
        }
    }

    /// The note shown in the main window's editor.
    @Published var selectedNoteID: URL? {
        didSet {
            guard selectedNoteID != oldValue else { return }
            rememberOpenNote()
            guard !isRetargeting else { return }
            openSelectedNote()
        }
    }

    /// The open note's text. Edits go through `edit(_:)` so saving is debounced.
    let document = NoteDocument()
    var text: String { document.text }

    var selectedNote: Note? {
        notes.first { $0.id == selectedNoteID }
    }

    private static let defaultsKey = "notesFolderPath"
    /// Last open note per notes folder: [folder path: note path].
    static let lastOpenKey = "lastOpenNotes"
    private let persistsFolder: Bool
    private let openNoteDefaults: UserDefaults?
    private static let saveDelay: Duration = .milliseconds(750)

    /// File the current `text` belongs to (lags `selectedNoteID` while switching).
    private var openURL: URL?
    private var isDirty = false
    private var saveTask: Task<Void, Never>?
    /// Set while the open note's file moves (rename/move): keeps its text.
    private var isRetargeting = false

    /// - Parameters:
    ///   - folderURL: notes folder to use instead of the saved/default one.
    ///   - persistsFolder: whether changing `folderURL` is remembered.
    ///   - remembersOpenNote: where to remember each folder's open note, so
    ///     it opens again next time (nil: don't).
    init(folderURL override: URL? = nil, persistsFolder: Bool = true, remembersOpenNote: UserDefaults? = nil) {
        self.persistsFolder = persistsFolder
        self.openNoteDefaults = remembersOpenNote
        if let override {
            folderURL = override
        } else if let saved = UserDefaults.standard.string(forKey: Self.defaultsKey) {
            folderURL = URL(fileURLWithPath: saved, isDirectory: true)
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            folderURL = docs.appendingPathComponent("QuickNotes", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        refresh()
        reopenLastNote()
    }

    /// Saves the open note as the folder's last one (an empty selection
    /// keeps the previous one, e.g. while switching vaults).
    private func rememberOpenNote() {
        guard let defaults = openNoteDefaults, let note = selectedNoteID else { return }
        var saved = defaults.dictionary(forKey: Self.lastOpenKey) as? [String: String] ?? [:]
        saved[folderURL.standardizedFileURL.path] = note.standardizedFileURL.path
        defaults.set(saved, forKey: Self.lastOpenKey)
    }

    /// Opens the folder's last open note, if nothing is open and it still exists.
    private func reopenLastNote() {
        guard selectedNoteID == nil, let defaults = openNoteDefaults,
              let path = (defaults.dictionary(forKey: Self.lastOpenKey) as? [String: String])?[folderURL.standardizedFileURL.path],
              let note = notes.first(where: { $0.id.standardizedFileURL.path == path })
        else { return }
        selectedNoteID = note.id
    }

    func refresh() {
        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        let entries = contents(of: folderURL)
        rootNotes = notes(in: folderURL, entries)
        folders = entries
            .filter(\.isDirectory)
            .map { entry in
                let url = folderURL.appendingPathComponent(entry.name, isDirectory: true)
                return NoteFolder(id: url, name: entry.name, notes: notes(in: url, contents(of: url)))
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// The folder `note` is in, or nil for the top level.
    func folder(containing note: URL) -> URL? {
        folders.first { $0.notes.contains { $0.id == note } }?.id
    }

    @discardableResult
    func createNote(in folder: URL? = nil) -> Note {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let url = uniqueURL(in: folder ?? folderURL, name: "Note \(formatter.string(from: Date()))", ext: "md")
        FileManager.default.createFile(atPath: url.path, contents: Data())
        refresh()
        return Note(id: url, title: url.deletingPathExtension().lastPathComponent, modifiedDate: Date())
    }

    /// Creates a fresh note (in `folder`, or at the top level) and opens it
    /// in the main window's editor.
    func newNoteInMainWindow(in folder: URL? = nil) {
        selectedNoteID = createNote(in: folder).id
    }

    /// Folder of the open note (nil = top level): where ⌘N puts new notes.
    var currentFolder: URL? {
        selectedNoteID.flatMap(folder(containing:))
    }

    // MARK: - Renaming, folders, moving, deleting

    /// Creates "New Folder" and starts editing its name in the sidebar.
    func newFolderAndRename() {
        renamingID = try? createFolder()
    }

    @discardableResult
    func createFolder(named name: String = "New Folder") throws -> URL {
        let url = uniqueURL(in: folderURL, name: try validated(name), ext: nil)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        refresh()
        return url
    }

    /// Renames a note's file, keeping its extension. Returns the new URL.
    @discardableResult
    func rename(note: URL, to newName: String) throws -> URL {
        var name = try validated(newName)
        let ext = note.pathExtension
        if !ext.isEmpty, name.lowercased().hasSuffix("." + ext.lowercased()) {
            name = String(name.dropLast(ext.count + 1))
            _ = try validated(name)
        }
        let target = note.deletingLastPathComponent()
            .appendingPathComponent(ext.isEmpty ? name : "\(name).\(ext)", isDirectory: false)
        return try relocate(note, to: target, displayName: name)
    }

    @discardableResult
    func renameFolder(_ folder: URL, to newName: String) throws -> URL {
        let name = try validated(newName)
        let target = folder.deletingLastPathComponent().appendingPathComponent(name, isDirectory: true)
        return try relocate(folder, to: target, displayName: name)
    }

    /// Moves a note into `folder` (nil = the top level). Returns the new URL.
    @discardableResult
    func move(note: URL, to folder: URL?) throws -> URL {
        let target = (folder ?? folderURL).appendingPathComponent(note.lastPathComponent, isDirectory: false)
        return try relocate(note, to: target, displayName: note.deletingPathExtension().lastPathComponent)
    }

    /// Moves a note or folder to the Trash, closing the open note if it goes too.
    func moveToTrash(_ url: URL) throws {
        if let open = selectedNoteID, open == url || Self.isInside(open, url) {
            flushPendingSave()
            selectedNoteID = nil
        }
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        refresh()
    }

    /// Moves a file or folder and points the open note at its new place.
    private func relocate(_ source: URL, to target: URL, displayName: String) throws -> URL {
        guard target.path != source.path else { return source }
        let caseOnly = target.path.lowercased() == source.path.lowercased()
        if !caseOnly, FileManager.default.fileExists(atPath: target.path) {
            throw NoteStoreError.nameTaken(displayName)
        }
        flushPendingSave()
        try FileManager.default.moveItem(at: source, to: target)

        if let open = selectedNoteID {
            var moved: URL?
            if open == source {
                moved = target
            } else if Self.isInside(open, source) {
                moved = target.appendingPathComponent(String(open.path.dropFirst(source.path.count + 1)), isDirectory: false)
            }
            if let moved {
                openURL = moved
                isRetargeting = true
                selectedNoteID = moved
                isRetargeting = false
            }
        }
        refresh()
        return target
    }

    private static func isInside(_ url: URL, _ folder: URL) -> Bool {
        url.path.hasPrefix(folder.path + "/")
    }

    private func validated(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("."),
              trimmed.rangeOfCharacter(from: CharacterSet(charactersIn: "/:")) == nil
        else { throw NoteStoreError.invalidName }
        return trimmed
    }

    /// `name.ext`, or `name 2.ext`, `name 3.ext`… if that's taken.
    private func uniqueURL(in folder: URL, name: String, ext: String?) -> URL {
        var candidate = name
        var n = 2
        func url() -> URL {
            ext.map { folder.appendingPathComponent("\(candidate).\($0)", isDirectory: false) }
                ?? folder.appendingPathComponent(candidate, isDirectory: true)
        }
        while FileManager.default.fileExists(atPath: url().path) {
            candidate = "\(name) \(n)"
            n += 1
        }
        return url()
    }

    // MARK: - Listing

    private struct Entry {
        let name: String
        let isDirectory: Bool
        let modified: Date
    }

    /// Visible items in `folder` (resolving a symlinked folder, which would list as empty).
    private func contents(of folder: URL) -> [Entry] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .contentModificationDateKey]
        let items = (try? FileManager.default.contentsOfDirectory(
            at: folder.resolvingSymlinksInPath(), includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        )) ?? []
        return items.map { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            return Entry(name: url.lastPathComponent,
                         isDirectory: values?.isDirectory ?? false,
                         modified: values?.contentModificationDate ?? Date())
        }
    }

    /// Note files among `entries`, newest first. IDs are built from `folder`
    /// (not the listing's resolved path) so they match the URLs we hand out.
    private func notes(in folder: URL, _ entries: [Entry]) -> [Note] {
        entries
            .filter { !$0.isDirectory && Self.noteExtensions.contains(($0.name as NSString).pathExtension.lowercased()) }
            .map { entry in
                let url = folder.appendingPathComponent(entry.name, isDirectory: false)
                return Note(id: url, title: url.deletingPathExtension().lastPathComponent, modifiedDate: entry.modified)
            }
            .sorted { $0.modifiedDate > $1.modifiedDate }
    }

    private static let noteExtensions: Set<String> = ["md", "txt", "markdown"]

    // MARK: - Editing & debounced saving

    /// Called by the editor on every keystroke. The write to disk happens
    /// once typing pauses for `saveDelay`, or immediately on note switch/quit.
    func edit(_ newText: String) {
        guard newText != text else { return }
        document.text = newText
        isDirty = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: Self.saveDelay)
            guard !Task.isCancelled else { return }
            self?.flushPendingSave()
        }
    }

    /// Writes unsaved changes now. Safe to call any time.
    func flushPendingSave() {
        saveTask?.cancel()
        saveTask = nil
        guard isDirty, let url = openURL else { return }
        isDirty = false
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func openSelectedNote() {
        flushPendingSave()
        openURL = selectedNoteID
        document.text = selectedNoteID.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        isDirty = false
    }
}

enum NoteStoreError: LocalizedError, Equatable {
    case invalidName
    case nameTaken(String)

    var errorDescription: String? {
        switch self {
        case .invalidName: "Names can’t be empty, start with “.”, or contain “/” or “:”."
        case .nameTaken(let name): "“\(name)” already exists here. Choose a different name."
        }
    }
}
