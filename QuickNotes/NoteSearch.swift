import Foundation

/// Searches every note's file name and contents. Literal text, ignoring
/// case and accents. Runs off the main thread.
nonisolated enum NoteSearch {
    static let snippetsPerNote = 3
    /// Longest snippet shown, in characters (plus "…" at either end).
    static let snippetLength = 120

    struct Source: Sendable {
        let id: URL
        let title: String
        /// The sidebar folder the note is in; nil at the top level.
        let folder: String?
        let text: String
    }

    struct Snippet: Hashable, Sendable {
        /// The line around the match, trimmed.
        let line: String
        /// The match in the whole note, for the editor to select.
        let range: NSRange
    }

    struct Result: Identifiable, Hashable, Sendable {
        var id: URL
        let title: String
        let folder: String?
        let titleMatches: Bool
        let matchCount: Int
        let snippets: [Snippet]
    }

    private static let options: NSString.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    /// Notes whose name or text contains `query`: name matches first, then
    /// the notes with the most matches.
    static func search(_ query: String, in sources: [Source]) -> [Result] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let results = sources.compactMap { source -> Result? in
            let titleMatches = source.title.range(of: query, options: options) != nil
            let (count, snippets) = matches(of: query, in: source.text as NSString)
            guard titleMatches || count > 0 else { return nil }
            return Result(id: source.id, title: source.title, folder: source.folder,
                          titleMatches: titleMatches, matchCount: count, snippets: snippets)
        }
        return results.enumerated().sorted { a, b in
            if a.element.titleMatches != b.element.titleMatches { return a.element.titleMatches }
            if a.element.matchCount != b.element.matchCount { return a.element.matchCount > b.element.matchCount }
            return a.offset < b.offset
        }.map(\.element)
    }

    private static func matches(of query: String, in text: NSString) -> (Int, [Snippet]) {
        var count = 0
        var snippets: [Snippet] = []
        var searchRange = NSRange(location: 0, length: text.length)
        while true {
            let found = text.range(of: query, options: options, range: searchRange)
            guard found.location != NSNotFound, found.length > 0 else { break }
            count += 1
            if snippets.count < snippetsPerNote {
                snippets.append(Snippet(line: snippet(around: found, in: text), range: found))
            }
            let next = NSMaxRange(found)
            searchRange = NSRange(location: next, length: text.length - next)
        }
        return (count, snippets)
    }

    private static func snippet(around match: NSRange, in text: NSString) -> String {
        let lineRange = text.lineRange(for: match)
        let line = text.substring(with: lineRange) as NSString
        let matchLocation = match.location - lineRange.location
        let full = (line as String).trimmingCharacters(in: .whitespacesAndNewlines)
        guard (full as NSString).length > snippetLength else { return full }

        // Keep the match roughly in the first third of the snippet.
        let start = max(0, min(matchLocation - snippetLength / 3, line.length - snippetLength))
        let window = NSRange(location: start, length: min(snippetLength, line.length - start))
        let safe = line.rangeOfComposedCharacterSequences(for: window)
        var s = line.substring(with: safe).trimmingCharacters(in: .whitespacesAndNewlines)
        if safe.location > 0 { s = "…" + s }
        if NSMaxRange(safe) < line.length, !line.substring(from: NSMaxRange(safe)).allSatisfy(\.isWhitespace) { s += "…" }
        return s
    }

    /// Search sources for `notes`, read from disk; the open note uses its
    /// unsaved text. `folders` maps a note to its sidebar folder's name.
    static func sources(for notes: [Note], folders: [URL: String], openNote: URL?, openText: String) -> [Source] {
        notes.map { note in
            let text = note.id == openNote
                ? openText
                : (try? String(contentsOf: note.id, encoding: .utf8)) ?? ""
            return Source(id: note.id, title: note.title, folder: folders[note.id], text: text)
        }
    }
}
