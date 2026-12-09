import Foundation
import Testing
@testable import QuickNotes

@MainActor
struct FormatShortcutsTests {
    private let defaults = UserDefaults(suiteName: "FormatShortcutsTests-\(UUID())")!

    @Test func startsWithTheDefaults() {
        let s = FormatShortcuts(defaults: defaults)
        #expect(s[.heading1] == KeyCombo("1", [.command]))
    }

    // MARK: App shortcuts

    @Test func appShortcutCanBeChangedAndIsRemembered() throws {
        try FormatShortcuts(defaults: defaults).set(KeyCombo("j", [.command, .shift]), for: AppShortcut.sidebar)
        let reloaded = FormatShortcuts(defaults: defaults)
        #expect(reloaded[AppShortcut.sidebar] == KeyCombo("j", [.command, .shift]))
        #expect(reloaded.isCustomized(AppShortcut.sidebar))
        #expect(reloaded.usage(of: KeyCombo("j", [.command, .shift])) == "Show or Hide Sidebar")
        #expect(reloaded.usage(of: KeyCombo("d", [.command, .shift])) == nil, "the old combo is free")
    }

    @Test func appShortcutCantTakeAFormatOrAnotherAppShortcut() {
        let s = FormatShortcuts(defaults: defaults)
        #expect(throws: ShortcutConflict(combo: KeyCombo("b", [.command]), usedBy: "Bold")) {
            try s.set(KeyCombo("b", [.command]), for: AppShortcut.newNote)
        }
        #expect(throws: ShortcutConflict(combo: KeyCombo("f", [.command]), usedBy: "Find")) {
            try s.set(KeyCombo("f", [.command]), for: AppShortcut.newNote)
        }
        #expect(throws: ShortcutConflict(combo: KeyCombo("q", [.command]), usedBy: "Quit")) {
            try s.set(KeyCombo("q", [.command]), for: AppShortcut.newNote)
        }
    }

    @Test func formatShortcutCantTakeAChangedAppShortcut() throws {
        let s = FormatShortcuts(defaults: defaults)
        try s.set(KeyCombo("j", [.command]), for: AppShortcut.outline)
        #expect(throws: ShortcutConflict(combo: KeyCombo("j", [.command]), usedBy: "Show or Hide Outline")) {
            try s.set(KeyCombo("j", [.command]), for: .bold)
        }
    }

    @Test func resettingAnAppShortcutRestoresItsDefault() throws {
        let s = FormatShortcuts(defaults: defaults)
        try s.set(KeyCombo("j", [.command]), for: AppShortcut.find)
        s.reset(AppShortcut.find)
        #expect(s[AppShortcut.find] == KeyCombo("f", [.command]))
        try s.set(KeyCombo("j", [.command]), for: AppShortcut.print)
        s.resetAll()
        #expect(!s.isCustomized(AppShortcut.print))
    }

    @Test func everyAppShortcutIsInExactlyOneSettingsGroup() {
        let grouped = AppShortcut.groups.flatMap(\.shortcuts)
        #expect(Set(grouped) == Set(AppShortcut.allCases))
        #expect(grouped.count == AppShortcut.allCases.count)
    }

    @Test func customShortcutIsUsedAndRemembered() throws {
        try FormatShortcuts(defaults: defaults).set(KeyCombo("j", [.command]), for: .bold)
        let reloaded = FormatShortcuts(defaults: defaults)
        #expect(reloaded[.bold] == KeyCombo("j", [.command]))
        #expect(reloaded.isCustomized(.bold))
    }

    @Test func shortcutUsedByAnotherFormatIsRejected() {
        let s = FormatShortcuts(defaults: defaults)
        #expect(throws: ShortcutConflict(combo: KeyCombo("i", [.command]), usedBy: "Italic")) {
            try s.set(KeyCombo("i", [.command]), for: .bold)
        }
        #expect(s[.bold] == KeyCombo("b", [.command]))
    }

    @Test func shortcutUsedByTheAppIsRejected() {
        let s = FormatShortcuts(defaults: defaults)
        #expect(throws: ShortcutConflict(combo: KeyCombo("f", [.command]), usedBy: "Find")) {
            try s.set(KeyCombo("f", [.command]), for: .bold)
        }
    }

    @Test func settingAFormatsOwnShortcutAgainIsFine() throws {
        let s = FormatShortcuts(defaults: defaults)
        try s.set(KeyCombo("b", [.command]), for: .bold)
        #expect(!s.isCustomized(.bold))
    }

    @Test func resetRestoresTheDefault() throws {
        let s = FormatShortcuts(defaults: defaults)
        try s.set(KeyCombo("j", [.command]), for: .bold)
        s.resetAll()
        #expect(s[.bold] == KeyCombo("b", [.command]))
        #expect(FormatShortcuts(defaults: defaults)[.bold] == KeyCombo("b", [.command]))
    }

    // MARK: Consistent defaults: ⌘key first, ⇧⌘key second, never ⌃ or ⌥

    private static let allowed: [KeyCombo.Modifiers] = [[.command], [.command, .shift]]

    @Test(arguments: FormatAction.allCases)
    func formatDefaultUsesOnlyCommandOrCommandShift(_ action: FormatAction) {
        #expect(Self.allowed.contains(action.defaultShortcut.modifiers), "\(action.title): \(action.defaultShortcut.display)")
    }

    @Test(arguments: AppShortcut.allCases)
    func appShortcutUsesOnlyCommandOrCommandShift(_ shortcut: AppShortcut) {
        #expect(Self.allowed.contains(shortcut.defaultCombo.modifiers), "\(shortcut.title): \(shortcut.defaultCombo.display)")
    }

    @Test func globalNewNoteDefaultIsCommandShiftY() {
        #expect(Shortcut.default.keyCombo == KeyCombo("y", [.command, .shift]))
        #expect(Shortcut.default.display == "⇧⌘Y")
    }

    @Test func noTwoDefaultsShareAShortcut() {
        let all = FormatAction.allCases.map(\.defaultShortcut)
            + AppShortcut.allCases.map(\.defaultCombo)
            + [Shortcut.default.keyCombo]
        #expect(Set(all).count == all.count)
    }

    @Test func viewModeDefaultsAvoidTheScreenshotShortcuts() {
        // ⇧⌘3, ⇧⌘4 and ⇧⌘5 are taken by macOS screenshots.
        let screenshots = ["3", "4", "5"].map { KeyCombo($0, [.command, .shift]) }
        let all = FormatAction.allCases.map(\.defaultShortcut) + AppShortcut.allCases.map(\.defaultCombo)
        #expect(Set(all).isDisjoint(with: screenshots))
    }

    @Test func theGlobalNewNoteShortcutIsRejected() {
        let s = FormatShortcuts(defaults: defaults, others: { [KeyCombo("y", [.command, .shift]): "New Note (any app)"] })
        #expect(throws: ShortcutConflict(combo: KeyCombo("y", [.command, .shift]), usedBy: "New Note (any app)")) {
            try s.set(KeyCombo("y", [.command, .shift]), for: .bold)
        }
    }

    @Test func usageNamesWhatAlreadyHasAShortcut() {
        let s = FormatShortcuts(defaults: defaults)
        #expect(s.usage(of: KeyCombo("b", [.command])) == "Bold")
        #expect(s.usage(of: KeyCombo("f", [.command])) == "Find")
        #expect(s.usage(of: KeyCombo("j", [.command])) == nil)
    }

    // MARK: Global shortcut storage

    @Test func savedOldDefaultGlobalShortcutMovesToTheNewDefault() throws {
        let old = Shortcut(keyCode: 45, carbonModifiers: 2048 | 512, keyName: "N") // ⌥⇧N
        defaults.set(try JSONEncoder().encode(old), forKey: "globalShortcut")
        #expect(HotKeySettings(defaults: defaults).shortcut == .default)
    }

    @Test func customGlobalShortcutIsKept() throws {
        let custom = Shortcut(keyCode: 38, carbonModifiers: 256 | 512, keyName: "J") // ⇧⌘J
        defaults.set(try JSONEncoder().encode(custom), forKey: "globalShortcut")
        #expect(HotKeySettings(defaults: defaults).shortcut == custom)
    }

    @Test func displayUsesMacSymbolsInStandardOrder() {
        #expect(KeyCombo("8", [.command, .shift]).display == "⇧⌘8")
        #expect(KeyCombo("c", [.command, .option]).display == "⌥⌘C")
        #expect(KeyCombo("i", [.command, .control]).display == "⌃⌘I")
    }
}
