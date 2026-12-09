import AppKit
import WebKit

/// Prints a note as rendered Markdown (like the preview, always light).
@MainActor
final class NotePrinter: NSObject, WKNavigationDelegate {
    /// Keeps each print job's web view alive until its print panel closes.
    private static var active: Set<NotePrinter> = []

    private let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 700, height: 900),
                                    configuration: .renderedNote())
    private let title: String
    private weak var window: NSWindow?

    static func print(markdown: String, title: String, baseURL: URL?, fallbackBaseURL: URL?, from window: NSWindow?) {
        let printer = NotePrinter(title: title, window: window)
        active.insert(printer)
        let body = MarkdownRenderer.html(from: markdown, baseURL: baseURL, fallbackBaseURL: fallbackBaseURL)
        printer.webView.loadHTMLString(MarkdownRenderer.document(bodyHTML: body), baseURL: nil)
    }

    /// Prints the note open in the main window (File → Print, toolbar button).
    static func printOpenNote() {
        let store = NoteStore.shared
        guard store.selectedNoteID != nil else { return }
        print(markdown: store.text, title: store.selectedNote?.title ?? "Note",
              baseURL: store.selectedNoteID?.deletingLastPathComponent(),
              fallbackBaseURL: store.folderURL,
              from: NSApp.keyWindow ?? NSApp.mainWindow)
    }

    private init(title: String, window: NSWindow?) {
        self.title = title
        self.window = window
        super.init()
        webView.appearance = NSAppearance(named: .aqua) // dark text on white paper
        webView.navigationDelegate = self
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isVerticallyCentered = false
        let operation = webView.printOperation(with: info)
        operation.jobTitle = title
        operation.view?.frame = webView.bounds
        if let window {
            operation.runModal(for: window, delegate: self,
                               didRun: #selector(printOperationDidRun(_:success:contextInfo:)), contextInfo: nil)
        } else {
            operation.run()
            Self.active.remove(self)
        }
    }

    @objc private func printOperationDidRun(_ operation: NSPrintOperation, success: Bool,
                                            contextInfo: UnsafeMutableRawPointer?) {
        Self.active.remove(self)
    }
}
