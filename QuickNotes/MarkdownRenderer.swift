import Foundation
import Markdown

/// Converts a note's Markdown (CommonMark + GitHub tables, task lists,
/// strikethrough and autolinks, parsed by swift-markdown) to HTML for the
/// preview. Raw HTML in the note is shown
/// as text, never executed.
nonisolated enum MarkdownRenderer {
    /// - Parameters:
    ///   - baseURL: the note's folder; relative image paths are resolved
    ///     against it and loaded through `AssetURL`.
    ///   - fallbackBaseURL: tried when the image isn't in `baseURL` (the
    ///     notes folder, for links written relative to it).
    static func html(from markdown: String, baseURL: URL?, fallbackBaseURL: URL? = nil) -> String {
        // Literal punctuation (no smart quotes), as typed.
        let document = Document(parsing: markdown, options: [.disableSmartOpts, .disableSourcePosOpts])
        var writer = HTMLWriter(baseURLs: [baseURL, fallbackBaseURL].compactMap { $0 })
        return resolvingInPageLinks(writer.blocks(document.children))
    }

    // MARK: In-page links

    /// Points `href="#x"` at a heading that exists. Notes often link to short
    /// names (`#block` for "Block Elements", `#list` for "Lists"), so an
    /// anchor with no exact match goes to the one heading that matches it
    /// best; an ambiguous or unknown anchor is left as is.
    private static func resolvingInPageLinks(_ html: String) -> String {
        let ids = headingID.matches(in: html, range: NSRange(html.startIndex..., in: html))
            .map { $0.group(1, in: html) }
        guard !ids.isEmpty else { return html }
        return inPageHref.replace(in: html) { m, str in
            let fragment = m.group(1, in: str)
            return "href=\"#\(resolveAnchor(fragment, among: ids) ?? fragment)\""
        }
    }

    static func resolveAnchor(_ fragment: String, among ids: [String]) -> String? {
        if ids.contains(fragment) { return fragment }
        let f = (fragment.removingPercentEncoding ?? fragment).lowercased()
        guard !f.isEmpty else { return nil }
        if ids.contains(f) { return f }
        let tiers: [(String) -> Bool] = [
            { $0.hasPrefix(f + "-") },                                          // first word
            { $0.hasPrefix(f) },                                                // prefix ("list" → "lists")
            { $0.split(separator: "-").contains { $0.hasPrefix(f) } },          // any word
            { String($0.split(separator: "-").compactMap(\.first)) == f },      // initials ("hr")
        ]
        for matches in tiers {
            let found = ids.filter(matches)
            if found.count == 1 { return found[0] }
            if found.count > 1 { return nil }
        }
        return nil
    }

    private static let headingID = try! NSRegularExpression(pattern: "<h[1-6] id=\"([^\"]*)\"")
    private static let inPageHref = try! NSRegularExpression(pattern: "href=\"#([^\"]*)\"")

    /// A complete page around rendered body HTML.
    /// - Parameter style: fonts and colours added after the stylesheet
    ///   (nil for printing, which keeps the default look).
    static func document(bodyHTML: String, style: NoteStyle? = nil) -> String {
        """
        <!DOCTYPE html>
        <html><head><meta charset="utf-8">
        <meta name="color-scheme" content="light dark">
        <style>\(stylesheet)</style>
        <style id="note-style">\(style?.previewCSS ?? "")</style>
        </head><body><article id="content">\(bodyHTML)</article>
        <script>\(script)</script></body></html>
        """
    }

    /// In-page links (`[x](#heading)`) scroll to their heading. Matches the
    /// anchor as written, then as a slug, so `#The End` finds `the-end`.
    private static let script = """
    document.addEventListener('click', function (event) {
      var link = event.target.closest('a[href^="#"]');
      if (!link) return;
      event.preventDefault();
      var raw = decodeURIComponent(link.getAttribute('href').slice(1));
      var slug = raw.trim().toLowerCase().replace(/\\s+/g, '-').replace(/[^\\p{L}\\p{N}_-]/gu, '');
      var target = document.getElementById(raw) || document.getElementById(slug);
      if (target) target.scrollIntoView({ block: 'start' });
    });
    """

    private static let stylesheet = """
    :root { color-scheme: light dark; --fg:#1d1d1f; --muted:#6e6e73; --border:#d2d2d7; --code-bg:#f5f5f7;
      --kw:#ad3da4; --str:#c41a16; --num:#1c00cf; --com:#707f8c; --type:#3e8087; --fn:#326d74; --var:#0f68a0;
      --meta:#643820; --ins:#1a7f37; --ins-bg:#e6ffec; --del:#cf222e; --del-bg:#ffebe9; }
    @media (prefers-color-scheme: dark) { :root { --fg:#f5f5f7; --muted:#98989d; --border:#3a3a3c; --code-bg:#1c1c1e;
      --kw:#ff7ab2; --str:#ff8170; --num:#d9c97c; --com:#7f8c98; --type:#acf2e4; --fn:#78c2b3; --var:#4eb0cc;
      --meta:#fd8f3f; --ins:#56d364; --ins-bg:#12261e; --del:#f85149; --del-bg:#25171c; } }
    body { font: 15px/1.6 -apple-system, BlinkMacSystemFont, sans-serif; color: var(--fg); margin: 0; background: var(--bg, transparent); }
    article { max-width: 760px; margin: 0 auto; padding: 24px 28px 64px; }
    h1, h2 { border-bottom: 1px solid var(--border); padding-bottom: .25em; }
    h1, h2, h3, h4, h5, h6 { line-height: 1.25; margin: 1.4em 0 .6em; color: var(--heading, inherit); }
    a { color: var(--link, #0a66d8); } img { max-width: 100%; }
    blockquote { margin: 0; padding: 0 1em; color: var(--muted); border-left: 4px solid var(--border); }
    hr { border: 0; border-top: 1px solid var(--border); margin: 2em 0; }
    li.task { list-style: none; margin-left: -1.3em; }
    code { font: .87em ui-monospace, SFMono-Regular, Menlo, monospace; color: var(--code-fg, inherit); background: var(--code-bg); padding: .15em .35em; border-radius: 4px; }
    figure.code { margin: 1em 0; background: var(--code-bg); border: 1px solid var(--border); border-radius: 8px; overflow: hidden; }
    figure.code figcaption { font: 11px ui-monospace, Menlo, monospace;
      color: var(--muted); padding: 6px 12px; border-bottom: 1px solid var(--border); }
    figure.code pre { margin: 0; padding: 12px; overflow-x: auto; }
    figure.code code { background: none; padding: 0; line-height: 1.5; }
    table { border-collapse: collapse; margin: 1em 0; display: block; overflow-x: auto; }
    th, td { border: 1px solid var(--border); padding: 6px 12px; }
    th { background: var(--code-bg); font-weight: 600; }
    .tok-keyword { color: var(--kw); font-weight: 600; } .tok-string { color: var(--str); }
    .tok-number { color: var(--num); } .tok-comment { color: var(--com); font-style: italic; }
    .tok-type { color: var(--type); } .tok-function { color: var(--fn); } .tok-variable, .tok-property { color: var(--var); }
    .tok-tag { color: var(--kw); } .tok-attribute { color: var(--fn); } .tok-meta { color: var(--meta); }
    .tok-inserted { color: var(--ins); background: var(--ins-bg); display: inline-block; width: 100%; }
    .tok-deleted { color: var(--del); background: var(--del-bg); display: inline-block; width: 100%; }
    @media print { body { font-size: 11pt; } article { max-width: none; padding: 0; }
      figure.code, table, img, blockquote { break-inside: avoid; } h1, h2, h3 { break-after: avoid; }
      figure.code pre { white-space: pre-wrap; } table { display: table; } }
    """
}

// MARK: - HTML from swift-markdown's syntax tree

/// Walks a parsed note (CommonMark + GitHub tables, task lists and
/// strikethrough, via swift-markdown / cmark-gfm) and writes the preview's
/// HTML. Raw HTML is shown as text, never run.
nonisolated private struct HTMLWriter {
    let baseURLs: [URL]
    /// How often each heading anchor was used, so repeats become `x-1`, `x-2`.
    private var slugCounts: [String: Int] = [:]

    init(baseURLs: [URL]) { self.baseURLs = baseURLs }

    mutating func blocks(_ children: MarkupChildren) -> String {
        var out: [String] = []
        for child in children {
            let html = block(child)
            if !html.isEmpty { out.append(html) }
        }
        return out.joined(separator: "\n")
    }

    private mutating func block(_ node: Markup) -> String {
        switch node {
        case let h as Heading:
            let (title, customID) = splitID(h)
            let id = customID ?? uniqueSlug(title.plain)
            return "<h\(h.level) id=\"\(HTML.escape(id))\">\(title.html)</h\(h.level)>"
        case let p as Paragraph:
            return "<p>\(inlines(p.children))</p>"
        case let q as BlockQuote:
            return "<blockquote>\n\(blocks(q.children))\n</blockquote>"
        case let list as UnorderedList:
            return "<ul>\n" + items(list.listItems) + "\n</ul>"
        case let list as OrderedList:
            let open = list.startIndex != 1 ? "<ol start=\"\(list.startIndex)\">" : "<ol>"
            return open + "\n" + items(list.listItems) + "\n</ol>"
        case let code as CodeBlock:
            return codeBlock(code)
        case is ThematicBreak:
            return "<hr>"
        case let html as HTMLBlock:
            let raw = html.rawHTML.trimmingCharacters(in: .newlines)
            return raw.isEmpty ? "" : "<p>\(HTML.escape(raw))</p>"
        case let table as Table:
            return self.table(table)
        default:
            return blocks(node.children)
        }
    }

    private mutating func items<S: Sequence<ListItem>>(_ items: S) -> String {
        var out: [String] = []
        for i in items { out.append(item(i)) }
        return out.joined(separator: "\n")
    }

    /// A list item's first paragraph sits directly in the `<li>` (as GitHub
    /// shows tight lists); later blocks follow on their own lines.
    private mutating func item(_ item: ListItem) -> String {
        var open = "<li>"
        var parts: [String] = []
        for (i, child) in item.children.enumerated() {
            if i == 0, let p = child as? Paragraph {
                parts.append(inlines(p.children))
            } else {
                parts.append(block(child))
            }
        }
        if let box = item.checkbox {
            open = "<li class=\"task\">"
            let checked = box == .checked ? " checked" : ""
            if parts.isEmpty { parts = [""] }
            parts[0] = "<input type=\"checkbox\" disabled\(checked)> " + parts[0]
        }
        guard parts.count > 1 else { return open + (parts.first ?? "") + "</li>" }
        return open + parts[0] + "\n" + parts.dropFirst().joined(separator: "\n") + "\n</li>"
    }

    private func codeBlock(_ block: CodeBlock) -> String {
        var code = block.code
        if code.hasSuffix("\n") { code.removeLast() }
        let language = (block.language ?? "").split(separator: " ").first.map(String.init) ?? ""
        guard !language.isEmpty else {
            return "<figure class=\"code\"><pre><code>\(HTML.escape(code))</code></pre></figure>"
        }
        let lang = HTML.escape(language)
        return "<figure class=\"code\"><figcaption>\(lang)</figcaption><pre><code class=\"language-\(lang)\">"
            + CodeHighlighter.html(for: code, language: language) + "</code></pre></figure>"
    }

    private func table(_ table: Table) -> String {
        let alignments = table.columnAlignments
        let columns = max(table.maxColumnCount, alignments.count)
        func row(_ cells: [Table.Cell], tag: String) -> String {
            let html = (0..<columns).map { i -> String in
                let style: String
                switch i < alignments.count ? alignments[i] : nil {
                case .left: style = " style=\"text-align:left\""
                case .center: style = " style=\"text-align:center\""
                case .right: style = " style=\"text-align:right\""
                case nil: style = ""
                }
                let content = i < cells.count ? inlines(cells[i].children) : ""
                return "<\(tag)\(style)>\(content)</\(tag)>"
            }
            return "<tr>\n" + html.joined(separator: "\n") + "\n</tr>"
        }
        var out = "<table>\n<thead>\n" + row(Array(table.head.cells), tag: "th") + "\n</thead>"
        let body: [String] = table.body.rows.map { row(Array($0.cells), tag: "td") }
        if !body.isEmpty { out += "\n<tbody>\n" + body.joined(separator: "\n") + "\n</tbody>" }
        return out + "\n</table>"
    }

    // MARK: Inline

    private func inlines(_ children: MarkupChildren) -> String {
        children.map { inline($0) }.joined()
    }

    private func inline(_ node: Markup) -> String {
        switch node {
        case let t as Text: return HTML.escape(t.string)
        case is SoftBreak: return "\n"
        case is LineBreak: return "<br>\n"
        case let e as Emphasis: return "<em>\(inlines(e.children))</em>"
        case let s as Strong: return "<strong>\(inlines(s.children))</strong>"
        case let s as Strikethrough: return "<del>\(inlines(s.children))</del>"
        case let c as InlineCode: return "<code>\(HTML.escape(c.code))</code>"
        case let h as InlineHTML: return HTML.escape(h.rawHTML)
        case let link as Link:
            let href = Self.safeHref(link.destination ?? "")
            return "<a href=\"\(HTML.escape(href))\">\(inlines(link.children))</a>"
        case let image as Image:
            let title = image.title.map { " title=\"\(HTML.escape($0))\"" } ?? ""
            return "<img src=\"\(HTML.escape(imageSource(image.source ?? "")))\" alt=\"\(HTML.escape(image.plainText))\"\(title)>"
        default:
            return inlines(node.children)
        }
    }

    // MARK: Headings

    /// The heading's HTML and plain text without a trailing `{#id}`, and that id.
    private func splitID(_ heading: Heading) -> (title: (html: String, plain: String), id: String?) {
        let children = Array(heading.children)
        if let last = children.last as? Text {
            let (rest, id) = MarkdownSyntax.splitHeadingID(last.string)
            if let id {
                let before = children.dropLast()
                var html = before.map { inline($0) }.joined()
                html += HTML.escape(rest)
                let plain = before.map { ($0 as? PlainTextConvertibleMarkup)?.plainText ?? "" }.joined() + rest
                return ((html.trimmingCharacters(in: .whitespaces), plain), id)
            }
        }
        return ((inlines(heading.children), heading.plainText), nil)
    }

    private mutating func uniqueSlug(_ text: String) -> String {
        let base = Self.slug(text)
        let seen = slugCounts[base, default: 0]
        slugCounts[base] = seen + 1
        return seen == 0 ? base : "\(base)-\(seen)"
    }

    private static func slug(_ text: String) -> String {
        let words = text.lowercased().components(separatedBy: .whitespaces).map {
            $0.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" }
                .map(String.init).joined()
        }
        return words.filter { !$0.isEmpty }.joined(separator: "-")
    }

    // MARK: URLs

    private static func scheme(of url: String) -> String? {
        guard let colon = url.firstIndex(of: ":"), !url[..<colon].contains("/") else { return nil }
        return url[..<colon].lowercased()
    }

    private static func safeHref(_ url: String) -> String {
        guard let scheme = scheme(of: url) else { return url }
        return ["http", "https", "mailto", "file", "tel"].contains(scheme) ? url : "#"
    }

    /// Remote and data: images are left as is; local image files are loaded
    /// through `AssetURL` (never embedded, so the HTML stays small).
    private func imageSource(_ src: String) -> String {
        let scheme = Self.scheme(of: src)
        if scheme == "data" { return src.lowercased().hasPrefix("data:image/") ? src : "" }
        if scheme == "http" || scheme == "https" { return src }

        let fileURL: URL?
        if scheme == "file" {
            fileURL = URL(string: src)
        } else if scheme == nil {
            let path = src.removingPercentEncoding ?? src
            fileURL = path.hasPrefix("/") ? URL(fileURLWithPath: path)
                : baseURLs.lazy.map { $0.appendingPathComponent(path) }
                    .first { FileManager.default.fileExists(atPath: $0.path) }
        } else {
            return ""
        }
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path),
              let asset = AssetURL.url(for: fileURL) else { return src }
        return asset.absoluteString
    }
}

// MARK: - Regex helpers

nonisolated private extension NSRegularExpression {
    func firstMatch(_ s: String) -> NSTextCheckingResult? {
        firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length))
    }

    /// Replaces every match with `transform`'s result (computed on the original string).
    func replace(in s: String, _ transform: (NSTextCheckingResult, String) -> String) -> String {
        let ns = s as NSString
        var out = ""
        var cursor = 0
        for m in matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            out += transform(m, s)
            cursor = NSMaxRange(m.range)
        }
        return out + ns.substring(from: cursor)
    }
}

nonisolated private extension NSTextCheckingResult {
    func group(_ i: Int, in s: String) -> String {
        let r = range(at: i)
        return r.location == NSNotFound ? "" : (s as NSString).substring(with: r)
    }
}
