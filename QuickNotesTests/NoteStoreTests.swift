import Foundation
import Testing
import Combine
@testable import QuickNotes

@MainActor
struct NoteStoreTests {
    private let dir: URL
    private let store: NoteStore

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        store = NoteStore(folderURL: dir, persistsFolder: false)
    }

    private func read(_ url: URL) -> String {
        (try? String(contentsOf: url, encoding: .utf8)) ?? "<missing>"
    }

    // MARK: Last open note

    private func rememberingStore(_ folder: URL, _ defaults: UserDefaults) -> NoteStore {
        NoteStore(folderURL: folder, persistsFolder: false, remembersOpenNote: defaults)
    }

    @Test func theLastOpenNoteOpensAgain() throws {
        let defaults = try #require(UserDefaults(suiteName: "NoteStoreTests-\(UUID())"))
        let first = rememberingStore(dir, defaults)
        let a = first.createNote(), b = first.createNote()
        first.selectedNoteID = a.id
        first.selectedNoteID = b.id

        let next = rememberingStore(dir, defaults)
        #expect(next.selectedNoteID == b.id)
    }

    @Test func eachFolderReopensItsOwnNoteAndEmptySelectionsAreIgnored() throws {
        let defaults = try #require(UserDefaults(suiteName: "NoteStoreTests-\(UUID())"))
        let other = dir.appendingPathComponent("other-vault")
        let s = rememberingStore(dir, defaults)
        let a = s.createNote()
        s.selectedNoteID = a.id

        s.selectedNoteID = nil // as when switching vaults
        s.folderURL = other
        let b = s.createNote()
        s.selectedNoteID = b.id

        s.selectedNoteID = nil
        s.folderURL = dir
        #expect(s.selectedNoteID == a.id)
    }

    @Test func aDeletedLastNoteIsNotReopened() throws {
        let defaults = try #require(UserDefaults(suiteName: "NoteStoreTests-\(UUID())"))
        let s = rememberingStore(dir, defaults)
        let a = s.createNote()
        s.selectedNoteID = a.id
        try FileManager.default.removeItem(at: a.id)

        #expect(rememberingStore(dir, defaults).selectedNoteID == nil)
    }

    @Test func storesDontRememberUnlessAsked() {
        let a = store.createNote()
        store.selectedNoteID = a.id
        #expect(NoteStore(folderURL: dir, persistsFolder: false).selectedNoteID == nil)
    }

    @Test func newNoteIsCreatedEmptyAndSelected() throws {
        store.newNoteInMainWindow()
        let id = try #require(store.selectedNoteID)
        #expect(read(id) == "")
        #expect(store.notes.map(\.id) == [id])
        #expect(store.text == "")
    }

    /// The sidebar and Settings observe the store; typing must not redraw them.
    @Test func typingChangesTheDocumentNotTheStore() throws {
        store.newNoteInMainWindow()
        var storeChanges = 0
        var documentChanges = 0
        let a = store.objectWillChange.sink { storeChanges += 1 }
        let b = store.document.objectWillChange.sink { documentChanges += 1 }
        defer { a.cancel(); b.cancel() }

        store.edit("a")
        store.edit("ab")

        #expect(storeChanges == 0)
        #expect(documentChanges == 2)
        #expect(store.text == "ab")
        #expect(store.document.text == "ab")
    }

    @Test func openingANoteLoadsItIntoTheDocument() throws {
        let first = store.createNote()
        try "first".write(to: first.id, atomically: true, encoding: .utf8)
        store.selectedNoteID = first.id
        #expect(store.document.text == "first")
    }

    @Test func editIsNotWrittenUntilFlushed() throws {
        store.newNoteInMainWindow()
        let id = try #require(store.selectedNoteID)
        store.edit("# Draft")
        #expect(read(id) == "")
        store.flushPendingSave()
        #expect(read(id) == "# Draft")
    }

    @Test func editIsSavedAfterTypingPauses() async throws {
        store.newNoteInMainWindow()
        let id = try #require(store.selectedNoteID)
        store.edit("hello")
        try await Task.sleep(for: .milliseconds(300))
        #expect(read(id) == "", "saved before typing paused")
        // The save is due after 0.75 s; allow for a busy test machine.
        let deadline = ContinuousClock.now + .seconds(5)
        while read(id) != "hello", ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(read(id) == "hello")
    }

    @Test func switchingNotesSavesThePreviousOneAndLoadsTheNext() throws {
        store.newNoteInMainWindow()
        let first = try #require(store.selectedNoteID)
        store.edit("first")
        try "second body".write(to: dir.appendingPathComponent("b.md"), atomically: true, encoding: .utf8)
        store.refresh()

        store.selectedNoteID = dir.appendingPathComponent("b.md")
        #expect(read(first) == "first")
        #expect(store.text == "second body")
    }

    @Test func newNoteIsSelectedWhenTheFolderPathIsASymlink() throws {
        let real = dir.appendingPathComponent("real")
        let link = dir.appendingPathComponent("link")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let linked = NoteStore(folderURL: link, persistsFolder: false)

        linked.newNoteInMainWindow()

        #expect(linked.selectedNote != nil)
        #expect(linked.notes.map(\.id) == [linked.selectedNoteID])
    }

    @Test func onlyMarkdownAndTextFilesAreListed() throws {
        for name in ["a.md", "b.txt", "c.markdown", "d.png", "e.MD"] {
            FileManager.default.createFile(atPath: dir.appendingPathComponent(name).path, contents: Data())
        }
        store.refresh()
        #expect(Set(store.notes.map(\.title)) == ["a", "b", "c", "e"])
    }

    // MARK: - Unique names

    @Test func twoNewNotesInTheSameSecondDoNotOverwriteEachOther() throws {
        let first = store.createNote()
        try "keep me".write(to: first.id, atomically: true, encoding: .utf8)
        let second = store.createNote()
        #expect(first.id != second.id)
        #expect(read(first.id) == "keep me")
    }

    // MARK: - Renaming notes

    @Test func renamingANoteMovesTheFileAndKeepsItsExtension() throws {
        let note = store.createNote()
        try "body".write(to: note.id, atomically: true, encoding: .utf8)

        let renamed = try store.rename(note: note.id, to: "Shopping list")

        #expect(renamed == dir.appendingPathComponent("Shopping list.md"))
        #expect(read(renamed) == "body")
        #expect(!FileManager.default.fileExists(atPath: note.id.path))
        #expect(store.notes.map(\.title) == ["Shopping list"])
    }

    @Test func typingTheExtensionDoesNotDoubleIt() throws {
        let note = store.createNote()
        #expect(try store.rename(note: note.id, to: "todo.md").lastPathComponent == "todo.md")
    }

    @Test func renamingTheOpenNoteKeepsItOpenWithUnsavedEdits() throws {
        store.newNoteInMainWindow()
        let old = try #require(store.selectedNoteID)
        store.edit("draft")

        let renamed = try store.rename(note: old, to: "Ideas")

        #expect(store.selectedNoteID == renamed)
        #expect(store.text == "draft")
        #expect(read(renamed) == "draft")
        store.edit("draft 2")
        store.flushPendingSave()
        #expect(read(renamed) == "draft 2")
        #expect(!FileManager.default.fileExists(atPath: old.path))
    }

    @Test(arguments: ["", "   ", "a/b", "a:b", ".hidden"])
    func invalidNamesAreRejected(_ name: String) throws {
        let note = store.createNote()
        #expect(throws: NoteStoreError.invalidName) { try store.rename(note: note.id, to: name) }
        #expect(FileManager.default.fileExists(atPath: note.id.path))
    }

    @Test func renamingOntoAnExistingNoteFailsAndChangesNothing() throws {
        let a = try store.rename(note: store.createNote().id, to: "A")
        try "a".write(to: a, atomically: true, encoding: .utf8)
        let b = try store.rename(note: store.createNote().id, to: "B")

        #expect(throws: NoteStoreError.nameTaken("A")) { try store.rename(note: b, to: "A") }
        #expect(read(a) == "a")
        #expect(FileManager.default.fileExists(atPath: b.path))
    }

    @Test func renamingToTheSameNameIsANoOp() throws {
        let a = try store.rename(note: store.createNote().id, to: "A")
        #expect(try store.rename(note: a, to: " A ") == a)
    }

    @Test func changingOnlyTheCaseOfANameWorks() throws {
        let a = try store.rename(note: store.createNote().id, to: "note")
        let renamed = try store.rename(note: a, to: "Note")
        #expect(store.notes.map(\.title) == ["Note"])
        #expect(renamed.lastPathComponent == "Note.md")
    }

    // MARK: - Folders (projects)

    @Test func subfoldersAreListedAsProjectsWithTheirNotes() throws {
        let work = dir.appendingPathComponent("Work", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: work.appendingPathComponent("plan.md").path, contents: Data())
        FileManager.default.createFile(atPath: work.appendingPathComponent("logo.png").path, contents: Data())
        FileManager.default.createFile(atPath: dir.appendingPathComponent("loose.md").path, contents: Data())
        try FileManager.default.createDirectory(at: dir.appendingPathComponent(".hidden"), withIntermediateDirectories: true)

        store.refresh()

        #expect(store.folders.map(\.name) == ["Work"])
        #expect(store.folders.first?.notes.map(\.title) == ["plan"])
        #expect(store.rootNotes.map(\.title) == ["loose"])
        #expect(Set(store.notes.map(\.title)) == ["plan", "loose"])
    }

    @Test func foldersAreSortedByName() throws {
        for name in ["beta", "Alpha", "gamma"] { _ = try store.createFolder(named: name) }
        #expect(store.folders.map(\.name) == ["Alpha", "beta", "gamma"])
    }

    @Test func newFolderGetsAUniqueName() throws {
        let first = try store.createFolder()
        let second = try store.createFolder()
        #expect(first.lastPathComponent == "New Folder")
        #expect(second.lastPathComponent == "New Folder 2")
    }

    @Test func newNoteCanBeCreatedInsideAFolder() throws {
        let work = try store.createFolder(named: "Work")
        store.newNoteInMainWindow(in: work)
        let id = try #require(store.selectedNoteID)
        #expect(id.deletingLastPathComponent().path == work.path)
        #expect(store.folders.first?.notes.map(\.id) == [id])
        #expect(store.folder(containing: id)?.path == work.path)
    }

    @Test func movingANoteIntoAFolderAndBack() throws {
        let note = store.createNote()
        let work = try store.createFolder(named: "Work")

        let moved = try store.move(note: note.id, to: work)
        #expect(store.rootNotes.isEmpty)
        #expect(store.folders.first?.notes.map(\.id) == [moved])

        let back = try store.move(note: moved, to: nil)
        #expect(store.rootNotes.map(\.id) == [back])
        #expect(store.folders.first?.notes.isEmpty == true)
    }

    @Test func movingTheOpenNoteKeepsItOpen() throws {
        store.newNoteInMainWindow()
        store.edit("x")
        let work = try store.createFolder(named: "Work")
        let moved = try store.move(note: try #require(store.selectedNoteID), to: work)
        #expect(store.selectedNoteID == moved)
        #expect(read(moved) == "x")
    }

    @Test func movingOntoANoteWithTheSameNameFails() throws {
        let work = try store.createFolder(named: "Work")
        let inside = try store.rename(note: store.createNote(in: work).id, to: "Same")
        let outside = try store.rename(note: store.createNote().id, to: "Same")
        #expect(throws: NoteStoreError.nameTaken("Same")) { try store.move(note: outside, to: work) }
        #expect(FileManager.default.fileExists(atPath: inside.path))
        #expect(FileManager.default.fileExists(atPath: outside.path))
    }

    @Test func renamingAFolderKeepsTheOpenNoteInsideItOpen() throws {
        let work = try store.createFolder(named: "Work")
        store.newNoteInMainWindow(in: work)
        store.edit("inside")
        let noteName = try #require(store.selectedNoteID).lastPathComponent

        let renamed = try store.renameFolder(work, to: "Clients")

        #expect(store.folders.map(\.name) == ["Clients"])
        #expect(store.selectedNoteID?.path == renamed.appendingPathComponent(noteName).path)
        #expect(store.text == "inside")
        store.flushPendingSave()
        #expect(read(renamed.appendingPathComponent(noteName)) == "inside")
    }

    @Test func renamingAFolderOntoAnExistingOneFails() throws {
        _ = try store.createFolder(named: "A")
        let b = try store.createFolder(named: "B")
        #expect(throws: NoteStoreError.nameTaken("A")) { try store.renameFolder(b, to: "A") }
    }

    // MARK: - Deleting

    @Test func trashingTheOpenNoteClosesItWithoutRecreatingIt() throws {
        store.newNoteInMainWindow()
        let id = try #require(store.selectedNoteID)
        store.edit("bye")

        try store.moveToTrash(id)

        #expect(store.selectedNoteID == nil)
        #expect(store.notes.isEmpty)
        store.flushPendingSave()
        #expect(!FileManager.default.fileExists(atPath: id.path))
    }

    @Test func trashingAFolderRemovesItAndItsNotes() throws {
        let work = try store.createFolder(named: "Work")
        store.newNoteInMainWindow(in: work)
        try store.moveToTrash(work)
        #expect(store.folders.isEmpty)
        #expect(store.notes.isEmpty)
        #expect(store.selectedNoteID == nil)
    }
}
