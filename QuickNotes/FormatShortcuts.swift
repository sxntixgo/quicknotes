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

/// QuickNotes's own fixed menu shortcuts. Like the Format defaults they use
/// ⌘key, or ⇧⌘key as the second choice, and never ⌃ or ⌥.
enum AppShortcut: CaseIterable {
    case newNote, newFolder, searchAllNotes, find, findAndReplace, findNext, findPrevious, print
    case editorOnly, editorAndPreview, previewOnly, outline

    var title: String {
        switch self {
        case .newNote: "New Note"
        case .newFolder: "New Folder"
        case .searchAllNotes: "Search All Notes"
        case .find: "Find"
        case .findAndReplace: "Find and Replace"
        case .findNext: "Find Next"
        case .findPrevious: "Find Previous"
        case .print: "Print"
        case .editorOnly: "Editor Only"
        case .editorAndPreview: "Editor and Preview"
        case .previewOnly: "Preview Only"
        case .outline: "Show Outline"
        }
    }

    var combo: KeyCombo {
        switch self {
        case .newNote: KeyCombo("n", [.command])
        case .newFolder: KeyCombo("n", [.command, .shift])
        case .searchAllNotes: KeyCombo("l", [.command, .shift])
        case .find: KeyCombo("f", [.command])
        case .findAndReplace: KeyCombo("f", [.command, .shift])
        case .findNext: KeyCombo("g", [.command])
        case .findPrevious: KeyCombo("g", [.command, .shift])
        case .print: KeyCombo("p", [.command])
        case .editorOnly: KeyCombo("e", [.command, .shift])
        case .editorAndPreview: KeyCombo("s", [.command, .shift])
        case .previewOnly: KeyCombo("p", [.command, .shift])
        case .outline: KeyCombo("o", [.command, .shift])
        }
    }

    var keyboardShortcut: KeyboardShortcut { combo.keyboardShortcut }
}

struct ShortcutConflict: LocalizedError, Equatable {
    let combo: KeyCombo
    let usedBy: String
    var errorDescription: String? { "\(combo.display) is already used by \(usedBy)." }
}

/// The Format menu's shortcuts: defaults plus the user's changes (Settings
/// → Shortcuts), saved in UserDefaults.
@MainActor
final class FormatShortcuts: ObservableObject {
    static let shared = FormatShortcuts(others: {
        [HotKeySettings.shared.shortcut.keyCombo: HotKeySettings.title]
    })
    static let storageKey = "formatShortcuts"

    /// Fixed shortcuts elsewhere in the app (and standard macOS ones) that a
    /// format shortcut can't take.
    static let reserved: [KeyCombo: String] = Dictionary(
        uniqueKeysWithValues: AppShortcut.allCases.map { ($0.combo, $0.title) }
    ).merging([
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
    ]) { app, _ in app }

    @Published private var custom: [FormatAction: KeyCombo] = [:]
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
    }

    subscript(action: FormatAction) -> KeyCombo {
        custom[action] ?? action.defaultShortcut
    }

    func isCustomized(_ action: FormatAction) -> Bool { custom[action] != nil }

    /// What already uses `combo` (other than `action`), if anything.
    func usage(of combo: KeyCombo, except action: FormatAction? = nil) -> String? {
        if let other = FormatAction.allCases.first(where: { $0 != action && self[$0] == combo }) {
            return other.title
        }
        return Self.reserved[combo] ?? others()[combo]
    }

    func set(_ combo: KeyCombo, for action: FormatAction) throws {
        if let name = usage(of: combo, except: action) { throw ShortcutConflict(combo: combo, usedBy: name) }
        custom[action] = combo == action.defaultShortcut ? nil : combo
        save()
    }

    func reset(_ action: FormatAction) {
        custom[action] = nil
        save()
    }

    func resetAll() {
        custom = [:]
        save()
    }

    private func save() {
        let raw = Dictionary(uniqueKeysWithValues: custom.map { ($0.key.rawValue, $0.value) })
        defaults.set(try? JSONEncoder().encode(raw), forKey: Self.storageKey)
    }
}
