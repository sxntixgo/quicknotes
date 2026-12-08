import AppKit
import Testing
@testable import QuickNotes

@MainActor
struct NotePathTests {
    @Test func copyPutsTheFullPathOnThePasteboardAsText() {
        let board = NSPasteboard(name: .init("QuickNotesTests-\(UUID())"))
        defer { board.releaseGlobally() }
        let url = URL(fileURLWithPath: "/tmp/Notes/My Note.md")

        NotePath.copy(url, to: board)

        #expect(board.string(forType: .string) == "/tmp/Notes/My Note.md")
    }
}
