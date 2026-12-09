import AppKit
import Combine

/// Fonts and colours for the editor and the rendered preview. A colour left
/// out follows the system (light/dark) default.
nonisolated struct NoteStyle: Codable, Identifiable, Hashable, Sendable {
    enum Appearance: String, Codable, CaseIterable, Identifiable, Sendable {
        case system, light, dark
        var id: String { rawValue }
        var title: String {
            switch self {
            case .system: "Match System"
            case .light: "Light"
            case .dark: "Dark"
            }
        }
    }

    enum EditorRole: String, Codable, CaseIterable, Identifiable, Sendable {
        case background, text, heading, marker, list, link, code, quote
        var id: String { rawValue }
        var title: String {
            switch self {
            case .background: "Background"
            case .text: "Text"
            case .heading: "Headings"
            case .marker: "Markdown symbols"
            case .list: "List markers"
            case .link: "Links"
            case .code: "Code"
            case .quote: "Quotes"
            }
        }
    }

    enum PreviewRole: String, Codable, CaseIterable, Identifiable, Sendable {
        case background, text, heading, link, code, codeBackground, quote, border
        var id: String { rawValue }
        var title: String {
            switch self {
            case .background: "Background"
            case .text: "Text"
            case .heading: "Headings"
            case .link: "Links"
            case .code: "Code"
            case .codeBackground: "Code background"
            case .quote: "Quotes"
            case .border: "Lines and borders"
            }
        }
        /// The preview stylesheet's CSS variable.
        var cssVariable: String {
            switch self {
            case .background: "--bg"
            case .text: "--fg"
            case .heading: "--heading"
            case .link: "--link"
            case .code: "--code-fg"
            case .codeBackground: "--code-bg"
            case .quote: "--muted"
            case .border: "--border"
            }
        }
    }

    struct Pane<Role: Hashable & Codable & Sendable>: Codable, Hashable, Sendable {
        /// Font family; empty for the system font.
        var fontName: String
        var fontSize: Double
        /// "#RRGGBB" per role.
        var colors: [Role: String]
    }

    var id: UUID
    var name: String
    var isBuiltIn: Bool
    var appearance: Appearance
    var editor: Pane<EditorRole>
    var preview: Pane<PreviewRole>

    // MARK: Colours

    static func color(hex: String) -> NSColor? {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let value = UInt32(s, radix: 16) else { return nil }
        return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                       blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    static func hex(_ color: NSColor) -> String? {
        guard let c = color.usingColorSpace(.sRGB) else { return nil }
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }

    // MARK: Preview

    /// CSS added after the preview's own stylesheet.
    var previewCSS: String {
        var vars = PreviewRole.allCases.compactMap { role -> String? in
            guard let hex = preview.colors[role], Self.color(hex: hex) != nil else { return nil }
            return "\(role.cssVariable): \(hex);"
        }.joined(separator: " ")
        if !vars.isEmpty { vars = ":root { \(vars) }\n" }
        let family = Self.cssSafe(preview.fontName)
        let font = family.isEmpty ? "" : "font-family: \"\(family)\", -apple-system, sans-serif; "
        return vars + "body { \(font)font-size: \(Self.number(preview.fontSize))px; }"
    }

    /// Keeps letters, digits, spaces, "-" and "_" (font names), so a name
    /// can't break out of the CSS.
    private static func cssSafe(_ s: String) -> String {
        String(s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || " -_".unicodeScalars.contains($0) })
    }

    private static func number(_ d: Double) -> String {
        d == d.rounded() ? String(Int(d)) : String(format: "%.1f", d)
    }

    // MARK: Built-in styles

    static let builtIns: [NoteStyle] = [
        NoteStyle(id: UUID(uuidString: "5E1E0000-0000-0000-0000-000000000001")!, name: "Default", isBuiltIn: true,
                  appearance: .system,
                  editor: Pane(fontName: "", fontSize: 13, colors: [:]),
                  preview: Pane(fontName: "", fontSize: 15, colors: [:])),
        NoteStyle(id: UUID(uuidString: "5E1E0000-0000-0000-0000-000000000002")!, name: "Sepia", isBuiltIn: true,
                  appearance: .light,
                  editor: Pane(fontName: "", fontSize: 13, colors: [
                      .background: "#F4ECD8", .text: "#433422", .heading: "#7A3E12", .marker: "#A89880",
                      .list: "#A0522D", .link: "#1F5F8B", .code: "#8A3B12", .quote: "#6F5E4A",
                  ]),
                  preview: Pane(fontName: "Georgia", fontSize: 16, colors: [
                      .background: "#F4ECD8", .text: "#433422", .heading: "#5B2C0A", .link: "#1F5F8B",
                      .code: "#8A3B12", .codeBackground: "#EADFC6", .quote: "#6F5E4A", .border: "#D8C8A8",
                  ])),
        NoteStyle(id: UUID(uuidString: "5E1E0000-0000-0000-0000-000000000003")!, name: "Midnight", isBuiltIn: true,
                  appearance: .dark,
                  editor: Pane(fontName: "", fontSize: 13, colors: [
                      .background: "#0F1626", .text: "#D6DEEB", .heading: "#82AAFF", .marker: "#4B5B78",
                      .list: "#C792EA", .link: "#7FDBCA", .code: "#F78C6C", .quote: "#8B9BB4",
                  ]),
                  preview: Pane(fontName: "", fontSize: 15, colors: [
                      .background: "#0F1626", .text: "#D6DEEB", .heading: "#82AAFF", .link: "#7FDBCA",
                      .code: "#F78C6C", .codeBackground: "#1A2338", .quote: "#8B9BB4", .border: "#26324A",
                  ])),
        NoteStyle(id: UUID(uuidString: "5E1E0000-0000-0000-0000-000000000004")!, name: "High Contrast", isBuiltIn: true,
                  appearance: .light,
                  editor: Pane(fontName: "", fontSize: 15, colors: [
                      .background: "#FFFFFF", .text: "#000000", .heading: "#000000", .marker: "#555555",
                      .list: "#000000", .link: "#0000CC", .code: "#8B0000", .quote: "#333333",
                  ]),
                  preview: Pane(fontName: "", fontSize: 17, colors: [
                      .background: "#FFFFFF", .text: "#000000", .heading: "#000000", .link: "#0000CC",
                      .code: "#8B0000", .codeBackground: "#F0F0F0", .quote: "#333333", .border: "#000000",
                  ])),
    ]
}

/// The editor's fonts and colours for a style. System colours stand in for
/// any the style leaves out.
@MainActor
struct EditorPalette {
    static var current = EditorPalette(NoteStyle.builtIns[0])

    let font: NSFont
    let background: NSColor
    let text: NSColor
    let heading: NSColor
    let marker: NSColor
    let list: NSColor
    let link: NSColor
    let code: NSColor
    let quote: NSColor
    let baseAttributes: [NSAttributedString.Key: Any]

    init(_ style: NoteStyle) {
        let pane = style.editor
        let size = CGFloat(pane.fontSize)
        let system = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        let installed = !pane.fontName.isEmpty
            && NSFontManager.shared.availableFontFamilies.contains(pane.fontName)
        font = installed
            ? NSFontManager.shared.font(withFamily: pane.fontName, traits: [], weight: 5, size: size) ?? system
            : system
        func c(_ role: NoteStyle.EditorRole, _ fallback: NSColor) -> NSColor {
            pane.colors[role].flatMap(NoteStyle.color(hex:)) ?? fallback
        }
        background = c(.background, .textBackgroundColor)
        text = c(.text, .textColor)
        heading = c(.heading, text)
        marker = c(.marker, .tertiaryLabelColor)
        list = c(.list, .controlAccentColor)
        link = c(.link, .linkColor)
        code = c(.code, .systemPink)
        quote = c(.quote, .secondaryLabelColor)
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 2
        baseAttributes = [.font: font, .foregroundColor: text, .paragraphStyle: para.copy()]
    }

    private static let headingScale: [CGFloat] = [1.7, 1.4, 1.2, 1.08, 1, 1]

    func headingFont(level: Int) -> NSFont {
        let size = font.pointSize * Self.headingScale[min(max(level, 1), 6) - 1]
        let sized = NSFont(descriptor: font.fontDescriptor, size: size) ?? font
        return NSFontManager.shared.convert(sized, toHaveTrait: .boldFontMask)
    }
}

extension Notification.Name {
    /// Posted when the current style or its settings change.
    static let noteStyleChanged = Notification.Name("QuickNotes.noteStyleChanged")
}

/// The built-in styles plus the user's own, and which one is used.
@MainActor
final class StyleStore: ObservableObject {
    static let shared = StyleStore(defaults: UITestSupport.isActive
                                       ? UserDefaults(suiteName: "qn-uitest-styles-\(UUID().uuidString)") ?? .standard
                                       : .standard,
                                   appliesToApp: true)

    @Published private(set) var styles: [NoteStyle]
    @Published private(set) var currentID: UUID

    var current: NoteStyle { styles.first { $0.id == currentID } ?? styles[0] }

    private let defaults: UserDefaults
    private let appliesToApp: Bool
    private static let stylesKey = "customStyles"
    private static let currentKey = "currentStyle"

    init(defaults: UserDefaults = .standard, appliesToApp: Bool = false) {
        self.defaults = defaults
        self.appliesToApp = appliesToApp
        let saved = defaults.data(forKey: Self.stylesKey)
            .flatMap { try? JSONDecoder().decode([NoteStyle].self, from: $0) } ?? []
        let custom: [NoteStyle] = saved.map { style in
            var s = style
            s.isBuiltIn = false
            return s
        }
        let all = NoteStyle.builtIns + custom
        let savedID = defaults.string(forKey: Self.currentKey).flatMap(UUID.init(uuidString:))
        styles = all
        currentID = savedID.flatMap { id in all.contains { $0.id == id } ? id : nil } ?? NoteStyle.builtIns[0].id
        apply()
    }

    func select(_ id: UUID) {
        guard styles.contains(where: { $0.id == id }) else { return }
        currentID = id
        save()
    }

    /// An editable copy of a style, selected.
    @discardableResult
    func duplicate(_ id: UUID) -> NoteStyle {
        let source = styles.first { $0.id == id } ?? current
        var copy = source
        copy.id = UUID()
        copy.isBuiltIn = false
        copy.name = "\(source.name) Copy"
        styles.append(copy)
        currentID = copy.id
        save()
        return copy
    }

    /// Saves changes to one of the user's styles (built-ins can't change).
    func update(_ style: NoteStyle) {
        guard let i = styles.firstIndex(where: { $0.id == style.id }), !styles[i].isBuiltIn else { return }
        var s = style
        s.isBuiltIn = false
        styles[i] = s
        save()
    }

    func delete(_ id: UUID) {
        guard let style = styles.first(where: { $0.id == id }), !style.isBuiltIn else { return }
        styles.removeAll { $0.id == id }
        if currentID == id { currentID = NoteStyle.builtIns[0].id }
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(styles.filter { !$0.isBuiltIn }), forKey: Self.stylesKey)
        defaults.set(currentID.uuidString, forKey: Self.currentKey)
        apply()
    }

    private func apply() {
        guard appliesToApp else { return }
        EditorPalette.current = EditorPalette(current)
        switch current.appearance {
        case .system: NSApp?.appearance = nil
        case .light: NSApp?.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
        NotificationCenter.default.post(name: .noteStyleChanged, object: nil)
    }
}
