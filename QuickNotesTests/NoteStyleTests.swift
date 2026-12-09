import AppKit
import Testing
@testable import QuickNotes

/// Styles: fonts and colours for the editor and the preview.
@MainActor
struct NoteStyleTests {
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "qn-styles-\(UUID().uuidString)"))
    }

    // MARK: Colours

    @Test(arguments: ["#1A2b3C", "1a2b3c"])
    func hexColoursRoundTrip(_ hex: String) throws {
        let color = try #require(NoteStyle.color(hex: hex))
        #expect(NoteStyle.hex(color) == "#1A2B3C")
    }

    @Test(arguments: ["", "#12", "#GGGGGG", "#1234567"])
    func invalidHexIsRejected(_ hex: String) {
        #expect(NoteStyle.color(hex: hex) == nil)
    }

    @Test func everyBuiltInStyleIsValid() {
        let builtIns = NoteStyle.builtIns
        #expect(builtIns.map(\.name) == ["Default", "Sepia", "Midnight", "High Contrast"])
        #expect(Set(builtIns.map(\.id)).count == builtIns.count)
        for style in builtIns {
            for hex in Array(style.editor.colors.values) + Array(style.preview.colors.values) {
                #expect(NoteStyle.color(hex: hex) != nil, "\(style.name): \(hex)")
            }
            #expect(style.editor.fontSize >= 9 && style.preview.fontSize >= 9)
        }
        #expect(NoteStyle.builtIns[0].editor.colors.isEmpty, "Default follows the system colours")
    }

    // MARK: Preview CSS

    @Test func previewCSSSetsFontAndColours() {
        var style = NoteStyle.builtIns[0]
        style.preview.fontName = "Georgia"
        style.preview.fontSize = 17
        style.preview.colors[.text] = "#112233"
        style.preview.colors[.link] = "#445566"
        let css = style.previewCSS
        #expect(css.contains("font-family: \"Georgia\""))
        #expect(css.contains("font-size: 17px"))
        #expect(css.contains("--fg: #112233"))
        #expect(css.contains("--link: #445566"))
    }

    @Test func defaultStyleAddsNoColourOverrides() {
        #expect(!NoteStyle.builtIns[0].previewCSS.contains("--fg"))
    }

    @Test func fontNamesCantBreakOutOfTheCSS() {
        var style = NoteStyle.builtIns[0]
        style.preview.fontName = "x\"; } body { display:none; /*"
        #expect(!style.previewCSS.contains("display:none"))
    }

    @Test func documentIncludesTheStyle() {
        var style = NoteStyle.builtIns[0]
        style.preview.colors[.background] = "#000000"
        let html = MarkdownRenderer.document(bodyHTML: "", style: style)
        #expect(html.contains(#"<style id="note-style">"#))
        #expect(html.contains("--bg: #000000"))
    }

    // MARK: Editor

    @Test func editorUsesTheStyleFontAndColours() throws {
        var style = NoteStyle.builtIns[0]
        style.editor.fontName = "Menlo"
        style.editor.fontSize = 16
        style.editor.colors[.text] = "#102030"
        style.editor.colors[.heading] = "#A00000"
        let palette = EditorPalette(style)
        let storage = NSTextStorage(string: "# Title\nbody")
        MarkdownHighlighter.style(storage, in: NSRange(location: 0, length: storage.length), blocks: [], palette: palette)

        let bodyFont = try #require(storage.attribute(.font, at: 9, effectiveRange: nil) as? NSFont)
        #expect(bodyFont.familyName == "Menlo")
        #expect(bodyFont.pointSize == 16)
        let bodyColor = try #require(storage.attribute(.foregroundColor, at: 9, effectiveRange: nil) as? NSColor)
        #expect(NoteStyle.hex(bodyColor) == "#102030")
        let headingColor = try #require(storage.attribute(.foregroundColor, at: 3, effectiveRange: nil) as? NSColor)
        #expect(NoteStyle.hex(headingColor) == "#A00000")
        let headingFont = try #require(storage.attribute(.font, at: 3, effectiveRange: nil) as? NSFont)
        #expect(headingFont.pointSize > 16, "headings scale with the body size")
    }

    @Test func unknownEditorFontFallsBackToTheSystemMonospacedFont() {
        var style = NoteStyle.builtIns[0]
        style.editor.fontName = "No Such Font 123"
        let font = EditorPalette(style).font
        #expect(Double(font.pointSize) == style.editor.fontSize)
        #expect(font == NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: .regular))
    }

    // MARK: Store

    @Test func startsOnTheDefaultStyle() {
        let store = StyleStore(defaults: defaults)
        #expect(store.current.name == "Default")
        #expect(store.styles.count == NoteStyle.builtIns.count)
    }

    @Test func duplicatingMakesAnEditableCopyAndSelectsIt() throws {
        let store = StyleStore(defaults: defaults)
        let sepia = try #require(store.styles.first { $0.name == "Sepia" })
        let copy = store.duplicate(sepia.id)
        #expect(copy.name == "Sepia Copy")
        #expect(!copy.isBuiltIn)
        #expect(store.current.id == copy.id)
        #expect(copy.editor == sepia.editor && copy.preview == sepia.preview)
    }

    @Test func builtInStylesCantBeChangedOrDeleted() throws {
        let store = StyleStore(defaults: defaults)
        var changed = store.styles[1]
        changed.name = "Hacked"
        store.update(changed)
        store.delete(changed.id)
        #expect(store.styles[1].name == "Sepia")
    }

    @Test func customStylesAndTheSelectionAreRemembered() throws {
        let store = StyleStore(defaults: defaults)
        var copy = store.duplicate(store.styles[0].id)
        copy.name = "Mine"
        copy.editor.fontSize = 18
        store.update(copy)

        let reopened = StyleStore(defaults: defaults)
        #expect(reopened.current.name == "Mine")
        #expect(reopened.current.editor.fontSize == 18)
    }

    @Test func deletingTheCurrentStyleGoesBackToDefault() {
        let store = StyleStore(defaults: defaults)
        let copy = store.duplicate(store.styles[2].id)
        store.delete(copy.id)
        #expect(store.current.name == "Default")
        #expect(!store.styles.contains { $0.id == copy.id })
    }
}
