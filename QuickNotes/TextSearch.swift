import Foundation

/// Plain-text (not regex) search used by the find bar.
enum TextSearch {
    static func matches(of query: String, in text: String, matchCase: Bool) -> [NSRange] {
        guard !query.isEmpty else { return [] }
        let ns = text as NSString
        let options: NSString.CompareOptions = matchCase ? [.literal] : [.literal, .caseInsensitive]
        var result: [NSRange] = []
        var start = 0
        while start < ns.length {
            let r = ns.range(of: query, options: options, range: NSRange(location: start, length: ns.length - start))
            guard r.location != NSNotFound else { break }
            result.append(r)
            start = NSMaxRange(r)
        }
        return result
    }

    /// The first match starting at or after `location`, wrapping to the first.
    static func index(of matches: [NSRange], from location: Int) -> Int? {
        guard !matches.isEmpty else { return nil }
        return matches.firstIndex { $0.location >= location } ?? 0
    }

    static func replacingAll(_ query: String, with replacement: String, in text: String,
                             matchCase: Bool) -> (text: String, count: Int) {
        let found = matches(of: query, in: text, matchCase: matchCase)
        let result = NSMutableString(string: text)
        for r in found.reversed() { result.replaceCharacters(in: r, with: replacement) }
        return (result as String, found.count)
    }
}
