import Foundation
import Testing
@testable import QuickNotes

@MainActor
struct CodeHighlighterTests {
    /// Tokens as (kind, text) pairs for readable assertions.
    private func tokens(_ code: String, _ lang: String) -> [(CodeHighlighter.Kind, String)] {
        let ns = code as NSString
        return CodeHighlighter.tokens(in: code, language: lang).map { ($0.kind, ns.substring(with: $0.range)) }
    }

    private func has(_ toks: [(CodeHighlighter.Kind, String)], _ kind: CodeHighlighter.Kind, _ text: String) -> Bool {
        toks.contains { $0.0 == kind && $0.1 == text }
    }

    @Test func unknownLanguageHasNoTokens() {
        #expect(CodeHighlighter.tokens(in: "let x = 1", language: "klingon").isEmpty)
        #expect(CodeHighlighter.tokens(in: "let x = 1", language: "").isEmpty)
    }

    @Test(arguments: ["swift", "Swift", "SWIFT"])
    func languageNameIsCaseInsensitive(_ lang: String) {
        #expect(CodeHighlighter.isSupported(lang))
    }

    @Test(arguments: [("js", "javascript"), ("ts", "typescript"), ("sh", "bash"), ("zsh", "bash"),
                      ("py", "python"), ("yml", "yaml"), ("c++", "cpp"), ("rs", "rust")])
    func aliasesResolve(_ alias: String, _ canonical: String) {
        #expect(CodeHighlighter.canonicalName(alias) == canonical)
    }

    @Test func swiftKeywordsStringsNumbersCommentsTypes() {
        let t = tokens("let n: Int = 42 // answer\nfunc f() { return \"hi\" }", "swift")
        #expect(has(t, .keyword, "let"))
        #expect(has(t, .keyword, "func"))
        #expect(has(t, .keyword, "return"))
        #expect(has(t, .type, "Int"))
        #expect(has(t, .number, "42"))
        #expect(has(t, .comment, "// answer"))
        #expect(has(t, .string, "\"hi\""))
        #expect(has(t, .function, "f"))
    }

    @Test func commentMarkerInsideStringIsString() {
        let t = tokens("print(\"// not a comment\")", "python")
        #expect(has(t, .string, "\"// not a comment\""))
        #expect(!t.contains { $0.0 == .comment })
    }

    @Test func pythonHashCommentsAndTripleQuotes() {
        let t = tokens("def f():\n    \"\"\"doc\nmore\"\"\"\n    # note\n    return None", "python")
        #expect(has(t, .keyword, "def"))
        #expect(has(t, .string, "\"\"\"doc\nmore\"\"\""))
        #expect(has(t, .comment, "# note"))
        #expect(has(t, .keyword, "None"))
    }

    @Test func blockCommentsSpanLines() {
        let t = tokens("/* a\nb */ int x;", "c")
        #expect(has(t, .comment, "/* a\nb */"))
        #expect(has(t, .keyword, "int"))
    }

    @Test func bashVariablesAndComments() {
        let t = tokens("echo \"$HOME\" ${USER} # hi", "sh")
        #expect(has(t, .keyword, "echo"))
        #expect(has(t, .variable, "${USER}"))
        #expect(has(t, .comment, "# hi"))
    }

    @Test func sqlKeywordsAreCaseInsensitive() {
        let t = tokens("select * FROM users -- all", "sql")
        #expect(has(t, .keyword, "select"))
        #expect(has(t, .keyword, "FROM"))
        #expect(has(t, .comment, "-- all"))
    }

    @Test func jsonKeysValuesAndLiterals() {
        let t = tokens(#"{"name": "QuickNotes", "n": 1.5, "ok": true, "x": null}"#, "json")
        #expect(has(t, .property, "\"name\""))
        #expect(has(t, .string, "\"QuickNotes\""))
        #expect(has(t, .number, "1.5"))
        #expect(has(t, .keyword, "true"))
        #expect(has(t, .keyword, "null"))
    }

    @Test func yamlKeysAndComments() {
        let t = tokens("name: notes # c\nlist:\n  - true", "yaml")
        #expect(has(t, .property, "name"))
        #expect(has(t, .property, "list"))
        #expect(has(t, .comment, "# c"))
        #expect(has(t, .keyword, "true"))
    }

    @Test func htmlTagsAttributesAndComments() {
        let t = tokens("<!-- c --><a href=\"x\">t</a>", "html")
        #expect(has(t, .comment, "<!-- c -->"))
        #expect(has(t, .tag, "a"))
        #expect(has(t, .attribute, "href"))
        #expect(has(t, .string, "\"x\""))
    }

    @Test func diffLines() {
        let t = tokens("@@ -1 +1 @@\n-old\n+new\n same", "diff")
        #expect(has(t, .meta, "@@ -1 +1 @@"))
        #expect(has(t, .deleted, "-old"))
        #expect(has(t, .inserted, "+new"))
        #expect(t.count == 3)
    }

    @Test func tokensDoNotOverlapAndAreOrdered() {
        let code = "let s = \"a // b\" /* c */ + 1"
        let toks = CodeHighlighter.tokens(in: code, language: "swift")
        for (a, b) in zip(toks, toks.dropFirst()) {
            #expect(NSMaxRange(a.range) <= b.range.location)
        }
    }

    @Test func htmlOutputEscapesAndWrapsTokens() {
        let out = CodeHighlighter.html(for: "if a < b { }", language: "swift")
        #expect(out == #"<span class="tok-keyword">if</span> a &lt; b { }"#)
    }

    @Test func htmlOutputForUnknownLanguageIsJustEscaped() {
        #expect(CodeHighlighter.html(for: "<b>&", language: "nope") == "&lt;b&gt;&amp;")
    }

    @Test func emptyCode() {
        #expect(CodeHighlighter.tokens(in: "", language: "swift").isEmpty)
        #expect(CodeHighlighter.html(for: "", language: "swift") == "")
    }
}
