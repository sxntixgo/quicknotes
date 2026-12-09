import SwiftUI
import AppKit

@main
struct QuickNotesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var store = NoteStore.shared

    init() {
        UITestSupport.resetSavedUIState()
        // Opens the last-used vault (UI tests use their own notes folder).
        if !UITestSupport.isActive { _ = VaultStore.shared }
        _ = StyleStore.shared // applies the chosen style
    }

    var body: some Scene {
        // `Window` (not `WindowGroup`) is a single-instance scene: the app
        // only ever has one main window. New notes open inside it.
        Window("QuickNotes", id: MainWindow.id) {
            ContentView()
                .environmentObject(store)
        }
        // Always show the window at launch, even if it was closed when the
        // app last quit (window state restoration would otherwise hide it).
        .defaultLaunchBehavior(.presented)
        .commands { NoteCommands() }

        Settings {
            SettingsView()
                .environmentObject(store)
        }
    }
}

/// Opens (or re-opens, if it was closed) the single main window from code
/// that has no SwiftUI environment, such as the global shortcut handler.
@MainActor
enum MainWindow {
    static let id = "main"
    fileprivate(set) static var open: (() -> Void)?
    fileprivate(set) static var openSettings: (() -> Void)?
    /// The main window's editor, set when it's created.
    static weak var editor: EditorController?

    /// Makes the main window key and gives the editor the keyboard focus.
    static func focusEditor() {
        guard let tv = editor?.textView, let window = tv.window else { return }
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(tv)
    }
}

private struct NoteCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @AppStorage(ViewMode.storageKey) private var mode: ViewMode = .edit
    @AppStorage(OutlineSettings.storageKey) private var showOutline = false
    @FocusedValue(\.editor) private var editor: EditorController?
    @ObservedObject private var shortcuts = FormatShortcuts.shared

    var body: some Commands {
        // Capture the window opener once SwiftUI builds the menus at launch.
        let _ = MainWindow.open = { [openWindow] in openWindow(id: MainWindow.id) }
        let _ = MainWindow.openSettings = { [openSettings] in openSettings() }

        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { UpdateChecker.shared.checkNow() }
        }

        CommandGroup(replacing: .newItem) {
            Button("New Note") {
                let store = NoteStore.shared
                store.newNoteInMainWindow(in: store.currentFolder)
                openWindow(id: MainWindow.id)
            }
            .keyboardShortcut(AppShortcut.newNote.keyboardShortcut)

            Button("New Folder") {
                openWindow(id: MainWindow.id)
                NoteStore.shared.newFolderAndRename()
            }
            .keyboardShortcut(AppShortcut.newFolder.keyboardShortcut)
        }

        CommandGroup(after: .newItem) {
            Button("Rename Note") {
                NoteStore.shared.renamingID = NoteStore.shared.selectedNoteID
            }
        }

        CommandGroup(replacing: .printItem) {
            Button("Print…") {
                let store = NoteStore.shared
                guard store.selectedNoteID != nil else { return }
                NotePrinter.print(markdown: store.text, title: store.selectedNote?.title ?? "Note",
                                  baseURL: store.selectedNoteID?.deletingLastPathComponent(),
                                  fallbackBaseURL: store.folderURL,
                                  from: NSApp.keyWindow ?? NSApp.mainWindow)
            }
            .keyboardShortcut(AppShortcut.print.keyboardShortcut)
        }

        // Our find bar replaces the system Find submenu (and frees ⌘E).
        CommandGroup(replacing: .textEditing) {
            Menu("Find") {
                Button("Search All Notes…") {
                    openWindow(id: MainWindow.id)
                    NoteSearchModel.shared.focus()
                }
                .keyboardShortcut(AppShortcut.searchAllNotes.keyboardShortcut)
                Divider()
                Button("Find…") { openFind(replace: false) }
                    .keyboardShortcut(AppShortcut.find.keyboardShortcut)
                Button("Find and Replace…") { openFind(replace: true) }
                    .keyboardShortcut(AppShortcut.findAndReplace.keyboardShortcut)
                Divider()
                Button("Find Next") { editor?.find.next() }
                    .keyboardShortcut(AppShortcut.findNext.keyboardShortcut)
                Button("Find Previous") { editor?.find.previous() }
                    .keyboardShortcut(AppShortcut.findPrevious.keyboardShortcut)
            }
        }

        // No Show/Hide Toolbar item: its ⌥⌘T would break the ⌘ / ⇧⌘ pattern.
        CommandGroup(replacing: .toolbar) {}

        CommandMenu("Format") {
            ForEach(Self.formatGroups.indices, id: \.self) { group in
                if group > 0 { Divider() }
                ForEach(Self.formatGroups[group]) { action in
                    Button(action.title) { editor?.perform(action) }
                        .keyboardShortcut(shortcuts[action].keyboardShortcut)
                }
            }
        }

        CommandGroup(before: .sidebar) {
            ForEach(ViewMode.allCases) { m in
                Button(m.title) { mode = m }
                    .keyboardShortcut(m.shortcut.keyboardShortcut)
            }
            Divider()
            Button(showOutline ? "Hide Outline" : "Show Outline") { showOutline.toggle() }
                .keyboardShortcut(AppShortcut.outline.keyboardShortcut)
            Divider()
        }
    }

    private static let formatGroups: [[FormatAction]] = [
        [.heading1, .heading2, .heading3, .heading4, .heading5, .heading6, .paragraph],
        [.bold, .italic, .strikethrough, .inlineCode],
        [.link, .image],
        [.bulletList, .numberedList, .taskList, .quote],
        [.codeBlock, .horizontalRule, .table],
    ]

    /// Opens the find bar, switching from preview-only to the editor first.
    private func openFind(replace: Bool) {
        guard let editor else { return }
        if mode == .preview { mode = .edit }
        DispatchQueue.main.async { editor.find.open(replace: replace) }
    }
}

