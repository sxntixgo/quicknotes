import AppKit
import Carbon
import Combine

/// A global keyboard shortcut, stored with Carbon key code/modifiers.
struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var carbonModifiers: UInt32
    var keyName: String

    /// ⇧⌘Y, the shortcut macOS itself uses for "Make New Sticky Note".
    static let `default` = Shortcut(
        keyCode: UInt32(kVK_ANSI_Y),
        carbonModifiers: UInt32(cmdKey | shiftKey),
        keyName: "Y"
    )

    /// The default before QuickNotes settled on ⌘ / ⇧⌘ shortcuts (⌥⇧N).
    static let oldDefault = Shortcut(
        keyCode: UInt32(kVK_ANSI_N),
        carbonModifiers: UInt32(optionKey | shiftKey),
        keyName: "N"
    )

    /// The same keys as an in-app shortcut, for conflict checks.
    var keyCombo: KeyCombo {
        var mods: KeyCombo.Modifiers = []
        if carbonModifiers & UInt32(cmdKey) != 0 { mods.insert(.command) }
        if carbonModifiers & UInt32(shiftKey) != 0 { mods.insert(.shift) }
        if carbonModifiers & UInt32(optionKey) != 0 { mods.insert(.option) }
        if carbonModifiers & UInt32(controlKey) != 0 { mods.insert(.control) }
        return KeyCombo(keyName, mods)
    }

    var display: String {
        var s = ""
        if carbonModifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + keyName
    }

    /// Builds a shortcut from a key press. Requires ⌘, ⌥ or ⌃ so plain
    /// typing can't become a global shortcut.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard !flags.intersection([.command, .option, .control]).isEmpty else { return nil }
        var mods: UInt32 = 0
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        self.init(keyCode: UInt32(event.keyCode), carbonModifiers: mods, keyName: Self.name(for: event))
    }

    init(keyCode: UInt32, carbonModifiers: UInt32, keyName: String) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
        self.keyName = keyName
    }

    private static func name(for event: NSEvent) -> String {
        switch Int(event.keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        default: break
        }
        if let special = event.specialKey, let n = functionKeyNumber(special) { return "F\(n)" }
        let chars = event.charactersIgnoringModifiers?.uppercased() ?? ""
        return chars.isEmpty || chars.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
            ? "Key \(event.keyCode)" : chars
    }

    private static func functionKeyNumber(_ key: NSEvent.SpecialKey) -> Int? {
        let base = NSEvent.SpecialKey.f1.rawValue
        let n = key.rawValue - base + 1
        return (1...20).contains(n) ? n : nil
    }
}

/// The user's global "new note" shortcut: persisted, and kept registered.
@MainActor
final class HotKeySettings: ObservableObject {
    static let shared = HotKeySettings()
    static let title = "New Note (from any app)"
    private static let defaultsKey = "globalShortcut"
    private let defaults: UserDefaults

    @Published private(set) var shortcut: Shortcut
    /// Set when registration failed (shortcut taken by another app).
    @Published private(set) var registrationFailed = false

    /// What the shortcut does; set by AppDelegate at launch.
    var action: (() -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode(Shortcut.self, from: data),
           saved != .oldDefault {
            shortcut = saved
        } else {
            shortcut = .default
        }
    }

    func update(_ new: Shortcut) {
        shortcut = new
        if let data = try? JSONEncoder().encode(new) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
        activate()
    }

    func resetToDefault() { update(.default) }

    /// (Re)registers the current shortcut.
    func activate() {
        GlobalHotKeyManager.shared.unregisterAll()
        // UI tests only register one when a test asks for it.
        guard !UITestSupport.isActive || UITestSupport.usesGlobalShortcut else { return }
        registrationFailed = !GlobalHotKeyManager.shared.register(
            keyCode: shortcut.keyCode,
            modifiers: shortcut.carbonModifiers
        ) { [weak self] in
            DispatchQueue.main.async { self?.action?() }
        }
    }

    /// Stops the shortcut firing while the user is recording a new one.
    func suspend() {
        GlobalHotKeyManager.shared.unregisterAll()
    }
}
