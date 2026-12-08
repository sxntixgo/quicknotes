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
    /// Folder that relative image paths are resolved against.
    let baseURL: URL?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView(frame: .zero, configuration: .renderedNote())
        webView.setAccessibilityIdentifier("markdownPreview")
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground") // no white flash in dark mode
        webView.loadHTMLString(MarkdownRenderer.document(bodyHTML: ""), baseURL: nil)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.update(markdown: markdown, baseURL: baseURL, in: webView)
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        coordinator.cancel()
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        /// How long typing must pause before the preview catches up.
        static let typingPause: Duration = .milliseconds(150)

        private var isLoaded = false
        private var source: (markdown: String, baseURL: URL?)?
        private var renderTask: Task<Void, Never>?
        /// Hash of the HTML on screen (not the HTML itself, which can be big).
        private var shownHash: Int?
        private var pendingBody: String?

        /// Renders `markdown` in the background; right away the first time,
        /// otherwise once typing pauses. A newer update cancels an older one.
        func update(markdown: String, baseURL: URL?, in webView: WKWebView) {
            if let source, source.markdown == markdown, source.baseURL == baseURL { return }
            let isFirst = source == nil
            source = (markdown, baseURL)
            renderTask?.cancel()
            renderTask = Task { [weak self, weak webView] in
                if !isFirst {
                    try? await Task.sleep(for: Self.typingPause)
                    guard !Task.isCancelled else { return }
                }
                let body = await Task.detached(priority: .userInitiated) {
                    MarkdownRenderer.html(from: markdown, baseURL: baseURL)
                }.value
                guard !Task.isCancelled, let self, let webView else { return }
                self.show(body, in: webView)
            }
        }

        func cancel() { renderTask?.cancel() }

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
