import AppKit

/// "Show Full Path" / "Copy Full Path" for a note.
enum NotePath {
    static func copy(_ url: URL, to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        pasteboard.setString(url.path, forType: .string)
    }
}
