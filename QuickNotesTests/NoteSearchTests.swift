import Foundation
import Testing
@testable import QuickNotes

/// Searching every note's file name and contents.
struct NoteSearchTests {
    private func note(_ path: String, _ text: String = "") -> NoteSearch.Source {
        let url = URL(fileURLWithPath: "/notes/\(path).md")
        return NoteSearch.Source(id: url, title: url.deletingPathExtension().lastPathComponent,
                                 folder: path.contains("/") ? String(path.split(separator: "/")[0]) : nil,
                                 text: text)
    }

    @Test func emptyOrBlankQueryFindsNothing() {
        #expect(NoteSearch.search("", in: [note("a", "a")]).isEmpty)
        #expect(NoteSearch.search("   ", in: [note("a", "a")]).isEmpty)
    }

    @Test func matchesContentsCaseAndAccentInsensitively() throws {
        let results = NoteSearch.search("cafe", in: [note("menu", "Line one\nA CAFÉ au lait\nend")])
        let hit = try #require(results.first)
        #expect(!hit.titleMatches)
        #expect(hit.snippets.map(\.line) == ["A CAFÉ au lait"])
        // Range of the match in the whole note, for the editor to select.
        let text = "Line one\nA CAFÉ au lait\nend" as NSString
        #expect(text.substring(with: hit.snippets[0].range) == "CAFÉ")
    }

    @Test func matchesFileNames() throws {
        let hit = try #require(NoteSearch.search("groc", in: [note("Groceries", "milk")]).first)
        #expect(hit.titleMatches)
        #expect(hit.snippets.isEmpty)
    }

    @Test func fileNameMatchesComeFirstThenMostMatches() {
        let results = NoteSearch.search("plan", in: [
            note("a", "plan"),
            note("b", "plan plan plan"),
            note("Work/Plans"),
            note("c", "nothing"),
        ])
        #expect(results.map(\.title) == ["Plans", "b", "a"])
        #expect(results.first?.folder == "Work")
        #expect(results.map(\.matchCount) == [0, 3, 1])
    }

    @Test func snippetsAreCappedButAllMatchesCounted() throws {
        let text = (1...10).map { "todo \($0)" }.joined(separator: "\n")
        let hit = try #require(NoteSearch.search("todo", in: [note("t", text)]).first)
        #expect(hit.matchCount == 10)
        #expect(hit.snippets.count == NoteSearch.snippetsPerNote)
        #expect(hit.snippets.map(\.line) == ["todo 1", "todo 2", "todo 3"])
    }

    @Test func longLinesAreTrimmedAroundTheMatch() throws {
        let line = String(repeating: "a", count: 300) + " needle " + String(repeating: "b", count: 300)
        let hit = try #require(NoteSearch.search("needle", in: [note("n", line)]).first)
        let snippet = hit.snippets[0].line
        #expect(snippet.contains("needle"))
        #expect(snippet.count <= NoteSearch.snippetLength + 2)
        #expect(snippet.hasPrefix("…") && snippet.hasSuffix("…"))
    }

    @Test func twoMatchesOnOneLineGiveTwoSnippetsOfThatLine() throws {
        let hit = try #require(NoteSearch.search("x", in: [note("n", "x and x")]).first)
        #expect(hit.matchCount == 2)
        #expect(hit.snippets.map(\.range.location) == [0, 6])
    }

    @Test func unicodeAndSpecialCharactersAreLiteral() throws {
        #expect(NoteSearch.search("a.c", in: [note("n", "abc")]).isEmpty, "not a regex")
        let hit = try #require(NoteSearch.search("ñandú", in: [note("n", "un ÑANDÚ 🐦")]).first)
        #expect(hit.matchCount == 1)
    }

    @Test func searchingManyNotesIsFast() {
        let body = String(repeating: "Lorem ipsum dolor sit amet, consectetur adipiscing elit.\n", count: 200)
        let notes = (0..<500).map { note("n\($0)", body + ($0 % 50 == 0 ? "needle\n" : "")) }
        let start = ContinuousClock.now
        let results = NoteSearch.search("needle", in: notes)
        let elapsed = ContinuousClock.now - start
        #expect(results.count == 10)
        // 500 notes × 11 KB = 5.5 MB of text.
        #expect(elapsed < .milliseconds(500), "took \(elapsed)")
    }

    @Test func loadsNotesFromDiskPreferringUnsavedText() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.md"), b = dir.appendingPathComponent("b.md")
        try "saved".write(to: a, atomically: true, encoding: .utf8)
        try "other".write(to: b, atomically: true, encoding: .utf8)
        let sources = NoteSearch.sources(
            for: [Note(id: a, title: "a", modifiedDate: .now), Note(id: b, title: "b", modifiedDate: .now)],
            folders: [:], openNote: a, openText: "unsaved")
        #expect(sources.map(\.text) == ["unsaved", "other"])
    }

    @MainActor @Test func theSearchFieldTogglesAndClosingClearsIt() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let model = NoteSearchModel(store: NoteStore(folderURL: dir, persistsFolder: false))
        #expect(!model.isOpen)
        model.toggle()
        #expect(model.isOpen)
        model.query = "word"
        model.toggle()
        #expect(!model.isOpen)
        #expect(model.query == "")
        #expect(!model.isActive)
    }
}
