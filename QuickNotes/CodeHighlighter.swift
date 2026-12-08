import Foundation

/// Regex-based syntax highlighter for fenced code blocks. Not a parser: it
/// finds comments, strings, numbers, keywords, etc. well enough to colour
/// note-sized snippets. Shared by the editor and the rendered preview.
nonisolated enum CodeHighlighter {
    enum Kind: String {
        case comment, string, number, keyword, type, function, variable, property
        case tag, attribute, meta, inserted, deleted
    }

    struct Token: Equatable {
        let kind: Kind
        let range: NSRange // UTF-16, usable with NSString / NSTextView
    }

    static func isSupported(_ language: String) -> Bool {
        canonicalName(language).map { grammars[$0] != nil } ?? false
    }

    /// Resolves aliases ("js", "sh", "c++") to the grammar's name.
    static func canonicalName(_ language: String) -> String? {
        let key = language.trimmingCharacters(in: .whitespaces).lowercased()
        guard !key.isEmpty else { return nil }
        return aliases[key] ?? key
    }

    /// Non-overlapping tokens in source order. Unknown language → none.
    static func tokens(in code: String, language: String) -> [Token] {
        guard !code.isEmpty, let name = canonicalName(language), let grammar = grammars[name] else { return [] }
        let range = NSRange(location: 0, length: (code as NSString).length)
        return grammar.regex.matches(in: code, range: range).compactMap { m in
            for (i, kind) in grammar.kinds.enumerated() {
                let r = m.range(at: i + 1)
                if r.location != NSNotFound, r.length > 0 { return Token(kind: kind, range: r) }
            }
            return nil
        }
    }

    /// HTML-escaped code with tokens wrapped in `<span class="tok-KIND">`.
    static func html(for code: String, language: String) -> String {
        let ns = code as NSString
        var out = ""
        var cursor = 0
        for t in tokens(in: code, language: language) {
            out += HTML.escape(ns.substring(with: NSRange(location: cursor, length: t.range.location - cursor)))
            out += "<span class=\"tok-\(t.kind.rawValue)\">\(HTML.escape(ns.substring(with: t.range)))</span>"
            cursor = NSMaxRange(t.range)
        }
        return out + HTML.escape(ns.substring(from: cursor))
    }

    // MARK: - Grammars

    /// One alternation regex; capture group i+1 ↔ kinds[i]. Leftmost match
    /// wins, so a "//" inside a string stays part of the string.
    private struct Grammar {
        let regex: NSRegularExpression
        let kinds: [Kind]

        init(_ rules: [(Kind, String)], caseInsensitive: Bool = false) {
            kinds = rules.map(\.0)
            let pattern = rules.map { "(\($0.1))" }.joined(separator: "|")
            var options: NSRegularExpression.Options = [.anchorsMatchLines]
            if caseInsensitive { options.insert(.caseInsensitive) }
            regex = try! NSRegularExpression(pattern: pattern, options: options)
        }
    }

    private static func words(_ list: String) -> String {
        "\\b(?:" + list.split(separator: " ").joined(separator: "|") + ")\\b"
    }

    private static let number = "\\b(?:0[xX][0-9a-fA-F_]+|0[bB][01_]+|\\d[\\d_]*(?:\\.\\d+)?(?:[eE][+-]?\\d+)?)\\b"
    private static let dq = "\"(?:\\\\.|[^\"\\\\\\n])*\""
    private static let sq = "'(?:\\\\.|[^'\\\\\\n])*'"
    private static let backtick = "`(?:\\\\.|[^`\\\\])*`"
    private static let slashComment = "//.*$"
    private static let blockComment = "/\\*[\\s\\S]*?(?:\\*/|\\z)"
    private static let hashComment = "#.*$"
    private static let typeName = "\\b[A-Z][A-Za-z0-9_]*\\b"
    private static let call = "\\b[a-zA-Z_][a-zA-Z0-9_]*(?=\\s*\\()"

    /// The usual shape for C-family / scripting languages.
    private static func cLike(
        _ keywords: String,
        comments: [String] = [slashComment, blockComment],
        strings: [String] = [dq, sq],
        extra: [(Kind, String)] = []
    ) -> Grammar {
        Grammar(comments.map { (.comment, $0) } + strings.map { (.string, $0) } + extra + [
            (.number, number),
            (.keyword, words(keywords)),
            (.type, typeName),
            (.function, call),
        ])
    }

    private static let aliases: [String: String] = [
        "js": "javascript", "jsx": "javascript", "mjs": "javascript", "ts": "typescript", "tsx": "typescript",
        "sh": "bash", "zsh": "bash", "shell": "bash", "console": "bash",
        "py": "python", "rb": "ruby", "rs": "rust", "golang": "go", "kt": "kotlin",
        "yml": "yaml", "c++": "cpp", "cc": "cpp", "h": "c", "objc": "objectivec", "objective-c": "objectivec",
        "xml": "html", "svg": "html", "patch": "diff", "jsonc": "json",
    ]

    private static let grammars: [String: Grammar] = {
        let js = "break case catch class const continue debugger default delete do else export extends finally for from function if import in instanceof let new of return static super switch this throw try typeof var void while with yield async await true false null undefined"
        let cKw = "auto break case char const continue default do double else enum extern float for goto if inline int long register return short signed sizeof static struct switch typedef union unsigned void volatile while bool true false NULL"
        return [
            "swift": cLike("actor any as associatedtype async await break case catch class continue default defer deinit do else enum extension fallthrough false fileprivate final for func guard if import in init inout internal is let mutating nil nonisolated open operator override private protocol public repeat rethrows return self Self some static struct subscript super switch throw throws true try typealias var weak where while",
                           strings: ["\"\"\"[\\s\\S]*?(?:\"\"\"|\\z)", dq],
                           extra: [(.meta, "@[A-Za-z_]+|#[A-Za-z_]+")]),
            "javascript": cLike(js, strings: [dq, sq, backtick]),
            "typescript": cLike(js + " interface type enum implements namespace declare abstract readonly private protected public keyof as is any unknown never string number boolean",
                                strings: [dq, sq, backtick]),
            "python": cLike("and as assert async await break class continue def del elif else except finally for from global if import in is lambda nonlocal not or pass raise return try while with yield None True False self",
                            comments: [hashComment],
                            strings: ["\"\"\"[\\s\\S]*?(?:\"\"\"|\\z)", "'''[\\s\\S]*?(?:'''|\\z)", dq, sq],
                            extra: [(.meta, "^[ \\t]*@[A-Za-z_][\\w.]*")]),
            "ruby": cLike("alias and begin break case class def defined do else elsif end ensure false for if in module next nil not or redo rescue retry return self super then true undef unless until when while yield require attr_accessor",
                          comments: [hashComment], extra: [(.variable, "@{1,2}\\w+|:\\w+")]),
            "go": cLike("break case chan const continue default defer else fallthrough for func go goto if import interface map package range return select struct switch type var true false nil iota string int int64 float64 bool error byte rune",
                        strings: [dq, backtick, sq]),
            "rust": cLike("as async await break const continue crate dyn else enum extern false fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait true type unsafe use where while Some None Ok Err",
                          extra: [(.meta, "#!?\\[[^\\]\\n]*\\]|\\b\\w+!")]),
            "java": cLike("abstract assert boolean break byte case catch char class const continue default do double else enum extends final finally float for if implements import instanceof int interface long native new null package private protected public return short static super switch synchronized this throw throws transient try void volatile while true false var record",
                          extra: [(.meta, "@\\w+")]),
            "kotlin": cLike("as break class continue do else false for fun if in interface is null object package return super this throw true try typealias val var when while by companion data enum import open override private public internal sealed suspend",
                            extra: [(.meta, "@\\w+")]),
            "c": cLike(cKw, extra: [(.meta, "^[ \\t]*#[ \\t]*\\w+.*$")]),
            "cpp": cLike(cKw + " class namespace template typename public private protected virtual override new delete this using nullptr constexpr auto try catch throw",
                         extra: [(.meta, "^[ \\t]*#[ \\t]*\\w+.*$")]),
            "objectivec": cLike(cKw + " self super nil YES NO id instancetype",
                                strings: ["@?" + dq, sq],
                                extra: [(.meta, "^[ \\t]*#[ \\t]*\\w+.*$|@\\w+")]),
            "bash": Grammar([
                (.comment, "(?<![\\w$])#.*$"),
                (.string, "\"(?:\\\\.|[^\"\\\\])*\"|'[^']*'"),
                (.variable, "\\$\\{[^}\\n]*\\}|\\$[A-Za-z_][A-Za-z0-9_]*|\\$[0-9@#?*$!-]"),
                (.number, number),
                (.keyword, words("if then else elif fi for while until do done case esac in function return break continue local export readonly declare unset shift source alias echo printf read cd exit set test true false sudo")),
            ]),
            "sql": Grammar([
                (.comment, "--.*$|" + blockComment),
                (.string, sq + "|" + dq),
                (.number, number),
                (.keyword, words("select from where and or not insert into values update set delete create table drop alter add column index primary key foreign references join left right inner outer full on group by order asc desc having limit offset as distinct union all null is in like between case when then else end exists default unique view returning with")),
                (.type, words("int integer bigint smallint text varchar char boolean bool date timestamp real float double numeric decimal blob serial uuid json jsonb")),
                (.function, call),
            ], caseInsensitive: true),
            "json": Grammar([
                (.property, dq + "(?=\\s*:)"),
                (.string, dq),
                (.number, "-?" + number),
                (.keyword, words("true false null")),
                (.comment, slashComment + "|" + blockComment),
            ]),
            "yaml": Grammar([
                (.comment, "(?<!\\S)#.*$"),
                (.property, "^[ \\t]*(?:-[ \\t]+)?[A-Za-z0-9_.-]+(?=[ \\t]*:(?:[ \\t]|$))"),
                (.string, dq + "|" + sq),
                (.number, number),
                (.keyword, words("true false null yes no on off")),
                (.meta, "^---$|^\\.\\.\\.$|[&*][A-Za-z0-9_-]+"),
            ]),
            "html": Grammar([
                (.comment, "<!--[\\s\\S]*?(?:-->|\\z)"),
                (.meta, "<![A-Za-z][^>]*>"),
                (.tag, "(?<=</?)[A-Za-z][A-Za-z0-9:-]*"),
                (.attribute, "(?<=\\s)[A-Za-z_:][A-Za-z0-9_:.-]*(?=\\s*=)"),
                (.string, dq + "|" + sq),
            ]),
            "css": Grammar([
                (.comment, blockComment),
                (.string, dq + "|" + sq),
                (.property, "[a-zA-Z-]+(?=\\s*:[^{;]*[;}])"),
                (.number, "#[0-9a-fA-F]{3,8}\\b|-?\\d*\\.?\\d+(?:px|em|rem|%|vh|vw|s|ms|deg|fr)?\\b"),
                (.meta, "@[a-zA-Z-]+|![a-z]+"),
                (.tag, "[.#]?[A-Za-z_][\\w-]*(?=[^{}]*\\{)"),
            ]),
            "diff": Grammar([
                (.meta, "^(?:@@.*|diff .*|index .*|\\+\\+\\+ .*|--- .*)$"),
                (.inserted, "^\\+.*$"),
                (.deleted, "^-.*$"),
            ]),
        ]
    }()
}

nonisolated enum HTML {
    static func escape(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.utf8.count)
        for c in s {
            switch c {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&#39;"
            default: out.append(c)
            }
        }
        return out
    }
}
