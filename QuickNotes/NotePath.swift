import AppKit

/// "Show Full Path" / "Copy Full Path" for a note.
enum NotePath {
    static func copy(_ url: URL, to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        pasteboard.setString(url.path, forType: .string)
    }

    /// Opens a Finder window with `url` selected.
    static func showInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
