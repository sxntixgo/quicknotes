import Cocoa
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var trayIcon: TrayIcon?

    func applicationDidFinishLaunching(_ notification: Notification) {
        trayIcon = TrayIcon()
        if !UITestSupport.isActive { UpdateChecker.shared.checkAutomatically() }

        // With a menu bar extra present, SwiftUI doesn't reliably present the
        // main window at launch, so open it explicitly if it's not up.
        DispatchQueue.main.async {
            if !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) {
                MainWindow.open?()
            }
        }

        // The global shortcut (default ⇧⌘Y, change it in Settings → Shortcuts) starts a
        // new note in the main window, from any app.
        guard !UITestSupport.isActive || UITestSupport.usesGlobalShortcut else { return }
        HotKeySettings.shared.action = { [weak self] in
            self?.newNoteFromAnywhere()
        }
        HotKeySettings.shared.activate()
    }

    /// Closing the main window keeps the app (and the global shortcut) alive;
    /// ⌘N, the shortcut or the Dock icon brings the window back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { MainWindow.open?() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NoteStore.shared.flushPendingSave()
    }

    func applicationWillResignActive(_ notification: Notification) {
        NoteStore.shared.flushPendingSave()
    }

    /// Creates a note and puts the caret in it, even when another app was
    /// in front.
    private func newNoteFromAnywhere() {
        QNActivateIgnoringOtherApps()
        NoteStore.shared.newNoteInMainWindow()
        MainWindow.open?()
        // Once SwiftUI has shown the new note, make sure its window is key
        // and the editor (not the sidebar) has the keyboard focus.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { MainWindow.focusEditor() }
    }
}
