import SwiftUI
import AppKit

/// Asks for a folder and adds it as a vault.
@MainActor
enum VaultPicker {
    static func addVault(_ vaults: VaultStore) throws {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Add Vault"
        panel.message = "Choose a folder for your notes. Its subfolders become folders in the sidebar."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try vaults.add(url)
    }
}

/// The vault switcher at the top of the sidebar.
struct VaultSwitcher: View {
    @ObservedObject var vaults: VaultStore
    @Environment(\.openSettings) private var openSettings
    @State private var error: String?

    var body: some View {
        Menu {
            Picker("Vault", selection: Binding(get: { vaults.activeID }, set: { id in
                perform { try vaults.activate(id) }
            })) {
                ForEach(vaults.vaults) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button("Add Vault…") { perform { try VaultPicker.addVault(vaults) } }
            Button("Manage Vaults…") { openSettings() }
        } label: {
            Label(vaults.active.name, systemImage: "archivebox")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Switch vault")
        .accessibilityIdentifier("vaultSwitcher")
        .alert("Couldn’t Open Vault", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: {
            Text(error ?? "")
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
}

/// Settings → General: the list of vaults.
struct VaultSettings: View {
    @ObservedObject var vaults: VaultStore
    @State private var selection: UUID?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Vaults").font(.headline)
            Text("Each vault is a root folder of notes; its subfolders are the sidebar's folders. Removing a vault doesn't delete any files.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            List(selection: $selection) {
                ForEach(vaults.vaults) { vault in
                    HStack {
                        Image(systemName: vault.id == vaults.activeID ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(vault.id == vaults.activeID ? Color.accentColor : .secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            TextField("Name", text: Binding(get: { vault.name }, set: { name in
                                perform { try vaults.rename(vault.id, to: name) }
                            }))
                            .textFieldStyle(.plain)
                            Text(vault.path)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    .tag(vault.id)
                    .contextMenu {
                        Button("Open") { perform { try vaults.activate(vault.id) } }
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: vault.path)])
                        }
                    }
                }
            }
            .frame(height: 140)
            .accessibilityIdentifier("vaultList")
            HStack {
                Button("Add Vault…") { perform { try VaultPicker.addVault(vaults) } }
                    .accessibilityIdentifier("addVault")
                Button("Remove") {
                    if let selection { vaults.remove(selection) }
                }
                .disabled(selection.map { id in vaults.vaults.first { $0.id == id }?.isBuiltIn ?? true } ?? true)
                Spacer()
                Button("Open") { if let selection { perform { try vaults.activate(selection) } } }
                    .disabled(selection == nil || selection == vaults.activeID)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action(); error = nil } catch { self.error = error.localizedDescription }
    }
}
