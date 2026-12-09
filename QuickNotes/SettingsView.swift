import SwiftUI
import AppKit

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("General", systemImage: "gearshape") }
            ShortcutSettingsView()
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
            StyleSettingsView(styles: .shared)
                .tabItem { Label("Styles", systemImage: "paintpalette") }
        }
    }
}

/// Every menu shortcut: click one, press a new combination.
private struct ShortcutSettingsView: View {
    @ObservedObject private var shortcuts = FormatShortcuts.shared
    @State private var recording: ShortcutTarget?
    @State private var monitor: Any?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Click a shortcut, then press the new keys. Esc cancels.")
                .font(.callout)
                .foregroundStyle(.secondary)
            GlobalShortcutRow()
            List {
                ForEach(AppShortcut.groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.shortcuts) { shortcut in
                            row(.app(shortcut), title: shortcut.title, combo: shortcuts[shortcut],
                                defaultCombo: shortcut.defaultCombo, isCustomized: shortcuts.isCustomized(shortcut),
                                id: "shortcut.app.\(shortcut.rawValue)")
                        }
                    }
                }
                Section("Format") {
                    ForEach(FormatAction.allCases) { action in
                        row(.format(action), title: action.title, combo: shortcuts[action],
                            defaultCombo: action.defaultShortcut, isCustomized: shortcuts.isCustomized(action),
                            id: "shortcut.\(action.rawValue)")
                    }
                }
            }
            .frame(height: 420)
            HStack {
                if let message {
                    Text(message).font(.caption).foregroundStyle(.red)
                }
                Spacer()
                Button("Reset All") { shortcuts.resetAll() }
            }
        }
        .padding(20)
        .frame(width: 480)
        .onDisappear { stop() }
    }

    private func row(_ target: ShortcutTarget, title: String, combo: KeyCombo, defaultCombo: KeyCombo,
                     isCustomized: Bool, id: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            if isCustomized {
                Button {
                    switch target {
                    case .format(let action): shortcuts.reset(action)
                    case .app(let shortcut): shortcuts.reset(shortcut)
                    }
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .buttonStyle(.borderless)
                .help("Reset to \(defaultCombo.display)")
            }
            Button(recording == target ? "Press keys…" : combo.display) {
                recording == target ? stop() : start(target)
            }
            .frame(minWidth: 110)
            .accessibilityIdentifier(id)
        }
    }

    private func start(_ target: ShortcutTarget) {
        stop()
        recording = target
        message = nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Esc
                stop()
            } else if let combo = KeyCombo(event: event) {
                do {
                    switch target {
                    case .format(let action): try shortcuts.set(combo, for: action)
                    case .app(let shortcut): try shortcuts.set(combo, for: shortcut)
                    }
                    stop()
                } catch {
                    message = error.localizedDescription
                }
            } else {
                message = "Shortcuts need ⌘ plus a key (⇧ is optional)."
            }
            return nil // swallow the key while recording
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = nil
    }
}

private struct GeneralSettingsView: View {
    @EnvironmentObject var store: NoteStore
    @AppStorage(NoteDateFormat.storageKey) private var dateFormat: NoteDateFormat = .system
    @AppStorage(NoteDateFormat.showKey) private var showDates = true
    @AppStorage(EditorChrome.showFormatBarKey) private var showFormatBar = EditorChrome.showFormatBarDefault
    @AppStorage(EditorChrome.showSettingsButtonKey) private var showSettingsButton = EditorChrome.showSettingsButtonDefault
    @AppStorage(EditorChrome.showPrintButtonKey) private var showPrintButton = EditorChrome.showPrintButtonDefault
    @AppStorage(UpdateChecker.automaticKey) private var checkForUpdates = true

    var body: some View {
        Form {
            VaultSettings(vaults: .shared)

            Divider().padding(.vertical, 8)

            Toggle("Show dates in the notes list", isOn: $showDates)
                .accessibilityIdentifier("showDatesToggle")
            Picker("Date format", selection: $dateFormat) {
                ForEach(NoteDateFormat.allCases) { Text($0.title).tag($0) }
            }
            .disabled(!showDates)
            .accessibilityIdentifier("dateFormatPicker")

            Divider().padding(.vertical, 8)

            Toggle("Show formatting bar in the toolbar", isOn: $showFormatBar)
                .accessibilityIdentifier("showFormatBarToggle")
            Toggle("Show Settings button in the toolbar", isOn: $showSettingsButton)
                .accessibilityIdentifier("showSettingsButtonToggle")
            Toggle("Show Print button in the toolbar", isOn: $showPrintButton)
                .accessibilityIdentifier("showPrintButtonToggle")

            Divider().padding(.vertical, 8)

            HStack {
                Toggle("Check for updates automatically", isOn: $checkForUpdates)
                Spacer()
                Button("Check Now") { UpdateChecker.shared.checkNow() }
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

/// The global New Note shortcut: click, then press a key combination.
/// Esc cancels. A combination QuickNotes already uses is refused.
private struct GlobalShortcutRow: View {
    @ObservedObject private var hotKey = HotKeySettings.shared
    @State private var monitor: Any?
    @State private var message: String?

    private var isRecording: Bool { monitor != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(HotKeySettings.title)
                Spacer()
                if hotKey.shortcut != .default {
                    Button {
                        hotKey.resetToDefault()
                        message = nil
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .buttonStyle(.borderless)
                    .help("Reset to \(Shortcut.default.display)")
                }
                Button(isRecording ? "Press keys…" : hotKey.shortcut.display) {
                    isRecording ? stop() : start()
                }
                .frame(minWidth: 110)
                .accessibilityIdentifier("shortcut.globalNewNote")
            }
            .padding(.horizontal, 10)
            if let message {
                Text(message).font(.caption).foregroundStyle(.red)
            } else if hotKey.registrationFailed {
                Text("\(hotKey.shortcut.display) is already used by another app. Pick a different shortcut.")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        hotKey.suspend()
        message = nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Esc
                stop()
            } else if let shortcut = Shortcut(event: event) {
                if let name = FormatShortcuts.shared.usage(of: shortcut.keyCombo) {
                    message = "\(shortcut.display) is already used by \(name)."
                } else {
                    hotKey.update(shortcut)
                    removeMonitor()
                }
            } else {
                message = "Shortcuts need ⌘ plus a key (⇧ is optional)."
            }
            return nil // swallow the key press while recording
        }
    }

    private func stop() {
        guard isRecording else { return }
        removeMonitor()
        hotKey.activate()
    }

    private func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
