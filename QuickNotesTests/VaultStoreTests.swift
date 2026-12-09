import Foundation
import Testing
@testable import QuickNotes

/// Vaults: root folders for notes, chosen by the user and remembered with
/// security-scoped bookmarks so the sandboxed app can reopen them.
@MainActor
struct VaultStoreTests {
    private let defaults: UserDefaults
    private let root: URL
    private let builtIn: URL
    private let notes: NoteStore

    init() throws {
        let suite = "qn-vaults-\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: suite))
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        builtIn = root.appendingPathComponent("Default")
        try FileManager.default.createDirectory(at: builtIn, withIntermediateDirectories: true)
        notes = NoteStore(folderURL: builtIn, persistsFolder: false)
    }

    private func makeStore() -> VaultStore {
        VaultStore(notes: notes, builtInFolder: builtIn, defaults: defaults)
    }

    private func folder(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func startsWithTheBuiltInVault() {
        let store = makeStore()
        #expect(store.vaults.map(\.name) == ["QuickNotes"])
        #expect(store.active.isBuiltIn)
        #expect(notes.folderURL == builtIn)
    }

    @Test func addingAFolderMakesItTheActiveVault() throws {
        let store = makeStore()
        let work = try folder("Work Notes")
        try "hi".write(to: work.appendingPathComponent("a.md"), atomically: true, encoding: .utf8)
        try store.add(work)
        #expect(store.vaults.map(\.name) == ["QuickNotes", "Work Notes"])
        #expect(store.active.name == "Work Notes")
        #expect(notes.folderURL.standardizedFileURL.path == work.standardizedFileURL.path)
        #expect(notes.notes.map(\.title) == ["a"])
    }

    @Test func addingTheSameFolderTwiceSwitchesToIt() throws {
        let store = makeStore()
        let work = try folder("Work")
        try store.add(work)
        try store.activate(store.vaults[0].id)
        try store.add(work)
        #expect(store.vaults.count == 2)
        #expect(store.active.name == "Work")
    }

    @Test func vaultsAndTheActiveOneAreRemembered() throws {
        let work = try folder("Work")
        try makeStore().add(work)
        let reopened = makeStore()
        #expect(reopened.vaults.map(\.name) == ["QuickNotes", "Work"])
        #expect(reopened.active.name == "Work")
        #expect(notes.folderURL.standardizedFileURL.path == work.standardizedFileURL.path)
    }

    @Test func switchingSavesTheOpenNoteFirst() throws {
        let store = makeStore()
        notes.newNoteInMainWindow()
        let note = try #require(notes.selectedNoteID)
        notes.edit("unsaved")
        try store.add(try folder("Other"))
        #expect(try String(contentsOf: note, encoding: .utf8) == "unsaved")
        #expect(notes.selectedNoteID == nil)
    }

    @Test func removingTheActiveVaultGoesBackToTheBuiltInOne() throws {
        let store = makeStore()
        let work = try folder("Work")
        try store.add(work)
        store.remove(store.active.id)
        #expect(store.vaults.map(\.name) == ["QuickNotes"])
        #expect(notes.folderURL == builtIn)
        #expect(FileManager.default.fileExists(atPath: work.path), "removing a vault never deletes files")
    }

    @Test func theBuiltInVaultCantBeRemoved() {
        let store = makeStore()
        store.remove(store.vaults[0].id)
        #expect(store.vaults.count == 1)
    }

    @Test func renamingAVaultChangesOnlyItsName() throws {
        let store = makeStore()
        let work = try folder("Work")
        try store.add(work)
        try store.rename(store.active.id, to: "  Job  ")
        #expect(store.active.name == "Job")
        #expect(throws: VaultError.emptyName) { try store.rename(store.active.id, to: " ") }
        #expect(FileManager.default.fileExists(atPath: work.path))
    }

    @Test func aMissingFolderIsReportedAndTheBuiltInVaultStays() throws {
        let store = makeStore()
        let gone = try folder("Gone")
        try store.add(gone)
        try store.activate(store.vaults[0].id)
        try FileManager.default.removeItem(at: gone)
        #expect(throws: VaultError.self) { try store.activate(store.vaults[1].id) }
        #expect(store.active.isBuiltIn)
        #expect(notes.folderURL == builtIn)
    }
}
