import Foundation
@testable import QuickNotes

// The hand-written renderer QuickNotes used before swift-markdown, kept
// unchanged (renamed) as the baseline for MarkdownRendererPerfTests.

/// Converts a note's Markdown (CommonMark basics + GitHub tables, task lists
/// and strikethrough) to HTML for the preview. Raw HTML in the note is shown
/// as text, never executed.
nonisolated enum LegacyMarkdownRenderer {
    /// - Parameters:
    ///   - baseURL: the note's folder; relative image paths are resolved
    ///     against it and loaded through `AssetURL`.
    ///   - fallbackBaseURL: tried when the image isn't in `baseURL` (the
    ///     notes folder, for links written relative to it).
    static func html(from markdown: String, baseURL: URL?, fallbackBaseURL: URL? = nil) -> String {
        let lines = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\t", with: "    ")
            .components(separatedBy: "\n")
        let bases = [baseURL, fallbackBaseURL].compactMap { $0 }
        return resolvingInPageLinks(BlockParser(baseURLs: bases).render(lines))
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

// MARK: - Blocks

nonisolated private final class BlockParser {
    let baseURLs: [URL]
    /// How often each heading anchor was used, so repeats become `x-1`, `x-2`.
    private var slugCounts: [String: Int] = [:]

    init(baseURLs: [URL]) { self.baseURLs = baseURLs }

    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
    private static let fence = re("^ {0,3}(```|~~~)\\s*([^`\\s]*)")
    private static let heading = re("^ {0,3}(#{1,6})[ ]+(.*?)(?:[ ]+#+)?[ ]*$")
    private static let rule = re("^ {0,3}([-*_])(?:[ ]*\\1){2,}[ ]*$")
    private static let quote = re("^ {0,3}> ?(.*)$")
    private static let listItem = re("^( *)([-*+]|(\\d{1,9})[.)])[ ]+(.*)$")
    private static let tableSeparator = re("^ *\\|? *:?-+:? *(\\| *:?-+:? *)*\\|? *$")
    private static let task = re("^\\[([ xX])\\][ ]+(.*)$")

    func render(_ lines: [String]) -> String {
        var out: [String] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                i += 1
            } else if let m = Self.fence.firstMatch(line) {
                out.append(codeBlock(lines, &i, fence: m.group(1, in: line), language: m.group(2, in: line)))
            } else if let m = Self.heading.firstMatch(line) {
                let level = m.group(1, in: line).count
                let (text, customID) = MarkdownSyntax.splitHeadingID(m.group(2, in: line))
                let id = customID ?? uniqueSlug(text)
                out.append("<h\(level) id=\"\(HTML.escape(id))\">\(Inline(baseURLs: baseURLs).render(text))</h\(level)>")
                i += 1
            } else if Self.rule.firstMatch(line) != nil {
                out.append("<hr>")
                i += 1
            } else if Self.quote.firstMatch(line) != nil {
                var inner: [String] = []
                while i < lines.count, let m = Self.quote.firstMatch(lines[i]) {
                    inner.append(m.group(1, in: lines[i]))
                    i += 1
                }
                out.append("<blockquote>\n\(render(inner))\n</blockquote>")
            } else if isTableStart(lines, i) {
                out.append(table(lines, &i))
            } else if Self.listItem.firstMatch(line) != nil {
                out.append(list(lines, &i))
            } else {
                var para: [String] = []
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).isEmpty,
                      para.isEmpty || !startsBlock(lines, i) {
                    para.append(lines[i].trimmingCharacters(in: .whitespaces))
                    i += 1
                }
                out.append("<p>\(Inline(baseURLs: baseURLs).render(para.joined(separator: "\n")))</p>")
            }
        }
        return out.joined(separator: "\n")
    }

    private func startsBlock(_ lines: [String], _ i: Int) -> Bool {
        let l = lines[i]
        return Self.fence.firstMatch(l) != nil || Self.heading.firstMatch(l) != nil || Self.rule.firstMatch(l) != nil
            || Self.quote.firstMatch(l) != nil || Self.listItem.firstMatch(l) != nil || isTableStart(lines, i)
    }

    // MARK: Code

    private func codeBlock(_ lines: [String], _ i: inout Int, fence: String, language: String) -> String {
        i += 1
        var body: [String] = []
        while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(fence) {
            body.append(lines[i])
            i += 1
        }
        i += 1 // closing fence (or past the end)
        let code = body.joined(separator: "\n")
        guard !language.isEmpty else {
            return "<figure class=\"code\"><pre><code>\(HTML.escape(code))</code></pre></figure>"
        }
        let lang = HTML.escape(language)
        return "<figure class=\"code\"><figcaption>\(lang)</figcaption><pre><code class=\"language-\(lang)\">"
            + CodeHighlighter.html(for: code, language: language) + "</code></pre></figure>"
    }

    // MARK: Tables

    private func isTableStart(_ lines: [String], _ i: Int) -> Bool {
        guard i + 1 < lines.count, lines[i].contains("|") else { return false }
        let sep = lines[i + 1]
        return sep.contains("-") && (sep.contains("|") || lines[i].hasPrefix("|"))
            && Self.tableSeparator.firstMatch(sep) != nil
    }

    private func table(_ lines: [String], _ i: inout Int) -> String {
        let header = cells(lines[i])
        let aligns: [String?] = cells(lines[i + 1]).map { spec in
            switch (spec.hasPrefix(":"), spec.hasSuffix(":")) {
            case (true, true): return "center"
            case (true, false): return "left"
            case (false, true): return "right"
            default: return nil
            }
        }
        i += 2
        var rows: [[String]] = []
        while i < lines.count, lines[i].contains("|"), !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
            rows.append(cells(lines[i]))
            i += 1
        }
        let inline = Inline(baseURLs: baseURLs)
        func row(_ values: [String], tag: String) -> String {
            let tds = header.indices.map { c -> String in
                let style = (c < aligns.count ? aligns[c] : nil).map { " style=\"text-align:\($0)\"" } ?? ""
                return "<\(tag)\(style)>\(inline.render(c < values.count ? values[c] : ""))</\(tag)>"
            }
            return "<tr>\n" + tds.joined(separator: "\n") + "\n</tr>"
        }
        var html = "<table>\n<thead>\n\(row(header, tag: "th"))\n</thead>"
        if !rows.isEmpty {
            html += "\n<tbody>\n" + rows.map { row($0, tag: "td") }.joined(separator: "\n") + "\n</tbody>"
        }
        return html + "\n</table>"
    }

    private func cells(_ line: String) -> [String] {
        let escapedPipe = "\u{E002}"
        var s = line.replacingOccurrences(of: "\\|", with: escapedPipe).trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.components(separatedBy: "|").map {
            $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: escapedPipe, with: "|")
        }
    }

    // MARK: Lists

    private func list(_ lines: [String], _ i: inout Int) -> String {
        let first = Self.listItem.firstMatch(lines[i])!
        let indent = first.group(1, in: lines[i]).count
        let ordered = first.range(at: 3).location != NSNotFound
        let start = ordered ? Int(first.group(3, in: lines[i])) ?? 1 : 1
        var items: [String] = []
        // Next non-blank line after a run of blanks, reused for the whole run.
        var nextNonBlank: (after: Int, at: Int?)?

        while i < lines.count, let m = Self.listItem.firstMatch(lines[i]),
              m.group(1, in: lines[i]).count == indent, (m.range(at: 3).location != NSNotFound) == ordered {
            var text = [m.group(4, in: lines[i])]
            var children: [String] = []
            i += 1
            while i < lines.count {
                let l = lines[i]
                let blank = l.trimmingCharacters(in: .whitespaces).isEmpty
                let lineIndent = l.prefix { $0 == " " }.count
                if blank {
                    // A blank line continues the item only if indented content follows.
                    if nextNonBlank.map({ $0.after > i || ($0.at ?? .max) <= i }) ?? true {
                        let found = lines[(i + 1)...].firstIndex { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                        nextNonBlank = (after: i, at: found)
                    }
                    guard let next = nextNonBlank?.at,
                          lines[next].prefix(while: { $0 == " " }).count > indent else { break }
                    children.append("")
                } else if lineIndent > indent {
                    children.append(l)
                } else if children.isEmpty, !startsBlock(lines, i) {
                    text.append(l.trimmingCharacters(in: .whitespaces)) // lazy continuation
                } else {
                    break
                }
                i += 1
            }
            items.append(listItem(text.joined(separator: "\n"), children: children, ordered: ordered))
        }
        let tag = ordered ? "ol" : "ul"
        let open = ordered && start != 1 ? "<ol start=\"\(start)\">" : "<\(tag)>"
        return open + "\n" + items.joined(separator: "\n") + "\n</\(tag)>"
    }

    private func listItem(_ text: String, children: [String], ordered: Bool) -> String {
        let inline = Inline(baseURLs: baseURLs)
        var open = "<li>"
        var content = inline.render(text)
        if !ordered, let t = Self.task.firstMatch(text) {
            let checked = t.group(1, in: text) == " " ? "" : " checked"
            open = "<li class=\"task\">"
            content = "<input type=\"checkbox\" disabled\(checked)> " + inline.render(t.group(2, in: text))
        }
        guard children.contains(where: { !$0.isEmpty }) else { return open + content + "</li>" }
        let minIndent = children.filter { !$0.isEmpty }.map { $0.prefix { $0 == " " }.count }.min() ?? 0
        let dedented = children.map { $0.isEmpty ? $0 : String($0.dropFirst(minIndent)) }
        return open + content + "\n" + render(dedented) + "\n</li>"
    }

    private func uniqueSlug(_ text: String) -> String {
        let base = slug(text)
        let seen = slugCounts[base, default: 0]
        slugCounts[base] = seen + 1
        return seen == 0 ? base : "\(base)-\(seen)"
    }

    private func slug(_ text: String) -> String {
        let words = text.lowercased().components(separatedBy: .whitespaces).map {
            $0.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" }
                .map(String.init).joined()
        }
        return words.filter { !$0.isEmpty }.joined(separator: "-")
    }
}

// MARK: - Inline

nonisolated private struct Inline {
    let baseURLs: [URL]

    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p) }
    private static let backslash = re("\\\\([!\"#$%&'()*+,\\-./:;<=>?@\\[\\\\\\]^_`{|}~])")
    private static let code = re("(`+)(?!`)(.+?)(?<!`)\\1(?!`)")
    private static let url = "((?:[^()\\s]|\\([^()\\s]*\\))+)(?:\\s+\"([^\"]*)\")?"
    private static let image = re("!\\[([^\\]]*)\\]\\(" + url + "\\)")
    private static let link = re("\\[([^\\]]+)\\]\\(" + url + "\\)")
    private static let strong = re("(\\*\\*|__)(?=\\S)(.+?)(?<=\\S)\\1")
    private static let em = re("(?<![*_\\w])([*_])(?![\\s*_])(.+?)(?<![\\s*_])\\1(?![*_\\w])")
    private static let del = re("~~(?=\\S)(.+?)(?<=\\S)~~")
    /// `<u>…</u>` is the only HTML a note may use (Markdown has no underline).
    private static let underline = re("&lt;u&gt;(.+?)&lt;/u&gt;")

    func render(_ text: String) -> String {
        // Placeholders carry a per-call token so nested calls (link text)
        // can't collide with this call's stash.
        let token = UInt32.random(in: 0...UInt32.max)
        var stash: [String] = []
        func keep(_ html: String) -> String {
            stash.append(html)
            return "\u{E000}\(token).\(stash.count - 1)\u{E001}"
        }

        var s = text
        s = Self.backslash.replace(in: s) { m, str in keep(HTML.escape(m.group(1, in: str))) }
        s = Self.code.replace(in: s) { m, str in
            keep("<code>\(HTML.escape(m.group(2, in: str).trimmingCharacters(in: .whitespaces)))</code>")
        }
        s = Self.image.replace(in: s) { m, str in
            let alt = HTML.escape(m.group(1, in: str))
            let title = m.range(at: 3).location != NSNotFound ? " title=\"\(HTML.escape(m.group(3, in: str)))\"" : ""
            return keep("<img src=\"\(HTML.escape(imageSource(m.group(2, in: str))))\" alt=\"\(alt)\"\(title)>")
        }
        s = Self.link.replace(in: s) { m, str in
            keep("<a href=\"\(HTML.escape(safeHref(m.group(2, in: str))))\">\(render(m.group(1, in: str)))</a>")
        }
        s = HTML.escape(s)
        s = Self.strong.replace(in: s) { m, str in "<strong>\(m.group(2, in: str))</strong>" }
        s = Self.em.replace(in: s) { m, str in "<em>\(m.group(2, in: str))</em>" }
        s = Self.del.replace(in: s) { m, str in "<del>\(m.group(1, in: str))</del>" }
        s = Self.underline.replace(in: s) { m, str in "<u>\(m.group(1, in: str))</u>" }

        // One pass; an entry may contain earlier placeholders (e.g. code
        // inside link text), which are restored the same way.
        guard !stash.isEmpty else { return s }
        let placeholder = try! NSRegularExpression(pattern: "\u{E000}\(token)\\.(\\d+)\u{E001}")
        func restore(_ text: String) -> String {
            placeholder.replace(in: text) { m, str in
                Int(m.group(1, in: str)).flatMap { $0 < stash.count ? restore(stash[$0]) : nil } ?? ""
            }
        }
        return restore(s)
    }

    private func scheme(of url: String) -> String? {
        guard let colon = url.firstIndex(of: ":"), !url[..<colon].contains("/") else { return nil }
        return url[..<colon].lowercased()
    }

    private func safeHref(_ url: String) -> String {
        guard let scheme = scheme(of: url) else { return url }
        return ["http", "https", "mailto", "file", "tel"].contains(scheme) ? url : "#"
    }

    /// Remote and data: images are left as is; local image files are loaded
    /// through `AssetURL` (never embedded, so the HTML stays small).
    private func imageSource(_ src: String) -> String {
        let scheme = scheme(of: src)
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
