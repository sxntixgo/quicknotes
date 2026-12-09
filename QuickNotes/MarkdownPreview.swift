import SwiftUI
import WebKit

enum ViewMode: String, CaseIterable, Identifiable {
    case edit, split, preview
    var id: String { rawValue }
    static let storageKey = "viewMode"

    var title: String {
        switch self {
        case .edit: "Editor Only"
        case .split: "Editor and Preview"
        case .preview: "Preview Only"
        }
    }

    var symbol: String {
        switch self {
        case .edit: "doc.plaintext"
        case .split: "rectangle.split.2x1"
        case .preview: "eye"
        }
    }

    var shortcut: AppShortcut {
        switch self {
        case .edit: .editorOnly
        case .split: .editorAndPreview
        case .preview: .previewOnly
        }
    }
}

/// Rendered, read-only view of a note: tables, images, highlighted code.
/// While you type, it re-renders once typing pauses, off the main thread.
struct MarkdownPreview: NSViewRepresentable {
    let markdown: String
    /// Folder that relative image paths are resolved against first.
    let baseURL: URL?
    /// Tried next (the notes folder).
    var fallbackBaseURL: URL? = nil
    /// Fonts and colours (Settings → Styles).
    var style: NoteStyle = NoteStyle.builtIns[0]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView(frame: .zero, configuration: .renderedNote())
        webView.setAccessibilityIdentifier("markdownPreview")
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground") // no white flash in dark mode
        webView.loadHTMLString(MarkdownRenderer.document(bodyHTML: "", style: style), baseURL: nil)
        context.coordinator.shownStyle = style
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.update(markdown: markdown, baseURLs: [baseURL, fallbackBaseURL], in: webView)
        context.coordinator.update(style: style, in: webView)
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.cancel()
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        /// How long typing must pause before the preview catches up.
        static let typingPause: Duration = .milliseconds(150)

        private var isLoaded = false
        private var source: (markdown: String, baseURLs: [URL?])?
        private var renderTask: Task<Void, Never>?
        /// Hash of the HTML on screen (not the HTML itself, which can be big).
        private var shownHash: Int?
        private var pendingBody: String?

        /// Renders `markdown` in the background; right away the first time,
        /// otherwise once typing pauses. A newer update cancels an older one.
        func update(markdown: String, baseURLs: [URL?], in webView: WKWebView) {
            if let source, source.markdown == markdown, source.baseURLs == baseURLs { return }
            let isFirst = source == nil
            source = (markdown, baseURLs)
            renderTask?.cancel()
            renderTask = Task { [weak self, weak webView] in
                if !isFirst {
                    try? await Task.sleep(for: Self.typingPause)
                    guard !Task.isCancelled else { return }
                }
                let body = await Task.detached(priority: .userInitiated) {
                    MarkdownRenderer.html(from: markdown, baseURL: baseURLs[0], fallbackBaseURL: baseURLs[1])
                }.value
                guard !Task.isCancelled, let self, let webView else { return }
                self.show(body, in: webView)
            }
        }

        func cancel() { renderTask?.cancel() }

        var shownStyle: NoteStyle?
        private var pendingStyle = false

        /// Swaps the style sheet in place when the style changes.
        func update(style: NoteStyle, in webView: WKWebView) {
            guard style != shownStyle else { return }
            shownStyle = style
            guard isLoaded else { pendingStyle = true; return }
            applyStyle(in: webView)
        }

        private func applyStyle(in webView: WKWebView) {
            guard let css = shownStyle?.previewCSS,
                  let data = try? JSONSerialization.data(withJSONObject: css, options: .fragmentsAllowed),
                  let literal = String(data: data, encoding: .utf8) else { return }
            webView.evaluateJavaScript("document.getElementById('note-style').textContent = \(literal);")
        }

        /// Swaps the article's contents in place, so scroll position survives typing.
        private func show(_ body: String, in webView: WKWebView) {
            guard isLoaded else { pendingBody = body; return }
            let hash = body.hashValue
            guard hash != shownHash,
                  let data = try? JSONSerialization.data(withJSONObject: body, options: .fragmentsAllowed),
                  let literal = String(data: data, encoding: .utf8) else { return }
            shownHash = hash
            webView.evaluateJavaScript("document.getElementById('content').innerHTML = \(literal);")
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoaded = true
            if pendingStyle {
                pendingStyle = false
                applyStyle(in: webView)
            }
            if let pending = pendingBody {
                pendingBody = nil
                show(pending, in: webView)
            }
        }

        /// Links open in the default browser/mail app, never inside the preview.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated, let url = action.request.url {
                if url.fragment != nil, url.scheme == "about" {
                    decisionHandler(.allow) // in-page #anchor
                } else {
                    NSWorkspace.shared.open(url)
                    decisionHandler(.cancel)
                }
                return
            }
            decisionHandler(.allow)
        }
    }
}
