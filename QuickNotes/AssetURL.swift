import Foundation
import WebKit

/// Preview images load through `qn-asset://local/<file path>` instead of
/// being embedded as base64 in the HTML, so the HTML stays small, each file
/// is read only when WebKit needs it, and WebKit keeps the decoded image.
/// Only image files are served.
nonisolated enum AssetURL {
    static let scheme = "qn-asset"
    private static let host = "local"

    private static let mimeTypes: [String: String] = [
        "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif",
        "webp": "image/webp", "svg": "image/svg+xml", "heic": "image/heic",
        "tif": "image/tiff", "tiff": "image/tiff", "bmp": "image/bmp",
    ]

    static func mimeType(for file: URL) -> String? { mimeTypes[file.pathExtension.lowercased()] }

    /// The URL the preview uses for an image file; nil if it isn't an image.
    static func url(for file: URL) -> URL? {
        guard file.isFileURL, mimeType(for: file) != nil else { return nil }
        var c = URLComponents()
        c.scheme = scheme
        c.host = host
        c.path = file.standardizedFileURL.path
        return c.url
    }

    /// The image file a preview URL points at; nil for anything else.
    static func file(for url: URL) -> URL? {
        guard url.scheme == scheme, url.host == host,
              let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.path, path.hasPrefix("/")
        else { return nil }
        let file = URL(fileURLWithPath: path)
        return mimeType(for: file) == nil ? nil : file
    }
}

/// Serves `qn-asset://` image requests from disk for the preview and printing.
final class AssetSchemeHandler: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url, let file = AssetURL.file(for: url),
              let mime = AssetURL.mimeType(for: file),
              let data = try? Data(contentsOf: file, options: .mappedIfSafe)
        else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        task.didReceive(URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: nil))
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}

extension WKWebViewConfiguration {
    /// Configuration for web views showing rendered notes.
    static func renderedNote() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(AssetSchemeHandler(), forURLScheme: AssetURL.scheme)
        return config
    }
}
