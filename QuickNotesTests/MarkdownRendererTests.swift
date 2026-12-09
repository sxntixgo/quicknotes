import Foundation
import Testing
@testable import QuickNotes

@MainActor
struct MarkdownRendererTests {
    private func html(_ md: String, baseURL: URL? = nil) -> String {
        MarkdownRenderer.html(from: md, baseURL: baseURL)
    }

    // MARK: Blocks

    @Test func emptyInputRendersNothing() {
        #expect(html("") == "")
        #expect(html("\n\n  \n") == "")
    }

    @Test func headingsGetLevelAndAnchorID() {
        #expect(html("# Hello World") == #"<h1 id="hello-world">Hello World</h1>"#)
        #expect(html("### Third") == #"<h3 id="third">Third</h3>"#)
        #expect(html("###### Six") == #"<h6 id="six">Six</h6>"#)
    }

    @Test func repeatedHeadingsGetUniqueAnchors() {
        #expect(html("# Notes\n# Notes\n# Notes")
            == "<h1 id=\"notes\">Notes</h1>\n<h1 id=\"notes-1\">Notes</h1>\n<h1 id=\"notes-2\">Notes</h1>")
    }

    @Test func headingAnchorDropsPunctuationLikeGitHub() {
        #expect(html("## What's new?").contains(#"id="whats-new""#))
    }

    @Test func inPageLinksKeepTheirFragment() {
        #expect(html("[Jump](#the-end)") == ##"<p><a href="#the-end">Jump</a></p>"##)
    }

    // MARK: In-page links

    private func href(_ md: String) -> String? {
        let out = html(md)
        guard let r = out.range(of: #"href="[^"]*""#, options: .regularExpression) else { return nil }
        return String(out[r].dropFirst(6).dropLast())
    }

    @Test func customHeadingIDIsUsedAndHidden() {
        #expect(html("## Block Elements {#block}") == #"<h2 id="block">Block Elements</h2>"#)
    }

    @Test(arguments: [
        ("[x](#block)\n## Block Elements\n## Blockquotes", "#block-elements"),  // first word
        ("[x](#list)\n## Lists", "#lists"),                                     // prefix
        ("[x](#html)\n## Inline HTML", "#inline-html"),                         // a later word
        ("[x](#hr)\n## Horizontal Rules", "#horizontal-rules"),                 // initials
        ("[x](#code)\n## Code Blocks\n## Code", "#code"),                       // exact wins
        ("[x](#The-End)\n## The End", "#the-end"),                              // case
        ("## Lists\n[x](#list)", "#lists"),                                     // link after heading
    ])
    func inPageLinksResolveToTheClosestHeading(_ md: String, _ expected: String) {
        #expect(href(md) == expected)
    }

    @Test func ambiguousOrUnknownAnchorsAreLeftAlone() {
        #expect(href("[x](#p)\n## Philosophy\n## Paragraphs") == "#p")
        #expect(href("[x](#img)\n## Images") == "#img")
    }

    @Test func externalLinksAreNotTouched() {
        #expect(href("[x](https://e.com/#list)\n## Lists") == "https://e.com/#list")
    }

    @Test func hashWithoutSpaceIsAParagraph() {
        #expect(html("#tag") == "<p>#tag</p>")
    }

    @Test func consecutiveLinesFormOneParagraph() {
        #expect(html("one\ntwo\n\nthree") == "<p>one\ntwo</p>\n<p>three</p>")
    }

    @Test func unorderedAndOrderedLists() {
        #expect(html("- a\n- b") == "<ul>\n<li>a</li>\n<li>b</li>\n</ul>")
        #expect(html("1. a\n2. b") == "<ol>\n<li>a</li>\n<li>b</li>\n</ol>")
    }

    @Test func orderedListKeepsItsStartNumber() {
        #expect(html("3. c\n4. d") == "<ol start=\"3\">\n<li>c</li>\n<li>d</li>\n</ol>")
    }

    @Test func nestedListsByIndentation() {
        let out = html("- a\n  - b\n- c")
        #expect(out == "<ul>\n<li>a\n<ul>\n<li>b</li>\n</ul>\n</li>\n<li>c</li>\n</ul>")
    }

    @Test func taskListItemsRenderCheckboxes() {
        let out = html("- [ ] todo\n- [x] done")
        #expect(out.contains(#"<li class="task"><input type="checkbox" disabled> todo</li>"#))
        #expect(out.contains(#"<li class="task"><input type="checkbox" disabled checked> done</li>"#))
    }

    @Test func blockquoteRendersInnerMarkdown() {
        #expect(html("> **hi**\n> there") == "<blockquote>\n<p><strong>hi</strong>\nthere</p>\n</blockquote>")
    }

    @Test func horizontalRule() {
        #expect(html("a\n\n---\n\nb") == "<p>a</p>\n<hr>\n<p>b</p>")
    }

    // MARK: Tables

    @Test func tableWithHeaderBodyAndAlignment() {
        let md = """
        | Name | Qty | Price |
        |:-----|:---:|------:|
        | Apple | 3 | $1 |
        | **Pear** | 10 | $2 |
        """
        let out = html(md)
        #expect(out.hasPrefix("<table>\n<thead>\n<tr>"))
        #expect(out.contains(#"<th style="text-align:left">Name</th>"#))
        #expect(out.contains(#"<th style="text-align:center">Qty</th>"#))
        #expect(out.contains(#"<th style="text-align:right">Price</th>"#))
        #expect(out.contains(#"<td style="text-align:left"><strong>Pear</strong></td>"#))
        #expect(out.components(separatedBy: "<tr>").count - 1 == 3)
        #expect(out.hasSuffix("</tbody>\n</table>"))
    }

    @Test func tableWithoutOuterPipesAndEscapedPipe() {
        let out = html("a | b\n--- | ---\nx \\| y | z")
        #expect(out.contains("<th>a</th>"))
        #expect(out.contains("<td>x | y</td>"))
        #expect(out.contains("<td>z</td>"))
    }

    @Test func shortRowsArePaddedToHeaderWidth() {
        let out = html("| a | b |\n|---|---|\n| 1 |")
        #expect(out.contains("<td>1</td>\n<td></td>"))
    }

    @Test func pipeLineWithoutSeparatorIsNotATable() {
        #expect(html("a | b\nc | d") == "<p>a | b\nc | d</p>")
    }

    // MARK: Inline

    @Test func emphasisStrongStrikeAndCode() {
        #expect(html("**b** *i* _j_ ~~s~~ `c`")
            == "<p><strong>b</strong> <em>i</em> <em>j</em> <del>s</del> <code>c</code></p>")
    }

    @Test func markdownInsideInlineCodeIsLiteral() {
        #expect(html("`**not bold**`") == "<p><code>**not bold**</code></p>")
    }

    @Test func snakeCaseIsNotItalic() {
        #expect(html("my_var_name") == "<p>my_var_name</p>")
    }

    @Test func links() {
        #expect(html("[site](https://example.com)") == #"<p><a href="https://example.com">site</a></p>"#)
    }

    @Test func javascriptLinksAreNeutralised() {
        #expect(html("[x](javascript:alert(1))") == "<p><a href=\"#\">x</a></p>")
    }

    @Test func rawHTMLIsEscaped() {
        #expect(html("<script>alert('x')</script> & co") == "<p>&lt;script&gt;alert(&#39;x&#39;)&lt;/script&gt; &amp; co</p>")
    }

    // MARK: Images

    @Test func remoteImageKeepsURL() {
        #expect(html("![cat](https://example.com/cat.png)")
            == #"<p><img src="https://example.com/cat.png" alt="cat"></p>"#)
    }

    @Test func relativeImageIsLoadedByURLNotEmbedded() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("pic one.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: file)

        let out = html("![dot](pic%20one.png)", baseURL: dir)
        let src = try #require(AssetURL.url(for: file)).absoluteString
        #expect(out == #"<p><img src="\#(src)" alt="dot"></p>"#)
        #expect(!out.contains("base64"), "images must not be embedded in the HTML")
    }

    @Test func absoluteAndFileImagePathsAreLoadedByURLToo() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("a.png")
        try Data([0x89]).write(to: file)
        let src = try #require(AssetURL.url(for: file)).absoluteString
        #expect(html("![a](\(file.path))").contains(#"src="\#(src)""#))
        #expect(html("![a](\(file.absoluteString))").contains(#"src="\#(src)""#))
    }

    /// Notes in folders link images relative to themselves; links written
    /// relative to the notes folder keep working.
    @Test func relativeImageTriesTheNotesFolderThenTheFallback() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sub = root.appendingPathComponent("Work")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let inSub = sub.appendingPathComponent("a.png"), inRoot = root.appendingPathComponent("b.png")
        let both = (sub.appendingPathComponent("c.png"), root.appendingPathComponent("c.png"))
        for f in [inSub, inRoot, both.0, both.1] { try Data([0x89]).write(to: f) }
        let render = { (md: String) in MarkdownRenderer.html(from: md, baseURL: sub, fallbackBaseURL: root) }
        let subURL = try #require(AssetURL.url(for: inSub)).absoluteString
        let rootURL = try #require(AssetURL.url(for: inRoot)).absoluteString
        let bothURL = try #require(AssetURL.url(for: both.0)).absoluteString

        #expect(render("![a](a.png)").contains(#"src="\#(subURL)""#))
        #expect(render("![b](b.png)").contains(#"src="\#(rootURL)""#))
        #expect(render("![c](c.png)").contains(#"src="\#(bothURL)""#), "the note's folder wins")
        #expect(render("![d](d.png)") == #"<p><img src="d.png" alt="d"></p>"#)
    }

    @Test func dataImageIsKeptAsIs() {
        #expect(html("![d](data:image/png;base64,AAAA)") == #"<p><img src="data:image/png;base64,AAAA" alt="d"></p>"#)
    }

    @Test func rendersOffTheMainThread() async {
        let out = await Task.detached { MarkdownRenderer.html(from: "# Hi", baseURL: nil) }.value
        #expect(out == #"<h1 id="hi">Hi</h1>"#)
    }

    @Test func manyLinksInOneParagraphRenderInLinearTime() {
        let small = String(repeating: "[a](https://x.y) `c` ", count: 200)
        let big = String(repeating: "[a](https://x.y) `c` ", count: 1600)
        let tSmall = PerfClock.best(runs: 3) { _ = html(small) }
        let tBig = PerfClock.best(runs: 3) { _ = html(big) }
        PerfClock.report("preview, paragraph with 200 vs 1600 links: \(PerfClock.ms(tSmall)) vs \(PerfClock.ms(tBig))")
        #expect(tBig < tSmall * 20, "8× the links should cost about 8× the time, not 64×")
    }

    @Test func manyBlankLinesInsideAListRenderInLinearTime() {
        let small = "- a\n" + String(repeating: "\n", count: 2000) + "  b"
        let big = "- a\n" + String(repeating: "\n", count: 16000) + "  b"
        let tSmall = PerfClock.best(runs: 3) { _ = html(small) }
        let tBig = PerfClock.best(runs: 3) { _ = html(big) }
        #expect(tBig < tSmall * 20, "8× the blank lines should cost about 8× the time, not 64×")
    }

    @Test func missingRelativeImageKeepsPathAndAlt() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(html("![gone](nope.png)", baseURL: dir) == #"<p><img src="nope.png" alt="gone"></p>"#)
    }

    // MARK: Code blocks

    @Test func fencedCodeBlockIsEscapedHighlightedAndLabelled() {
        let out = html("```swift\nlet x = \"<a>\"\n```")
        #expect(out.hasPrefix(#"<figure class="code"><figcaption>swift</figcaption><pre><code class="language-swift">"#))
        #expect(out.contains(#"<span class="tok-keyword">let</span>"#))
        #expect(out.contains(#"<span class="tok-string">&quot;&lt;a&gt;&quot;</span>"#))
        #expect(out.hasSuffix("</code></pre></figure>"))
    }

    @Test func consecutiveCodeBlocksEachKeepTheirLanguage() {
        let out = html("```swift\nfunc a() {}\n```\n\n```python\ndef b(): pass\n```")
        #expect(out.contains("<figcaption>swift</figcaption>"))
        #expect(out.contains("<figcaption>python</figcaption>"))
        #expect(out.contains(#"<span class="tok-keyword">def</span>"#))
    }

    @Test func fencedCodeWithoutLanguageIsPlain() {
        #expect(html("```\n**x**\n```") == "<figure class=\"code\"><pre><code>**x**</code></pre></figure>")
    }

    @Test func unterminatedFenceRunsToEnd() {
        #expect(html("```\na\nb") == "<figure class=\"code\"><pre><code>a\nb</code></pre></figure>")
    }

    @Test func headingInsideCodeBlockIsNotAHeading() {
        #expect(!html("```\n# no\n```").contains("<h1"))
    }

    // MARK: Document

    @Test func documentWrapsBodyWithStyles() {
        let doc = MarkdownRenderer.document(bodyHTML: "<p>x</p>")
        #expect(doc.hasPrefix("<!DOCTYPE html>"))
        #expect(doc.contains("<style>"))
        #expect(doc.contains(#"<body><article id="content"><p>x</p></article>"#))
    }

    @Test func documentHasPrintStyles() {
        #expect(MarkdownRenderer.document(bodyHTML: "").contains("@media print"))
    }
}
