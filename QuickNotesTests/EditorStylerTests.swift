import AppKit
import Testing
@testable import QuickNotes

/// Restyling only the edited paragraph must give exactly the styling a
/// full restyle gives.
@MainActor
struct EditorStylerTests {
    static let sample = """
    # Title

    Some **bold** and *italic* text with `code` and a [link](https://x.y).

    - item one
    - [ ] task

    > quote

    ```swift
    /* a comment
       over lines */
    let x = "hi"
    ```

    ## Second

    Last paragraph ~~gone~~.
    """

    nonisolated struct Edit: CustomTestStringConvertible, Sendable {
        let name: String
        let find: String   // first occurrence is replaced
        let with: String
        var testDescription: String { name }
    }

    nonisolated static let edits: [Edit] = [
        Edit(name: "type a letter in a paragraph", find: "Some", with: "Somex"),
        Edit(name: "make text italic", find: "Last paragraph", with: "Last *paragraph*"),
        Edit(name: "break bold", find: "**bold**", with: "**bold*"),
        Edit(name: "edit inside a code block", find: "let x", with: "var x"),
        Edit(name: "end a block comment early", find: "a comment", with: "a */ comment"),
        Edit(name: "open a new fence", find: "Last paragraph", with: "```\nLast paragraph"),
        Edit(name: "remove a closing fence", find: "\"hi\"\n```", with: "\"hi\"\n"),
        Edit(name: "change the code language", find: "```swift", with: "```python"),
        Edit(name: "turn a line into a heading", find: "> quote", with: "### quote"),
        Edit(name: "paste several lines", find: "- item one", with: "- a\n- b\n\n# New\n\ntext"),
        Edit(name: "delete across paragraphs", find: "text with `code` and a [link](https://x.y).\n\n- item one", with: ""),
        Edit(name: "type at the very end", find: "~~gone~~.", with: "~~gone~~. More **here**"),
        Edit(name: "type right after a closing fence", find: "\"hi\"\n```", with: "\"hi\"\n```x"),
    ]

    private func fullyStyled(_ text: String) -> NSTextStorage {
        let s = NSTextStorage(string: text)
        EditorStyler().restyleAll(s)
        return s
    }

    @Test(arguments: edits)
    func incrementalRestyleMatchesAFullRestyle(_ edit: Edit) throws {
        let storage = NSTextStorage(string: Self.sample)
        let styler = EditorStyler()
        styler.restyleAll(storage)

        let range = (storage.string as NSString).range(of: edit.find)
        try #require(range.location != NSNotFound)
        storage.replaceCharacters(in: range, with: edit.with)
        let edited = NSRange(location: range.location, length: (edit.with as NSString).length)
        styler.restyle(storage, edited: edited, changeInLength: edited.length - range.length)

        #expect(storage.isEqual(to: fullyStyled(storage.string)))
    }

    @Test func severalEditsInARowStayCorrect() {
        let storage = NSTextStorage(string: Self.sample)
        let styler = EditorStyler()
        styler.restyleAll(storage)
        for word in ["a", " **b", "**", "\n```", "\nlet", "\n```", "\n# h"] {
            let at = NSRange(location: storage.length, length: 0)
            storage.replaceCharacters(in: at, with: word)
            styler.restyle(storage, edited: NSRange(location: at.location, length: (word as NSString).length),
                           changeInLength: (word as NSString).length)
            #expect(storage.isEqual(to: fullyStyled(storage.string)), "after typing \(word.debugDescription)")
        }
    }

    @Test func emptyNoteIsFine() {
        let storage = NSTextStorage(string: "")
        let styler = EditorStyler()
        styler.restyleAll(storage)
        storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "*a*")
        styler.restyle(storage, edited: NSRange(location: 0, length: 3), changeInLength: 3)
        #expect(storage.isEqual(to: fullyStyled("*a*")))
    }

    /// Typing one letter in a long note must cost far less than restyling it all.
    @Test func typingInALongNoteOnlyRestylesTheEditedParagraph() {
        var text = ""
        while text.utf16.count < 200_000 { text += Self.sample + "\n\n" }
        let storage = NSTextStorage(string: text)
        let styler = EditorStyler()

        let full = PerfClock.best { styler.restyleAll(storage) }
        let middle = (text as NSString).range(of: "Last paragraph", options: [], range: NSRange(location: 100_000, length: 50_000))
        let incremental = PerfClock.best {
            storage.replaceCharacters(in: NSRange(location: middle.location, length: 0), with: "x")
            styler.restyle(storage, edited: NSRange(location: middle.location, length: 1), changeInLength: 1)
            storage.replaceCharacters(in: NSRange(location: middle.location, length: 1), with: "")
            styler.restyle(storage, edited: NSRange(location: middle.location, length: 0), changeInLength: -1)
        } / 2
        PerfClock.report("editor restyle, 200 KB note: full \(PerfClock.ms(full)), one keystroke \(PerfClock.ms(incremental))")
        #expect(incremental * 10 < full, "full \(full) s, incremental \(incremental) s")
    }
}

/// Timing helper for the performance checks.
enum PerfClock {
    /// Best of `runs` timings, in seconds.
    static func best(runs: Int = 5, _ body: () -> Void) -> Double {
        body()
        var best = Double.infinity
        for _ in 0..<runs {
            let start = DispatchTime.now().uptimeNanoseconds
            body()
            best = min(best, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9)
        }
        return best
    }

    static func ms(_ seconds: Double) -> String { String(format: "%.2f ms", seconds * 1000) }

    /// Appends a line to `qn-perf.txt` in the test host's temporary folder.
    static func report(_ line: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("qn-perf.txt")
        if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        handle.seekToEndOfFile()
        handle.write(Data((line + "\n").utf8))
        try? handle.close()
    }
}
