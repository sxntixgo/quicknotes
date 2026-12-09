import SwiftUI
import AppKit
import Combine

/// An in-app keyboard shortcut: a character key plus modifiers.
nonisolated struct KeyCombo: Codable, Hashable {
    struct Modifiers: OptionSet, Codable, Hashable {
        let rawValue: Int
        static let command = Modifiers(rawValue: 1)
        static let shift = Modifiers(rawValue: 2)
        static let option = Modifiers(rawValue: 4)
        static let control = Modifiers(rawValue: 8)
    }

    /// The unshifted character, lowercased ("b", "8", ".").
    var key: String
    var modifiers: Modifiers

    init(_ key: String, _ modifiers: Modifiers) {
        self.key = key.lowercased()
        self.modifiers = modifiers
    }

    /// From a key press in the shortcut recorder. Needs ⌘ or ⌃, so plain
    /// typing can't become a shortcut.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.command) || flags.contains(.control),
              event.specialKey == nil,
              let chars = event.characters(byApplyingModifiers: []), chars.count == 1,
              let scalar = chars.unicodeScalars.first,
              !CharacterSet.controlCharacters.contains(scalar), chars != " "
        else { return nil }
        var mods: Modifiers = []
        if flags.contains(.command) { mods.insert(.command) }
        if flags.contains(.shift) { mods.insert(.shift) }
        if flags.contains(.option) { mods.insert(.option) }
        if flags.contains(.control) { mods.insert(.control) }
        self.init(chars, mods)
    }

    var display: String {
        var s = ""
        if modifiers.contains(.control) { s += "⌃" }
        if modifiers.contains(.option) { s += "⌥" }
        if modifiers.contains(.shift) { s += "⇧" }
        if modifiers.contains(.command) { s += "⌘" }
        return s + key.uppercased()
    }

    var keyboardShortcut: KeyboardShortcut {
        var mods: EventModifiers = []
        if modifiers.contains(.command) { mods.insert(.command) }
        if modifiers.contains(.shift) { mods.insert(.shift) }
        if modifiers.contains(.option) { mods.insert(.option) }
        if modifiers.contains(.control) { mods.insert(.control) }
        return KeyboardShortcut(KeyEquivalent(Character(key)), modifiers: mods)
    }
}

/// QuickNotes's own menu shortcuts (editable in Settings → Shortcuts). Like
/// the Format defaults they use ⌘key, or ⇧⌘key as the second choice.
enum AppShortcut: String, CaseIterable, Identifiable {
    case newNote, newFolder, print
    case searchAllNotes, find, findAndReplace, findNext, findPrevious
    case editorOnly, editorAndPreview, previewOnly, sidebar, outline, formatBar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newNote: "New Note"
        case .newFolder: "New Folder"
        case .print: "Print"
        case .searchAllNotes: "Search All Notes"
        case .find: "Find"
        case .findAndReplace: "Find and Replace"
        case .findNext: "Find Next"
        case .findPrevious: "Find Previous"
        case .editorOnly: "Editor Only"
        case .editorAndPreview: "Editor and Preview"
        case .previewOnly: "Preview Only"
        case .sidebar: "Show or Hide Sidebar"
        case .outline: "Show or Hide Outline"
        case .formatBar: "Show or Hide Formatting Bar"
        }
    }

    var defaultCombo: KeyCombo {
        switch self {
        case .newNote: KeyCombo("n", [.command])
        case .newFolder: KeyCombo("n", [.command, .shift])
        case .print: KeyCombo("p", [.command])
        case .searchAllNotes: KeyCombo("l", [.command, .shift])
        case .find: KeyCombo("f", [.command])
        case .findAndReplace: KeyCombo("f", [.command, .shift])
        case .findNext: KeyCombo("g", [.command])
        case .findPrevious: KeyCombo("g", [.command, .shift])
        case .editorOnly: KeyCombo("e", [.command, .shift])
        case .editorAndPreview: KeyCombo("s", [.command, .shift])
        case .previewOnly: KeyCombo("p", [.command, .shift])
        case .sidebar: KeyCombo("d", [.command, .shift])
        case .outline: KeyCombo("o", [.command, .shift])
        case .formatBar: KeyCombo("b", [.command, .shift])
        }
    }

    /// Groups for the menus' order in Settings → Shortcuts.
    static let groups: [(title: String, shortcuts: [AppShortcut])] = [
        ("File", [.newNote, .newFolder, .print]),
        ("Find", [.searchAllNotes, .find, .findAndReplace, .findNext, .findPrevious]),
        ("View", [.editorOnly, .editorAndPreview, .previewOnly, .sidebar, .outline, .formatBar]),
    ]
}

/// Something a shortcut can belong to.
enum ShortcutTarget: Hashable {
    case format(FormatAction)
    case app(AppShortcut)
}

struct ShortcutConflict: LocalizedError, Equatable {
    let combo: KeyCombo
    let usedBy: String
    var errorDescription: String? { "\(combo.display) is already used by \(usedBy)." }
}

/// The app's menu shortcuts (Format menu and `AppShortcut`): defaults plus
/// the user's changes (Settings → Shortcuts), saved in UserDefaults.
@MainActor
final class FormatShortcuts: ObservableObject {
    static let shared = FormatShortcuts(others: {
        [HotKeySettings.shared.shortcut.keyCombo: HotKeySettings.title]
    })
    static let storageKey = "formatShortcuts"
    static let appStorageKey = "appShortcuts"

    /// Standard macOS shortcuts that no QuickNotes shortcut can take.
    static let reserved: [KeyCombo: String] = [
        KeyCombo(",", [.command]): "Settings",
        KeyCombo("q", [.command]): "Quit",
        KeyCombo("w", [.command]): "Close Window",
        KeyCombo("h", [.command]): "Hide",
        KeyCombo("m", [.command]): "Minimize",
        KeyCombo("z", [.command]): "Undo",
        KeyCombo("z", [.command, .shift]): "Redo",
        KeyCombo("x", [.command]): "Cut",
        KeyCombo("c", [.command]): "Copy",
        KeyCombo("v", [.command]): "Paste",
        KeyCombo("a", [.command]): "Select All",
        KeyCombo("3", [.command, .shift]): "Screenshot",
        KeyCombo("4", [.command, .shift]): "Screenshot",
        KeyCombo("5", [.command, .shift]): "Screenshot",
    ]

    @Published private var custom: [FormatAction: KeyCombo] = [:]
    @Published private var customApp: [AppShortcut: KeyCombo] = [:]
    private let defaults: UserDefaults
    /// Shortcuts that can change elsewhere (the global New Note one).
    private let others: () -> [KeyCombo: String]

    init(defaults: UserDefaults = .standard, others: @escaping () -> [KeyCombo: String] = { [:] }) {
        self.defaults = defaults
        self.others = others
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode([String: KeyCombo].self, from: data) {
            custom = Dictionary(uniqueKeysWithValues: saved.compactMap { k, v in FormatAction(rawValue: k).map { ($0, v) } })
        }
        if let data = defaults.data(forKey: Self.appStorageKey),
           let saved = try? JSONDecoder().decode([String: KeyCombo].self, from: data) {
            customApp = Dictionary(uniqueKeysWithValues: saved.compactMap { k, v in AppShortcut(rawValue: k).map { ($0, v) } })
        }
    }

    subscript(shortcut: AppShortcut) -> KeyCombo {
        customApp[shortcut] ?? shortcut.defaultCombo
    }

    func isCustomized(_ shortcut: AppShortcut) -> Bool { customApp[shortcut] != nil }

    func set(_ combo: KeyCombo, for shortcut: AppShortcut) throws {
        if let name = usage(of: combo, except: .app(shortcut)) { throw ShortcutConflict(combo: combo, usedBy: name) }
        customApp[shortcut] = combo == shortcut.defaultCombo ? nil : combo
        save()
    }

    func reset(_ shortcut: AppShortcut) {
        customApp[shortcut] = nil
        save()
    }

    subscript(action: FormatAction) -> KeyCombo {
        custom[action] ?? action.defaultShortcut
    }

    func isCustomized(_ action: FormatAction) -> Bool { custom[action] != nil }

    /// What already uses `combo` (other than `target`), if anything.
    func usage(of combo: KeyCombo, except target: ShortcutTarget? = nil) -> String? {
        if let other = FormatAction.allCases.first(where: { .format($0) != target && self[$0] == combo }) {
            return other.title
        }
        if let other = AppShortcut.allCases.first(where: { .app($0) != target && self[$0] == combo }) {
            return other.title
        }
        return Self.reserved[combo] ?? others()[combo]
    }

    func set(_ combo: KeyCombo, for action: FormatAction) throws {
        if let name = usage(of: combo, except: .format(action)) { throw ShortcutConflict(combo: combo, usedBy: name) }
        custom[action] = combo == action.defaultShortcut ? nil : combo
        save()
    }

    func reset(_ action: FormatAction) {
        custom[action] = nil
        save()
    }

    func resetAll() {
        custom = [:]
        customApp = [:]
        save()
    }

    private func save() {
        let raw = Dictionary(uniqueKeysWithValues: custom.map { ($0.key.rawValue, $0.value) })
        defaults.set(try? JSONEncoder().encode(raw), forKey: Self.storageKey)
        let app = Dictionary(uniqueKeysWithValues: customApp.map { ($0.key.rawValue, $0.value) })
        defaults.set(try? JSONEncoder().encode(app), forKey: Self.appStorageKey)
    }
}
