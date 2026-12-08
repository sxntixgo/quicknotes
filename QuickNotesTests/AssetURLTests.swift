import Foundation
import Testing
@testable import QuickNotes

/// Preview images are served by URL (qn-asset://) instead of embedded.
struct AssetURLTests {
    @Test(arguments: ["/tmp/pic.png", "/Users/me/My Notes/ñandú photo.JPG", "/a/b#c?.gif"])
    func urlRoundTripsToTheFile(_ path: String) throws {
        let file = URL(fileURLWithPath: path)
        let url = try #require(AssetURL.url(for: file))
        #expect(url.scheme == AssetURL.scheme)
        #expect(AssetURL.file(for: url)?.path == file.path)
    }

    @Test func onlyImagesAreServed() {
        #expect(AssetURL.url(for: URL(fileURLWithPath: "/etc/passwd")) == nil)
        #expect(AssetURL.url(for: URL(fileURLWithPath: "/notes/secret.md")) == nil)
        #expect(AssetURL.file(for: URL(string: "qn-asset://local/etc/passwd")!) == nil)
    }

    @Test func otherSchemesAreRejected() {
        #expect(AssetURL.file(for: URL(string: "https://local/a.png")!) == nil)
    }

    @Test(arguments: [("png", "image/png"), ("JPG", "image/jpeg"), ("svg", "image/svg+xml"), ("webp", "image/webp")])
    func mimeTypes(_ ext: String, _ mime: String) {
        #expect(AssetURL.mimeType(for: URL(fileURLWithPath: "/a.\(ext)")) == mime)
    }
}
