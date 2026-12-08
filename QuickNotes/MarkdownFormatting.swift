import Foundation

/// A Markdown formatting command from the Format menu.
enum FormatAction: String, CaseIterable, Identifiable {
    case heading1, heading2, heading3, heading4, heading5, heading6, paragraph
    case bold, italic, strikethrough, inlineCode, link, image
    case bulletList, numberedList, taskList, quote, codeBlock, horizontalRule, table

    var id: String { rawValue }

    var title: String {
        switch self {
        case .heading1: "Heading 1"
        case .heading2: "Heading 2"
        case .heading3: "Heading 3"
        case .heading4: "Heading 4"
        case .heading5: "Heading 5"
        case .heading6: "Heading 6"
        case .paragraph: "Normal Text"
        case .bold: "Bold"
        case .italic: "Italic"
        case .strikethrough: "Strikethrough"
        case .inlineCode: "Inline Code"
        case .link: "Link"
        case .image: "Image"
        case .bulletList: "Bulleted List"
        case .numberedList: "Numbered List"
        case .taskList: "Task List"
        case .quote: "Quote"
        case .codeBlock: "Code Block"
        case .horizontalRule: "Horizontal Rule"
        case .table: "Table…"
        }
    }

    /// Defaults use ⌘key, or ⇧⌘key as the second choice, never ⌃ or ⌥.
    /// They follow common Markdown editors where those fit: headings ⌘1–6 /
    /// ⌘0 (Typora); ⌘B, ⌘I, ⌘K; inline code ⌘E, lists ⇧⌘8 / ⇧⌘7 and quote
    /// ⇧⌘. (GitHub); strikethrough ⇧⌘X and checklist ⇧⌘9 (Google Docs).
    /// Image, code block and table are ⇧⌘ + their initial (I, C, T).
    var defaultShortcut: KeyCombo {
        switch self {
        case .heading1: KeyCombo("1", [.command])
        case .heading2: KeyCombo("2", [.command])
        case .heading3: KeyCombo("3", [.command])
        case .heading4: KeyCombo("4", [.command])
        case .heading5: KeyCombo("5", [.command])
        case .heading6: KeyCombo("6", [.command])
        case .paragraph: KeyCombo("0", [.command])
        case .bold: KeyCombo("b", [.command])
        case .italic: KeyCombo("i", [.command])
        case .strikethrough: KeyCombo("x", [.command, .shift])
        case .inlineCode: KeyCombo("e", [.command])
        case .link: KeyCombo("k", [.command])
        case .image: KeyCombo("i", [.command, .shift])
        case .bulletList: KeyCombo("8", [.command, .shift])
        case .numberedList: KeyCombo("7", [.command, .shift])
        case .taskList: KeyCombo("9", [.command, .shift])
        case .quote: KeyCombo(".", [.command, .shift])
        case .codeBlock: KeyCombo("c", [.command, .shift])
        case .horizontalRule: KeyCombo("-", [.command, .shift])
        case .table: KeyCombo("t", [.command, .shift])
        }
    }

    var headingLevel: Int? {
        switch self {
        case .heading1: 1
        case .heading2: 2
        case .heading3: 3
        case .heading4: 4
        case .heading5: 5
        case .heading6: 6
        default: nil
        }
    }
}

/// One replacement in the note plus where the selection goes afterwards
/// (in the new text).
struct TextEdit: Equatable {
    let range: NSRange
    let replacement: String
    let selection: NSRange
}

/// Pure text transforms behind the Format menu. Each toggles: applying it
/// to already-formatted text removes the formatting.
enum MarkdownFormatting {
    static func edit(for action: FormatAction, in text: String, selection: NSRange) -> TextEdit {
        let ns = text as NSString
        switch action {
        case .heading1, .heading2, .heading3, .heading4, .heading5, .heading6, .paragraph:
            return heading(action.headingLevel ?? 0, ns, selection)
        case .bold: return wrap("**", ns, selection)
        case .italic: return wrap("*", ns, selection)
        case .strikethrough: return wrap("~~", ns, selection)
        case .inlineCode: return wrap("`", ns, selection)
        case .link: return link(image: false, ns, selection)
        case .image: return link(image: true, ns, selection)
        case .bulletList: return list(.bullet, ns, selection)
        case .numberedList: return list(.numbered, ns, selection)
        case .taskList: return list(.task, ns, selection)
        case .quote: return quote(ns, selection)
        case .codeBlock: return codeBlock(ns, selection)
        case .horizontalRule: return block("---", ns, selection).edit
        case .table: return insertTable(columns: 3, rows: 3, in: text, selection: selection)
        }
    }

    /// A table with `rows` rows including the header row.
    static func table(columns: Int, rows: Int) -> String {
        let headers = (1...max(columns, 1)).map { "Column \($0)" }
        func row(_ cells: [String]) -> String { "| " + cells.joined(separator: " | ") + " |" }
        var lines = [row(headers), row(headers.map { String(repeating: "-", count: $0.count) })]
        for _ in 0..<max(rows - 1, 0) {
            lines.append(row(headers.map { String(repeating: " ", count: $0.count) }))
        }
        return lines.joined(separator: "\n")
    }

    /// Inserts a table as its own paragraph and selects the first header cell.
    static func insertTable(columns: Int, rows: Int, in text: String, selection: NSRange) -> TextEdit {
        let (edit, offset) = block(table(columns: columns, rows: rows), text as NSString, selection)
        let cell = NSRange(location: offset + 2, length: "Column 1".count)
        return TextEdit(range: edit.range, replacement: edit.replacement,
                        selection: NSRange(location: edit.range.location + cell.location, length: cell.length))
    }

    // MARK: - Lines

    /// Whole lines touched by the selection (without the final newline). A
    /// selection ending right after a newline doesn't include the next line.
    private static func lineRange(_ ns: NSString, _ sel: NSRange) -> NSRange {
        var end = NSMaxRange(sel)
        if sel.length > 0, end > sel.location, ns.character(at: end - 1) == 0x0A { end -= 1 }
        let start = ns.lineRange(for: NSRange(location: sel.location, length: 0)).location
        var lineEnd = end
        while lineEnd < ns.length, ns.character(at: lineEnd) != 0x0A { lineEnd += 1 }
        return NSRange(location: start, length: lineEnd - start)
    }

    /// Replaces the selected lines with `transform(lines)`. A caret keeps its
    /// place in the text; a selection covers the new lines.
    private static func editLines(_ ns: NSString, _ sel: NSRange, _ transform: ([String]) -> [String]) -> TextEdit {
        let range = lineRange(ns, sel)
        let old = ns.substring(with: range)
        let new = transform(old.components(separatedBy: "\n")).joined(separator: "\n")
        let newLength = (new as NSString).length
        if sel.length == 0 {
            // Keep the caret's distance from the end of the line.
            let fromEnd = NSMaxRange(range) - sel.location
            let caret = max(range.location, range.location + newLength - fromEnd)
            return TextEdit(range: range, replacement: new, selection: NSRange(location: caret, length: 0))
        }
        return TextEdit(range: range, replacement: new, selection: NSRange(location: range.location, length: newLength))
    }

    private static let headingPrefix = try! NSRegularExpression(pattern: "^(#{1,6}) ")

    private static func heading(_ level: Int, _ ns: NSString, _ sel: NSRange) -> TextEdit {
        editLines(ns, sel) { lines in
            lines.map { line in
                let m = headingPrefix.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length))
                let current = m?.range(at: 1).length ?? 0
                let content = m.map { (line as NSString).substring(from: $0.range.length) } ?? line
                if level == 0 || level == current { return content }
                return String(repeating: "#", count: level) + " " + content
            }
        }
    }

    private enum ListKind { case bullet, numbered, task }

    private static let bulletPrefix = try! NSRegularExpression(pattern: "^[-*+] (?!\\[[ xX]\\] )")
    private static let numberPrefix = try! NSRegularExpression(pattern: "^\\d{1,9}[.)] ")
    private static let taskPrefix = try! NSRegularExpression(pattern: "^[-*+] \\[[ xX]\\] ")

    private static func prefixLength(_ re: NSRegularExpression, _ line: String) -> Int? {
        re.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length))?.range.length
    }

    private static func list(_ kind: ListKind, _ ns: NSString, _ sel: NSRange) -> TextEdit {
        let own: NSRegularExpression = switch kind {
        case .bullet: bulletPrefix
        case .numbered: numberPrefix
        case .task: taskPrefix
        }
        return editLines(ns, sel) { lines in
            let content = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            let isOn = !content.isEmpty && content.allSatisfy { prefixLength(own, $0) != nil }
            var number = 0
            return lines.map { line in
                if lines.count > 1, line.trimmingCharacters(in: .whitespaces).isEmpty { return line }
                // Strip any list marker, then add this kind's (unless toggling off).
                let strip = [taskPrefix, bulletPrefix, numberPrefix].lazy.compactMap { prefixLength($0, line) }.first ?? 0
                let text = (line as NSString).substring(from: strip)
                if isOn { return text }
                number += 1
                switch kind {
                case .bullet: return "- " + text
                case .numbered: return "\(number). " + text
                case .task: return "- [ ] " + text
                }
            }
        }
    }

    private static func quote(_ ns: NSString, _ sel: NSRange) -> TextEdit {
        editLines(ns, sel) { lines in
            let isOn = lines.allSatisfy { $0.hasPrefix(">") }
            return lines.map { line in
                guard isOn else { return "> " + line }
                return String(line.dropFirst(line.hasPrefix("> ") ? 2 : 1))
            }
        }
    }

    private static func codeBlock(_ ns: NSString, _ sel: NSRange) -> TextEdit {
        let range = lineRange(ns, sel)
        let body = ns.substring(with: range)
        // Caret right after the opening fence, ready to type a language.
        let caret = NSRange(location: range.location + 3, length: 0)
        return TextEdit(range: range, replacement: "```\n\(body)\n```", selection: caret)
    }

    /// Puts `content` on its own line(s) at the caret's line: replaces an
    /// empty line, or goes in a new paragraph after the line. Returns the
    /// edit and where `content` starts inside the replacement.
    private static func block(_ content: String, _ ns: NSString, _ sel: NSRange) -> (edit: TextEdit, offset: Int) {
        let line = lineRange(ns, NSRange(location: NSMaxRange(sel), length: 0))
        let blank = ns.substring(with: line).trimmingCharacters(in: .whitespaces).isEmpty
        let lead = blank ? "" : ns.substring(with: line) + "\n\n"
        let replacement = lead + content + "\n"
        let caret = line.location + (replacement as NSString).length
        return (TextEdit(range: line, replacement: replacement, selection: NSRange(location: caret, length: 0)),
                (lead as NSString).length)
    }

    // MARK: - Inline

    private static func run(of char: unichar, in ns: NSString, from index: Int, step: Int) -> Int {
        var i = index, n = 0
        while i >= 0, i < ns.length, ns.character(at: i) == char { n += 1; i += step }
        return n
    }

    /// Whether `left`/`right` runs of the marker character mean the text is
    /// wrapped in `marker` (`*` needs an odd run, so `**bold**` isn't italic).
    private static func isWrapped(_ marker: String, left: Int, right: Int) -> Bool {
        let m = marker.count
        if marker == "*" { return left % 2 == 1 && right % 2 == 1 }
        return left >= m && right >= m
    }

    private static func wrap(_ marker: String, _ ns: NSString, _ sel: NSRange) -> TextEdit {
        let m = (marker as NSString).length
        let char = (marker as NSString).character(at: 0)

        // Markers just outside the selection: remove them.
        let left = run(of: char, in: ns, from: sel.location - 1, step: -1)
        let right = run(of: char, in: ns, from: NSMaxRange(sel), step: 1)
        if sel.length > 0, isWrapped(marker, left: left, right: right) {
            let range = NSRange(location: sel.location - m, length: sel.length + 2 * m)
            return TextEdit(range: range, replacement: ns.substring(with: sel),
                            selection: NSRange(location: sel.location - m, length: sel.length))
        }
        // Markers selected along with the text: remove them.
        let inner = ns.substring(with: sel) as NSString
        let innerLeft = run(of: char, in: inner, from: 0, step: 1)
        let innerRight = run(of: char, in: inner, from: inner.length - 1, step: -1)
        if inner.length >= 2 * m + 1, innerLeft < inner.length, isWrapped(marker, left: innerLeft, right: innerRight) {
            let text = inner.substring(with: NSRange(location: m, length: inner.length - 2 * m))
            return TextEdit(range: sel, replacement: text,
                            selection: NSRange(location: sel.location, length: (text as NSString).length))
        }
        return TextEdit(range: sel, replacement: marker + inner.description + marker,
                        selection: NSRange(location: sel.location + m, length: sel.length))
    }

    private static func link(image: Bool, _ ns: NSString, _ sel: NSRange) -> TextEdit {
        let selected = ns.substring(with: sel)
        let bang = image ? "!" : ""
        let isURL = selected.hasPrefix("http://") || selected.hasPrefix("https://")
        let (label, target, selectLabel): (String, String, Bool) =
            selected.isEmpty ? (image ? "alt text" : "text", image ? "path" : "url", true)
            : isURL && !image ? ("text", selected, true)
            : (selected, image ? "path" : "url", false)
        let replacement = "\(bang)[\(label)](\(target))"
        let labelStart = sel.location + (bang as NSString).length + 1
        let selection = selectLabel
            ? NSRange(location: labelStart, length: (label as NSString).length)
            : NSRange(location: labelStart + (label as NSString).length + 2, length: (target as NSString).length)
        return TextEdit(range: sel, replacement: replacement, selection: selection)
    }
}
