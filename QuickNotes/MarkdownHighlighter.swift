import AppKit

/// Keeps a note's Markdown styling up to date as it's edited. After an edit
/// only the edited paragraphs are restyled (plus any code block they touch),
/// so typing costs the same in a long note as in a short one. Only an edit
/// that changes the code blocks (a fence typed or removed) restyles it all.
@MainActor
final class EditorStyler {
    /// The note's code blocks as of the last restyle.
    private(set) var blocks: [MarkdownSyntax.CodeBlock] = []

    func restyleAll(_ storage: NSTextStorage) {
        blocks = MarkdownSyntax.codeBlocks(in: storage.string)
        MarkdownHighlighter.style(storage, in: NSRange(location: 0, length: storage.length), blocks: blocks)
    }

    /// - Parameters:
    ///   - edited: the new text's range, after the edit.
    ///   - changeInLength: how much longer the note got (negative if shorter).
    func restyle(_ storage: NSTextStorage, edited: NSRange, changeInLength delta: Int) {
        let newBlocks = MarkdownSyntax.codeBlocks(in: storage.string)
        let oldEnd = NSMaxRange(edited) - delta // end of the replaced text, before the edit
        let expected = blocks.map { $0.adjusted(forEditAt: edited.location, oldEnd: oldEnd, delta: delta) }
        guard newBlocks == expected else {
            blocks = newBlocks
            MarkdownHighlighter.style(storage, in: NSRange(location: 0, length: storage.length), blocks: blocks)
            return
        }
        blocks = newBlocks
        let ns = storage.string as NSString
        var target = ns.paragraphRange(for: NSRange(location: min(edited.location, ns.length),
                                                    length: min(edited.length, ns.length - min(edited.location, ns.length))))
        for block in blocks where NSIntersectionRange(block.range, target).length > 0
            || NSLocationInRange(target.location, block.range) {
            target = NSUnionRange(target, block.range)
        }
        MarkdownHighlighter.style(storage, in: target, blocks: blocks)
    }
}

/// Display-only Markdown styling for an NSTextView's storage.
@MainActor
enum MarkdownHighlighter {
    static let fontSize: CGFloat = 13
    static let baseFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)

    static let baseAttributes: [NSAttributedString.Key: Any] = {
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 2
        return [.font: baseFont, .foregroundColor: NSColor.textColor, .paragraphStyle: para.copy()]
    }()

    private static let headingSizes: [CGFloat] = [22, 18, 16, 14, 13, 13]
    private static let markerColor = NSColor.tertiaryLabelColor

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
    }
    private static let quote = regex("^[ \\t]{0,3}>.*$")
    private static let listMarker = regex("^[ \\t]*([-*+]|\\d+[.)])(?=[ \\t])")
    private static let taskBox = regex("^[ \\t]*[-*+][ \\t]+(\\[[ xX]\\])(?=[ \\t])")
    private static let rule = regex("^[ \\t]{0,3}([-*_])[ \\t]*(?:\\1[ \\t]*){2,}$")
    private static let inlineCode = regex("(`+)(?!`)(.+?)(?<!`)\\1(?!`)")
    private static let bold = regex("(\\*\\*|__)(?=\\S)(.+?)(?<=\\S)\\1")
    private static let italic = regex("(?<![*_\\w])([*_])(?![\\s*_])(.+?)(?<![\\s*_])\\1(?![*_\\w])")
    private static let strike = regex("~~(?=\\S)(.+?)(?<=\\S)~~")
    private static let link = regex("!?\\[([^\\]\\n]+)\\]\\(([^)\\n]+)\\)")

    /// Styles `range` (whole paragraphs) of `storage`; `blocks` are the
    /// note's code blocks.
    static func style(_ storage: NSTextStorage, in range: NSRange, blocks allBlocks: [MarkdownSyntax.CodeBlock]) {
        let string = storage.string
        let full = range
        guard full.length > 0 else { return }

        storage.beginEditing()
        defer { storage.endEditing() }
        storage.setAttributes(baseAttributes, range: full)

        // Code blocks first; everything else skips them.
        let blocks = allBlocks.filter { NSIntersectionRange($0.range, full).length > 0 }
        let code = blocks.map(\.range)
        for block in blocks {
            let highlighted = CodeHighlighter.isSupported(block.language)
            storage.addAttributes([
                .foregroundColor: highlighted ? NSColor.textColor : NSColor.systemPink,
                .backgroundColor: NSColor.quaternaryLabelColor.withAlphaComponent(0.08),
            ], range: block.range)
            storage.addAttribute(.foregroundColor, value: markerColor,
                                 range: NSRange(location: block.range.location, length: block.body.location - block.range.location))
            guard highlighted else { continue }
            let body = (string as NSString).substring(with: block.body)
            for token in CodeHighlighter.tokens(in: body, language: block.language) {
                let r = NSRange(location: block.body.location + token.range.location, length: token.range.length)
                storage.addAttribute(.foregroundColor, value: color(for: token.kind), range: r)
                if token.kind == .keyword { addTrait(.boldFontMask, to: storage, in: r) }
            }
        }
        func matches(_ re: NSRegularExpression) -> [NSTextCheckingResult] {
            re.matches(in: string, range: full).filter { m in
                !code.contains { NSIntersectionRange($0, m.range).length > 0 }
            }
        }

        for h in MarkdownSyntax.headings(in: string, range: full, codeBlocks: code) {
            let size = headingSizes[h.level - 1]
            storage.addAttribute(.font, value: NSFont.monospacedSystemFont(ofSize: size, weight: .bold), range: h.range)
            let hashes = (string as NSString).range(of: "#", options: [], range: h.range)
            if hashes.location != NSNotFound {
                storage.addAttribute(.foregroundColor, value: markerColor,
                                     range: NSRange(location: hashes.location, length: h.level))
            }
        }
        for m in matches(quote) {
            storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: m.range)
            addTrait(.italicFontMask, to: storage, in: m.range)
        }
        for m in matches(listMarker) {
            storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: m.range(at: 1))
        }
        for m in matches(taskBox) {
            storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: m.range(at: 1))
        }
        for m in matches(rule) {
            storage.addAttribute(.foregroundColor, value: markerColor, range: m.range)
        }
        for m in matches(bold) {
            addTrait(.boldFontMask, to: storage, in: m.range)
            dimDelimiters(m, width: 2, in: storage)
        }
        for m in matches(italic) {
            addTrait(.italicFontMask, to: storage, in: m.range)
            dimDelimiters(m, width: 1, in: storage)
        }
        for m in matches(strike) {
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: m.range)
            dimDelimiters(m, width: 2, in: storage)
        }
        for m in matches(link) {
            storage.addAttribute(.foregroundColor, value: markerColor, range: m.range)
            storage.addAttribute(.foregroundColor, value: NSColor.linkColor, range: m.range(at: 1))
        }
        // Inline code last so its styling wins over emphasis inside it.
        for m in matches(inlineCode) {
            storage.addAttributes([
                .foregroundColor: NSColor.systemPink,
                .backgroundColor: NSColor.quaternaryLabelColor.withAlphaComponent(0.15),
            ], range: m.range)
        }
    }

    private static func color(for kind: CodeHighlighter.Kind) -> NSColor {
        switch kind {
        case .keyword, .tag: .systemPurple
        case .string: .systemRed
        case .number: .systemBlue
        case .comment: .secondaryLabelColor
        case .type, .attribute: .systemTeal
        case .function: .systemIndigo
        case .variable, .property: .systemCyan
        case .meta: .systemOrange
        case .inserted: .systemGreen
        case .deleted: .systemRed
        }
    }

    private static func addTrait(_ trait: NSFontTraitMask, to storage: NSTextStorage, in range: NSRange) {
        storage.enumerateAttribute(.font, in: range) { value, sub, _ in
            guard let font = value as? NSFont else { return }
            storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: trait), range: sub)
        }
    }

    private static func dimDelimiters(_ m: NSTextCheckingResult, width: Int, in storage: NSTextStorage) {
        let r = m.range
        guard r.length >= width * 2 else { return }
        storage.addAttribute(.foregroundColor, value: markerColor, range: NSRange(location: r.location, length: width))
        storage.addAttribute(.foregroundColor, value: markerColor, range: NSRange(location: NSMaxRange(r) - width, length: width))
    }
}
