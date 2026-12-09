import AppKit
import Foundation
import Testing
@testable import QuickNotes

@MainActor
struct TrayIconTests {
    private let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    @Test func menuOffersNewNoteSettingsAndQuitInThatOrder() {
        let tray = TrayIcon(store: NoteStore(folderURL: dir, persistsFolder: false))
        let titles = tray.menu.items.map { $0.isSeparatorItem ? "---" : $0.title }
        #expect(titles == ["Show QuickNotes", "New Note", "Settings…", "Check for Updates…", "---", "Quit QuickNotes"])
    }

    @Test func everyMenuItemIsWiredToAnAction() {
        let tray = TrayIcon(store: NoteStore(folderURL: dir, persistsFolder: false))
        for item in tray.menu.items where !item.isSeparatorItem {
            let action = try! #require(item.action, "\(item.title) has no action")
            #expect((item.target as AnyObject?)?.responds(to: action) == true, "\(item.title) not wired")
        }
    }

    @Test func showQuickNotesDoesNotCreateANote() throws {
        let store = NoteStore(folderURL: dir, persistsFolder: false)
        let tray = TrayIcon(store: store)
        let index = try #require(tray.menu.items.firstIndex { $0.title == "Show QuickNotes" })

        tray.menu.performActionForItem(at: index)

        #expect(store.notes.isEmpty)
        #expect(store.selectedNoteID == nil)
    }

    @Test func newNoteCreatesAndSelectsANote() throws {
        let store = NoteStore(folderURL: dir, persistsFolder: false)
        let tray = TrayIcon(store: store)
        let index = try #require(tray.menu.items.firstIndex { $0.title == "New Note" })

        tray.menu.performActionForItem(at: index)

        #expect(store.notes.count == 1)
        #expect(store.selectedNoteID == store.notes.first?.id)
    }

    @Test func iconIsInTheMenuBarAndLabelled() {
        let tray = TrayIcon(store: NoteStore(folderURL: dir, persistsFolder: false))
        #expect(tray.isVisible)
        #expect(tray.accessibilityTitle == "QuickNotes")
    }

    @Test func iconIsTheAppsOwnTemplateGlyph() throws {
        let tray = TrayIcon(store: NoteStore(folderURL: dir, persistsFolder: false))
        let image = try #require(tray.image)
        #expect(image.name() == "MenuBarIcon")
        #expect(image.isTemplate, "menu bar icons must be templates to follow light/dark menu bars")
        #expect(image.size == NSSize(width: 18, height: 18))
    }

    @Test func appBundleHasAnAppIcon() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "CFBundleIconName") as? String == "AppIcon")
    }
}
