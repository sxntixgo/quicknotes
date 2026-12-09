import Foundation
import Combine

/// A root folder of notes. The built-in vault is the app's own folder;
/// others are folders the user chose, reopened through security-scoped
/// bookmarks (App Sandbox).
struct Vault: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    /// Nil for the built-in vault.
    var bookmark: Data?
    /// Last known path, for display.
    var path: String

    var isBuiltIn: Bool { bookmark == nil }
}

enum VaultError: LocalizedError, Equatable {
    case emptyName
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .emptyName: "A vault needs a name."
        case .unavailable(let name): "The folder for “\(name)” can’t be opened. It may have been moved or deleted."
        }
    }
}

/// The vaults and which one is open. Switching vaults points `NoteStore`
/// at the vault's folder.
@MainActor
final class VaultStore: ObservableObject {
    /// UI tests keep their seeded notes folder and don't touch saved vaults.
    static let shared = UITestSupport.isActive
        ? VaultStore(notes: .shared, builtInFolder: NoteStore.shared.folderURL,
                     defaults: UserDefaults(suiteName: "qn-uitest-vaults-\(UUID().uuidString)") ?? .standard)
        : VaultStore(notes: .shared, builtInFolder: NoteStore.defaultFolder)

    @Published private(set) var vaults: [Vault]
    @Published private(set) var activeID: UUID

    var active: Vault { vaults.first { $0.id == activeID } ?? vaults[0] }

    private let notes: NoteStore
    private let builtInFolder: URL
    private let defaults: UserDefaults
    private static let vaultsKey = "vaults"
    private static let activeKey = "activeVault"
    /// The chosen folder we hold sandbox access to.
    private var accessed: URL?

    init(notes: NoteStore, builtInFolder: URL, defaults: UserDefaults = .standard) {
        self.notes = notes
        self.builtInFolder = builtInFolder
        self.defaults = defaults
        var saved = defaults.data(forKey: Self.vaultsKey)
            .flatMap { try? JSONDecoder().decode([Vault].self, from: $0) } ?? []
        var builtIn = saved.first(where: \.isBuiltIn)
            ?? Vault(id: UUID(), name: "QuickNotes", bookmark: nil, path: builtInFolder.path)
        builtIn.path = builtInFolder.path
        saved.removeAll(where: \.isBuiltIn)
        vaults = [builtIn] + saved
        activeID = builtIn.id
        let wanted = defaults.string(forKey: Self.activeKey).flatMap(UUID.init(uuidString:))
        if let wanted, wanted != builtIn.id, (try? activate(wanted)) != nil { return }
        try? activate(builtIn.id)
    }

    /// Adds `folder` as a vault (or finds it, if it's one already) and opens it.
    func add(_ folder: URL) throws {
        let path = folder.standardizedFileURL.path
        if let existing = vaults.first(where: { $0.path == path }) {
            try activate(existing.id)
            return
        }
        let bookmark = try folder.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        let vault = Vault(id: UUID(), name: folder.lastPathComponent, bookmark: bookmark, path: path)
        vaults.append(vault)
        save()
        do {
            try activate(vault.id)
        } catch {
            vaults.removeAll { $0.id == vault.id }
            save()
            throw error
        }
    }

    /// Opens a vault. If its folder can't be opened, the current vault stays.
    func activate(_ id: UUID) throws {
        guard let index = vaults.firstIndex(where: { $0.id == id }) else { return }
        let vault = vaults[index]
        let folder: URL
        var scoped: URL?
        if let bookmark = vault.bookmark {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope,
                                     relativeTo: nil, bookmarkDataIsStale: &stale)
            else { throw VaultError.unavailable(vault.name) }
            let started = url.startAccessingSecurityScopedResource()
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
                if started { url.stopAccessingSecurityScopedResource() }
                throw VaultError.unavailable(vault.name)
            }
            if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
                vaults[index].bookmark = fresh
            }
            vaults[index].path = url.standardizedFileURL.path
            folder = url
            scoped = started ? url : nil
        } else {
            folder = builtInFolder
        }

        notes.flushPendingSave()
        notes.selectedNoteID = nil
        accessed?.stopAccessingSecurityScopedResource()
        accessed = scoped
        notes.folderURL = folder
        activeID = id
        save()
    }

    /// Forgets a vault (its files stay). The built-in vault can't be removed.
    func remove(_ id: UUID) {
        guard let vault = vaults.first(where: { $0.id == id }), !vault.isBuiltIn else { return }
        if id == activeID { try? activate(vaults[0].id) }
        vaults.removeAll { $0.id == id }
        save()
    }

    func rename(_ id: UUID, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw VaultError.emptyName }
        guard let index = vaults.firstIndex(where: { $0.id == id }) else { return }
        vaults[index].name = trimmed
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(vaults), forKey: Self.vaultsKey)
        defaults.set(activeID.uuidString, forKey: Self.activeKey)
    }
}
