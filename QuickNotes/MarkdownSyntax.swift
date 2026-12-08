import Foundation

/// A Markdown heading and where it sits in the note (UTF-16 range, i.e.
/// directly usable with NSTextView).
nonisolated struct MarkdownHeading: Identifiable, Equatable {
    var id: Int { range.location }
    let level: Int
    let title: String
    let range: NSRange
}

nonisolated enum MarkdownSyntax {
    /// Fenced code blocks (``` or ~~~). An unterminated fence runs to the end.
    static let fencedCode = try! NSRegularExpression(
        pattern: "^[ \\t]*(```|~~~)[ \\t]*([^\\s`]*)[^\\n]*(?:\\n([\\s\\S]*?)(?:^[ \\t]*\\1[ \\t]*$|\\z)|\\z)",
        options: [.anchorsMatchLines]
    )
    static let heading = try! NSRegularExpression(
        pattern: "^[ \\t]{0,3}(#{1,6})[ \\t]+(.*?)[ \\t#]*$",
        options: [.anchorsMatchLines]
    )

    struct CodeBlock: Equatable {
        let range: NSRange    // whole block, fences included
        let language: String  // info string's first word, may be empty
        let body: NSRange     // code between the fences

        /// Where this block should be after an edit that replaced
        /// `start..<oldEnd` and changed the length by `delta`, if the edit
        /// didn't change which lines are code.
        func adjusted(forEditAt start: Int, oldEnd: Int, delta: Int) -> CodeBlock {
            if NSMaxRange(range) < start { return self }
            if range.location > oldEnd {
                return CodeBlock(range: NSRange(location: range.location + delta, length: range.length),
                                 language: language,
                                 body: NSRange(location: body.location + delta, length: body.length))
            }
            return CodeBlock(range: NSRange(location: range.location, length: range.length + delta),
                             language: language,
                             body: NSRange(location: body.location, length: body.length + delta))
        }
    }

    static func codeBlocks(in string: String) -> [CodeBlock] {
        let ns = string as NSString
        return fencedCode.matches(in: string, range: NSRange(location: 0, length: ns.length)).map { m in
            let lang = m.range(at: 2).location == NSNotFound ? "" : ns.substring(with: m.range(at: 2))
            let body = m.range(at: 3).location == NSNotFound ? NSRange(location: NSMaxRange(m.range), length: 0) : m.range(at: 3)
            return CodeBlock(range: m.range, language: lang, body: body)
        }
    }

    static func codeBlockRanges(in string: String) -> [NSRange] {
        codeBlocks(in: string).map(\.range)
    }

    /// `Block Elements {#block}` → ("Block Elements", "block"): an explicit
    /// anchor for links, as in Pandoc/kramdown.
    static func splitHeadingID(_ text: String) -> (title: String, id: String?) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let r = trimmed.range(of: "\\s*\\{#([A-Za-z0-9_-]+)\\}$", options: .regularExpression) else {
            return (trimmed, nil)
        }
        let id = trimmed[r].drop { $0 != "#" }.dropFirst().dropLast()
        return (String(trimmed[..<r.lowerBound]), String(id))
    }

    static func headings(in string: String) -> [MarkdownHeading] {
        headings(in: string, range: NSRange(location: 0, length: (string as NSString).length),
                 codeBlocks: codeBlockRanges(in: string))
    }

    /// Headings within `range`, skipping those inside `codeBlocks`.
    static func headings(in string: String, range: NSRange, codeBlocks code: [NSRange]) -> [MarkdownHeading] {
        let ns = string as NSString
        return heading.matches(in: string, range: range).compactMap { m in
            guard !code.contains(where: { NSIntersectionRange($0, m.range).length > 0 }) else { return nil }
            let title = splitHeadingID(ns.substring(with: m.range(at: 2))).title
            guard !title.isEmpty else { return nil }
            return MarkdownHeading(level: m.range(at: 1).length, title: title, range: m.range)
        }
    }
}
