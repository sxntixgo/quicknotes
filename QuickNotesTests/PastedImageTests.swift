import AppKit
import Testing
@testable import QuickNotes

/// Pasting an image saves it next to the note and inserts a Markdown link.
@MainActor
struct PastedImageTests {
    private let dir: URL
    private let note: URL
    private let pasteboard: NSPasteboard
    /// 2026-12-08 14:03:05 local time.
    private let date: Date

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        note = dir.appendingPathComponent("Note.md")
        try Data().write(to: note)
        pasteboard = NSPasteboard(name: .init("qn-test-\(UUID().uuidString)"))
        pasteboard.clearContents()
        date = try #require(DateComponents(calendar: .current, year: 2026, month: 12, day: 8,
                                           hour: 14, minute: 3, second: 5).date)
    }

    private static let png = Data(base64Encoded:
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==")!

    private func paste() -> String? { PastedImage.markdown(from: pasteboard, besideNote: note, date: date) }

    private func files() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0 != "Note.md" }.sorted()
    }

    @Test func pngDataIsSavedBesideTheNoteAndLinked() throws {
        pasteboard.setData(Self.png, forType: .png)
        #expect(paste() == "![image](pasted-image-20261208-140305.png)")
        #expect(files() == ["pasted-image-20261208-140305.png"])
        #expect(try Data(contentsOf: dir.appendingPathComponent(files()[0])) == Self.png)
    }

    @Test func tiffDataIsConvertedToPNG() throws {
        let tiff = try #require(NSImage(data: Self.png)?.tiffRepresentation)
        pasteboard.setData(tiff, forType: .tiff)
        #expect(paste() == "![image](pasted-image-20261208-140305.png)")
        let saved = try Data(contentsOf: dir.appendingPathComponent("pasted-image-20261208-140305.png"))
        #expect(saved.starts(with: [0x89, 0x50, 0x4E, 0x47]), "not a PNG file")
    }

    @Test func jpegDataKeepsItsFormat() throws {
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00])
        pasteboard.setData(jpeg, forType: NSPasteboard.PasteboardType("public.jpeg"))
        #expect(paste() == "![image](pasted-image-20261208-140305.jpg)")
        #expect(try Data(contentsOf: dir.appendingPathComponent("pasted-image-20261208-140305.jpg")) == jpeg)
    }

    @Test func secondPasteInTheSameSecondGetsItsOwnFile() {
        pasteboard.setData(Self.png, forType: .png)
        #expect(paste() == "![image](pasted-image-20261208-140305.png)")
        #expect(paste() == "![image](pasted-image-20261208-140305-2.png)")
        #expect(files().count == 2)
    }

    @Test func noteInAFolderGetsTheImageInThatFolder() throws {
        let sub = dir.appendingPathComponent("Work")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        let inner = sub.appendingPathComponent("Plan.md")
        pasteboard.setData(Self.png, forType: .png)
        #expect(PastedImage.markdown(from: pasteboard, besideNote: inner, date: date)
            == "![image](pasted-image-20261208-140305.png)")
        #expect(FileManager.default.fileExists(atPath: sub.appendingPathComponent("pasted-image-20261208-140305.png").path))
    }

    @Test func textOnThePasteboardIsPastedAsText() {
        // Spreadsheets and rich-text apps put an image of the selection next to the text.
        pasteboard.setData(Self.png, forType: .png)
        pasteboard.setString("A1\tB1", forType: .string)
        #expect(paste() == nil)
        #expect(files().isEmpty)
    }

    @Test func detectsImagesWithoutReadingThem() {
        #expect(!PastedImage.hasImage(on: pasteboard))
        pasteboard.setString("text", forType: .string)
        #expect(!PastedImage.hasImage(on: pasteboard))
        pasteboard.clearContents()
        pasteboard.setData(Self.png, forType: .png)
        #expect(PastedImage.hasImage(on: pasteboard))
    }

    @Test func emptyPasteboardIsANormalPaste() {
        #expect(paste() == nil)
    }

    @Test func copiedImageFilesAreCopiedBesideTheNote() throws {
        let src = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: src) }
        let a = src.appendingPathComponent("Holiday (1).PNG"), b = src.appendingPathComponent("b.gif")
        try Self.png.write(to: a)
        try Data([0x47, 0x49, 0x46]).write(to: b)
        pasteboard.writeObjects([a as NSURL, b as NSURL])

        #expect(paste() == "![Holiday (1)](Holiday%20%281%29.PNG)\n![b](b.gif)")
        #expect(files() == ["Holiday (1).PNG", "b.gif"])
        #expect(FileManager.default.fileExists(atPath: a.path), "the original must stay")
    }

    @Test func copiedFileWithATakenNameIsRenamed() throws {
        let src = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: src) }
        let a = src.appendingPathComponent("a.png")
        try Self.png.write(to: a)
        try Data().write(to: dir.appendingPathComponent("a.png"))
        pasteboard.writeObjects([a as NSURL])
        #expect(paste() == "![a](a-2.png)")
    }

    @Test func imageAlreadyBesideTheNoteIsLinkedNotCopied() throws {
        let a = dir.appendingPathComponent("here.png")
        try Self.png.write(to: a)
        pasteboard.writeObjects([a as NSURL])
        #expect(paste() == "![here](here.png)")
        #expect(files() == ["here.png"])
    }

    @Test func copiedNonImageFilesAreANormalPaste() throws {
        let src = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: src) }
        let img = src.appendingPathComponent("a.png"), doc = src.appendingPathComponent("doc.pdf")
        try Self.png.write(to: img)
        try Data().write(to: doc)
        pasteboard.writeObjects([img as NSURL, doc as NSURL])
        #expect(paste() == nil)
        #expect(files().isEmpty)
    }

    @Test func pastedLinkRendersInThePreview() throws {
        pasteboard.setData(Self.png, forType: .png)
        let md = try #require(paste())
        let file = dir.appendingPathComponent("pasted-image-20261208-140305.png")
        let src = try #require(AssetURL.url(for: file)).absoluteString
        #expect(MarkdownRenderer.html(from: md, baseURL: dir).contains(#"src="\#(src)""#))
    }
}
