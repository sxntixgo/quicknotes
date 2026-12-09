import AppKit

/// Hooks for the end-to-end UI tests. Active only when the app is launched
/// with `-uiTesting`; then it starts on a fresh, empty notes folder (never
/// the user's) and skips the global shortcut.
enum UITestSupport {
    static let isActive = ProcessInfo.processInfo.arguments.contains("-uiTesting")
    /// The global shortcut tests opt in, with their own shortcut.
    static let usesGlobalShortcut = ProcessInfo.processInfo.arguments.contains("-uiTestingGlobalShortcut")

    /// Forgets UI state saved by earlier runs (e.g. the view mode), so each
    /// test starts from the defaults.
    static func resetSavedUIState() {
        guard isActive else { return }
        // `-uiTestingClipboardImage <base64 PNG>`: start with that image on the clipboard.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-uiTestingClipboardImage"), i + 1 < args.count,
           let png = Data(base64Encoded: args[i + 1]) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(png, forType: .png)
        }
        UserDefaults.standard.removeObject(forKey: ViewMode.storageKey)
        UserDefaults.standard.removeObject(forKey: OutlineSettings.storageKey)
        UserDefaults.standard.removeObject(forKey: NoteDateFormat.storageKey)
        UserDefaults.standard.removeObject(forKey: FormatShortcuts.storageKey)
        UserDefaults.standard.removeObject(forKey: FormatShortcuts.appStorageKey)
        UserDefaults.standard.removeObject(forKey: NoteDateFormat.showKey)
        UserDefaults.standard.removeObject(forKey: SidebarSettings.storageKey)
        UserDefaults.standard.removeObject(forKey: NoteStore.lastOpenKey)
        UserDefaults.standard.removeObject(forKey: EditorChrome.showFormatBarKey)
        UserDefaults.standard.removeObject(forKey: EditorChrome.showSettingsButtonKey)
        UserDefaults.standard.removeObject(forKey: EditorChrome.showPrintButtonKey)
    }

    /// Creates a new temporary notes folder holding every file passed as a
    /// `QN_SEED_<file name>` environment variable (base64 contents).
    static func makeSeededNotesFolder() -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuickNotes-UITests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let prefix = "QN_SEED_"
        for (key, value) in ProcessInfo.processInfo.environment where key.hasPrefix(prefix) {
            let name = (String(key.dropFirst(prefix.count)) as NSString).lastPathComponent
            guard !name.isEmpty, let data = Data(base64Encoded: value) else { continue }
            try? data.write(to: folder.appendingPathComponent(name))
        }
        return folder
    }
}
