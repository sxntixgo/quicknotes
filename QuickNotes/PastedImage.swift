import AppKit

/// Pasting an image into the editor saves it as a file beside the note and
/// inserts a Markdown image link to it, relative to the note.
enum PastedImage {
    /// Markdown for the images on `pasteboard`, after saving them beside
    /// `note`; nil when this should be an ordinary paste (text on the
    /// pasteboard, no images, a copied file that isn't an image, or the image
    /// couldn't be saved).
    static func markdown(from pasteboard: NSPasteboard, besideNote note: URL, date: Date = Date()) -> String? {
        let folder = note.deletingLastPathComponent()
        if let files = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !files.isEmpty {
            return copied(files, into: folder)
        }
        // Spreadsheets and rich-text apps add a picture of the selection to
        // the text; the text is what you meant to paste.
        guard pasteboard.string(forType: .string) == nil,
              let (data, ext) = imageData(on: pasteboard) else { return nil }
        let url = uniqueURL(in: folder, name: "pasted-image-\(stamp.string(from: date))", ext: ext)
        guard (try? data.write(to: url, options: .withoutOverwriting)) != nil else { return nil }
        return link(alt: "image", to: url)
    }

    /// Whether `pasteboard` holds image data or image files (checked by type
    /// only, without reading the data).
    static func hasImage(on pasteboard: NSPasteboard) -> Bool {
        let types: [NSPasteboard.PasteboardType] = [.png, .tiff, .init("public.jpeg"), .init("com.compuserve.gif"), .fileURL]
        return pasteboard.availableType(from: types) != nil
    }

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()

    /// The image data and its file extension; TIFF (what screenshots and
    /// many apps put on the pasteboard) is converted to PNG.
    private static func imageData(on pasteboard: NSPasteboard) -> (Data, String)? {
        if let png = pasteboard.data(forType: .png) { return (png, "png") }
        if let jpeg = pasteboard.data(forType: .init("public.jpeg")) { return (jpeg, "jpg") }
        if let gif = pasteboard.data(forType: .init("com.compuserve.gif")) { return (gif, "gif") }
        if let tiff = pasteboard.data(forType: .tiff),
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            return (png, "png")
        }
        return nil
    }

    /// Copies image files beside the note (an image already there is just
    /// linked); nil if any file isn't an image or can't be copied.
    private static func copied(_ files: [URL], into folder: URL) -> String? {
        guard files.allSatisfy({ AssetURL.mimeType(for: $0) != nil }) else { return nil }
        var links: [String] = []
        for file in files {
            let alt = file.deletingPathExtension().lastPathComponent
            if file.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path {
                links.append(link(alt: alt, to: file))
                continue
            }
            let target = uniqueURL(in: folder, name: alt, ext: file.pathExtension)
            guard (try? FileManager.default.copyItem(at: file, to: target)) != nil else { return nil }
            links.append(link(alt: alt, to: target))
        }
        return links.joined(separator: "\n")
    }

    private static func uniqueURL(in folder: URL, name: String, ext: String) -> URL {
        var candidate = folder.appendingPathComponent("\(name).\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(name)-\(n).\(ext)")
            n += 1
        }
        return candidate
    }

    /// Spaces, brackets and parentheses are percent-encoded so the link
    /// stays valid Markdown.
    private static func link(alt: String, to file: URL) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "()[]<>")
        let path = file.lastPathComponent.addingPercentEncoding(withAllowedCharacters: allowed) ?? file.lastPathComponent
        let safeAlt = alt.replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")
        return "![\(safeAlt)](\(path))"
    }
}
