import Foundation
import Testing
@testable import QuickNotes

/// Cases are written with the selection marked: `⟨…⟩` is a selection, `‸` a caret.
@MainActor
struct MarkdownFormattingTests {
    private func parse(_ marked: String) -> (String, NSRange) {
        var text = marked as NSString
        let caret = text.range(of: "‸")
        if caret.location != NSNotFound {
            text = text.replacingCharacters(in: caret, with: "") as NSString
            return (text as String, NSRange(location: caret.location, length: 0))
        }
        let open = text.range(of: "⟨")
        text = text.replacingCharacters(in: open, with: "") as NSString
        let close = text.range(of: "⟩")
        text = text.replacingCharacters(in: close, with: "") as NSString
        return (text as String, NSRange(location: open.location, length: close.location - open.location))
    }

    private func mark(_ text: String, _ sel: NSRange) -> String {
        let ns = text as NSString
        if sel.length == 0 { return ns.replacingCharacters(in: sel, with: "‸") }
        return ns.substring(to: sel.location) + "⟨" + ns.substring(with: sel) + "⟩" + ns.substring(from: NSMaxRange(sel))
    }

    private func run(_ action: FormatAction, _ marked: String) -> String {
        let (text, sel) = parse(marked)
        let edit = MarkdownFormatting.edit(for: action, in: text, selection: sel)
        let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        return mark(result, edit.selection)
    }

    // MARK: Headings

    @Test(arguments: [
        (FormatAction.heading1, "Title‸", "# Title‸"),
        (.heading2, "Ti‸tle", "## Ti‸tle"),
        (.heading6, "‸", "###### ‸"),
        (.heading2, "# Title‸", "## Title‸"),     // change level
        (.heading1, "# Title‸", "Title‸"),        // same level toggles off
        (.paragraph, "### Title‸", "Title‸"),
        (.paragraph, "Title‸", "Title‸"),
        (.heading1, "a\nb‸\nc", "a\n# b‸\nc"),    // only the caret's line
    ])
    func headings(_ action: FormatAction, _ input: String, _ expected: String) {
        #expect(run(action, input) == expected)
    }

    @Test func headingOnSeveralLines() {
        #expect(run(.heading2, "⟨a\nb⟩") == "⟨## a\n## b⟩")
    }

    // MARK: Inline

    @Test(arguments: [
        (FormatAction.bold, "say ⟨hi⟩ now", "say **⟨hi⟩** now"),
        (.bold, "say **⟨hi⟩** now", "say ⟨hi⟩ now"),          // toggle off
        (.bold, "say ⟨**hi**⟩ now", "say ⟨hi⟩ now"),          // markers selected too
        (.bold, "a‸b", "a**‸**b"),
        (.italic, "⟨hi⟩", "*⟨hi⟩*"),
        (.italic, "*⟨hi⟩*", "⟨hi⟩"),
        (.italic, "**⟨hi⟩**", "***⟨hi⟩***"),                   // bold text gets italic too
        (.bold, "***⟨hi⟩***", "*⟨hi⟩*"),
        (.strikethrough, "⟨old⟩", "~~⟨old⟩~~"),
        (.strikethrough, "~~⟨old⟩~~", "⟨old⟩"),
        (.inlineCode, "run ⟨ls⟩", "run `⟨ls⟩`"),
        (.inlineCode, "`⟨ls⟩`", "⟨ls⟩"),
    ])
    func inline(_ action: FormatAction, _ input: String, _ expected: String) {
        #expect(run(action, input) == expected)
    }

    // MARK: Links and images

    @Test(arguments: [
        (FormatAction.link, "see ⟨docs⟩", "see [docs](⟨url⟩)"),
        (.link, "‸", "[⟨text⟩](url)"),
        (.link, "⟨https://e.com⟩", "[⟨text⟩](https://e.com)"),
        (.image, "⟨cat⟩", "![cat](⟨path⟩)"),
        (.image, "‸", "![⟨alt text⟩](path)"),
    ])
    func linksAndImages(_ action: FormatAction, _ input: String, _ expected: String) {
        #expect(run(action, input) == expected)
    }

    // MARK: Lists and quotes

    @Test(arguments: [
        (FormatAction.bulletList, "item‸", "- item‸"),
        (.bulletList, "- item‸", "item‸"),
        (.bulletList, "⟨a\nb⟩", "⟨- a\n- b⟩"),
        (.bulletList, "⟨a\n\nb⟩", "⟨- a\n\n- b⟩"),            // blank lines stay blank
        (.numberedList, "⟨a\nb\nc⟩", "⟨1. a\n2. b\n3. c⟩"),
        (.numberedList, "⟨1. a\n2. b⟩", "⟨a\nb⟩"),
        (.numberedList, "⟨- a\n- b⟩", "⟨1. a\n2. b⟩"),        // bullet → numbered
        (.taskList, "buy milk‸", "- [ ] buy milk‸"),
        (.taskList, "- buy milk‸", "- [ ] buy milk‸"),
        (.taskList, "- [x] done‸", "done‸"),
        (.quote, "⟨a\nb⟩", "⟨> a\n> b⟩"),
        (.quote, "> a‸", "a‸"),
    ])
    func lists(_ action: FormatAction, _ input: String, _ expected: String) {
        #expect(run(action, input) == expected)
    }

    @Test func selectionEndingAtTheStartOfALineLeavesThatLineAlone() {
        #expect(run(.bulletList, "⟨a\n⟩b") == "⟨- a⟩\nb")
    }

    // MARK: Blocks

    @Test func codeBlockOnAnEmptyLine() {
        #expect(run(.codeBlock, "‸") == "```‸\n\n```")
    }

    @Test func codeBlockWrapsTheSelectedLines() {
        #expect(run(.codeBlock, "x\n⟨let a = 1\nlet b⟩ = 2") == "x\n```‸\nlet a = 1\nlet b = 2\n```")
    }

    @Test func horizontalRuleOnAnEmptyLine() {
        #expect(run(.horizontalRule, "‸") == "---\n‸")
    }

    @Test func horizontalRuleAfterText() {
        #expect(run(.horizontalRule, "te‸xt\nmore") == "text\n\n---\n‸\nmore")
    }

    // MARK: Tables

    @Test func tableHasAHeaderSeparatorAndBodyRows() {
        #expect(MarkdownFormatting.table(columns: 2, rows: 3) == """
        | Column 1 | Column 2 |
        | -------- | -------- |
        |          |          |
        |          |          |
        """)
    }

    @Test func oneRowTableIsJustTheHeader() {
        #expect(MarkdownFormatting.table(columns: 1, rows: 1) == "| Column 1 |\n| -------- |")
    }

    @Test func tableRendersAsATable() {
        let html = MarkdownRenderer.html(from: MarkdownFormatting.table(columns: 3, rows: 2), baseURL: nil)
        #expect(html.components(separatedBy: "<th>").count - 1 == 3)
        #expect(html.components(separatedBy: "<tr>").count - 1 == 2)
    }

    @Test func insertedTableSelectsTheFirstHeaderCell() {
        let edit = MarkdownFormatting.insertTable(columns: 2, rows: 2, in: "", selection: NSRange(location: 0, length: 0))
        #expect(edit.replacement.hasPrefix("| Column 1 |"))
        #expect((edit.replacement as NSString).substring(with: edit.selection) == "Column 1")
    }

    @Test func tableAfterTextStartsOnItsOwnParagraph() {
        let edit = MarkdownFormatting.insertTable(columns: 1, rows: 1, in: "intro", selection: NSRange(location: 5, length: 0))
        #expect(edit.replacement == "intro\n\n| Column 1 |\n| -------- |\n")
    }

    // MARK: Defaults

    @Test func everyDefaultShortcutUsesCommand() {
        for action in FormatAction.allCases {
            #expect(action.defaultShortcut.modifiers.contains(.command), "\(action)")
        }
    }

    @Test func headingShortcutsAreCommandDigits() {
        #expect(FormatAction.heading1.defaultShortcut == KeyCombo("1", [.command]))
        #expect(FormatAction.heading2.defaultShortcut == KeyCombo("2", [.command]))
        #expect(FormatAction.bold.defaultShortcut == KeyCombo("b", [.command]))
    }

    @Test func defaultShortcutsAreUnique() {
        let combos = FormatAction.allCases.map(\.defaultShortcut)
        #expect(Set(combos).count == combos.count)
    }
}
