import AppKit

/// Checks GitHub Releases for a newer QuickNotes and offers to open its
/// download page. It never downloads or installs anything itself.
@MainActor
final class UpdateChecker {
    static let releasesURL = URL(string: "https://api.github.com/repos/sxntixgo/quicknotes/releases/latest")!
    static let automaticKey = "checkForUpdatesAutomatically"
    private static let lastCheckKey = "lastUpdateCheck"

    struct Release: Equatable {
        let version: String
        let page: URL
    }

    enum Outcome: Equatable {
        case available(Release)
        case upToDate
        case failed(String)
    }

    typealias Fetch = (URL) async throws -> (Data, HTTPURLResponse)

    static let shared = UpdateChecker(
        currentVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    ) { url in
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }

    let currentVersion: String
    private let fetch: Fetch

    init(currentVersion: String, fetch: @escaping Fetch) {
        self.currentVersion = currentVersion
        self.fetch = fetch
    }

    func check() async -> Outcome {
        do {
            let (data, response) = try await fetch(Self.releasesURL)
            guard response.statusCode == 200 else {
                return .failed("The update server answered with error \(response.statusCode).")
            }
            struct Payload: Decodable { let tag_name: String; let html_url: String }
            let payload = try JSONDecoder().decode(Payload.self, from: data)
            guard let page = URL(string: payload.html_url), page.scheme == "https" else {
                return .failed("The update server sent an invalid download page.")
            }
            return Self.isNewer(payload.tag_name, than: currentVersion)
                ? .available(Release(version: payload.tag_name, page: page))
                : .upToDate
        } catch let error as DecodingError {
            return .failed("The update server sent an unexpected answer. (\(error.localizedDescription))")
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    /// "v1.2" vs "1.0": numeric parts compared in order; pre-release tags
    /// ("1.0-beta") and anything unparsable never count as newer.
    nonisolated static func isNewer(_ remote: String, than local: String) -> Bool {
        func parts(_ v: String) -> [Int]? {
            let s = v.hasPrefix("v") || v.hasPrefix("V") ? String(v.dropFirst()) : v
            let p = s.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
            guard !p.isEmpty, p.allSatisfy({ $0 != nil }) else { return nil }
            return p.map { $0! }
        }
        guard let r = parts(remote), let l = parts(local) else { return false }
        for i in 0..<max(r.count, l.count) {
            let a = i < r.count ? r[i] : 0, b = i < l.count ? l[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    // MARK: Automatic checks

    static func isAutomaticCheckDue(defaults: UserDefaults = .standard, now: Date = Date()) -> Bool {
        guard defaults.object(forKey: automaticKey) as? Bool ?? true else { return false }
        guard let last = defaults.object(forKey: lastCheckKey) as? Date else { return true }
        return now.timeIntervalSince(last) >= 24 * 3600
    }

    static func recordCheck(defaults: UserDefaults = .standard, at date: Date = Date()) {
        defaults.set(date, forKey: lastCheckKey)
    }

    /// At launch: checks once a day if enabled; only speaks up when there's
    /// a newer version.
    func checkAutomatically() {
        guard Self.isAutomaticCheckDue() else { return }
        Task {
            let outcome = await check()
            Self.recordCheck()
            if case .available = outcome { present(outcome) }
        }
    }

    /// Check for Updates… in the menus: always reports the result.
    func checkNow() {
        Task {
            let outcome = await check()
            Self.recordCheck()
            present(outcome)
        }
    }

    private func present(_ outcome: Outcome) {
        let alert = NSAlert()
        switch outcome {
        case .available(let release):
            alert.messageText = "A new version of QuickNotes is available"
            alert.informativeText = "QuickNotes \(release.version) is out. You have \(currentVersion). Download it from the release page and replace the app in Applications."
            alert.addButton(withTitle: "Open Download Page")
            alert.addButton(withTitle: "Later")
            NSApp.activate()
            if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(release.page) }
        case .upToDate:
            alert.messageText = "QuickNotes is up to date"
            alert.informativeText = "You have the latest version (\(currentVersion))."
            alert.runModal()
        case .failed(let reason):
            alert.alertStyle = .warning
            alert.messageText = "Couldn’t check for updates"
            alert.informativeText = reason
            alert.runModal()
        }
    }
}
