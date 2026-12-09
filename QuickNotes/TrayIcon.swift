import AppKit

/// The menu bar ("tray") icon: Show QuickNotes, New Note, Settings…, Quit.
@MainActor
final class TrayIcon: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let store: NoteStore
    let menu = NSMenu()

    var isVisible: Bool { item.isVisible }
    var accessibilityTitle: String? { item.button?.accessibilityTitle() }
    var image: NSImage? { item.button?.image }

    init(store: NoteStore? = nil) {
        self.store = store ?? .shared
        super.init()
        if let button = item.button {
            button.image = NSImage(named: "MenuBarIcon") // template: tinted by the menu bar
            button.setAccessibilityTitle("QuickNotes")
            button.toolTip = "QuickNotes"
        }
        menu.addItem(entry("Show QuickNotes", #selector(showApp)))
        menu.addItem(entry("New Note", #selector(newNote)))
        menu.addItem(entry("Settings…", #selector(openSettings)))
        menu.addItem(entry("Check for Updates…", #selector(checkForUpdates)))
        menu.addItem(.separator())
        menu.addItem(entry("Quit QuickNotes", #selector(quit)))
        item.menu = menu
    }

    private func entry(_ title: String, _ action: Selector) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: "")
        menuItem.target = self
        return menuItem
    }

    /// Brings QuickNotes to the front (reopening its window) without
    /// creating a note; the open note gets the keyboard focus.
    @objc private func showApp() {
        QNActivateIgnoringOtherApps()
        MainWindow.open?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { MainWindow.focusEditor() }
    }

    @objc private func newNote() {
        store.newNoteInMainWindow()
        MainWindow.open?()
        NSApp.activate()
    }

    @objc private func openSettings() {
        NSApp.activate()
        MainWindow.openSettings?()
    }

    @objc private func checkForUpdates() {
        UpdateChecker.shared.checkNow()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
