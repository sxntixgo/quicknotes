import Testing
@testable import QuickNotes

/// The formatting bar above the editor.
@MainActor
struct FormatBarTests {
    @Test func hasTheCommonButtons() {
        let actions = Set(FormatBarItem.all.flatMap(\.actions))
        let expected: Set<FormatAction> = [
            .bold, .italic, .strikethrough, .bulletList, .numberedList, .taskList,
            .link, .image, .inlineCode, .codeBlock, .quote, .table,
            .heading1, .heading2, .heading3, .heading4, .heading5, .heading6, .paragraph,
        ]
        #expect(expected.isSubset(of: actions))
    }

    @Test func everyButtonHasASymbolAndHelpWithItsShortcut() {
        for item in FormatBarItem.all {
            #expect(!item.symbol.isEmpty)
            if case .button(let action) = item {
                #expect(item.help(FormatShortcuts.shared).contains(FormatShortcuts.shared[action].display))
            }
        }
    }

    @Test func barSettingsAndPrintButtonsAreHiddenByDefault() {
        #expect(!EditorChrome.showFormatBarDefault)
        #expect(!EditorChrome.showSettingsButtonDefault)
        #expect(!EditorChrome.showPrintButtonDefault)
    }
}
