import Foundation
import Testing
@testable import QuickNotes

/// Checking GitHub Releases for a newer version (no installing).
@MainActor
struct UpdateCheckerTests {
    @Test(arguments: [
        ("v1.1", "1.0", true), ("1.0.1", "1.0", true), ("v2.0", "1.9.9", true), ("1.10", "1.9", true),
        ("v1.0", "1.0", false), ("1.0.0", "1.0", false), ("0.9", "1.0", false), ("v1.0-beta", "1.0", false),
        ("garbage", "1.0", false),
    ])
    func comparesVersions(_ remote: String, _ local: String, _ newer: Bool) {
        #expect(UpdateChecker.isNewer(remote, than: local) == newer)
    }

    nonisolated private static let releaseJSON = Data(#"""
    {"tag_name":"v1.2","name":"QuickNotes 1.2","html_url":"https://github.com/sxntixgo/quicknotes/releases/tag/v1.2","draft":false,"prerelease":false}
    """#.utf8)

    private func checker(status: Int = 200, body: Data = releaseJSON, error: Error? = nil, version: String = "1.0") -> UpdateChecker {
        UpdateChecker(currentVersion: version) { url in
            if let error { throw error }
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (body, response)
        }
    }

    @Test func reportsANewerRelease() async {
        let outcome = await checker().check()
        guard case .available(let release) = outcome else { Issue.record("got \(outcome)"); return }
        #expect(release.version == "v1.2")
        #expect(release.page.absoluteString == "https://github.com/sxntixgo/quicknotes/releases/tag/v1.2")
    }

    @Test func reportsUpToDate() async {
        #expect(await checker(version: "1.2").check() == .upToDate)
    }

    @Test func notFoundIsAFailure() async {
        // A private repository answers 404 without a login.
        guard case .failed = await checker(status: 404, body: Data("{}".utf8)).check() else {
            Issue.record("expected a failure"); return
        }
    }

    @Test func networkErrorsAndBadJSONAreFailures() async {
        guard case .failed = await checker(error: URLError(.notConnectedToInternet)).check() else {
            Issue.record("expected a failure"); return
        }
        guard case .failed = await checker(body: Data("not json".utf8)).check() else {
            Issue.record("expected a failure"); return
        }
    }

    @Test func onlyHTTPSReleasePagesAreAccepted() async {
        let body = Data(#"{"tag_name":"v9","html_url":"javascript:alert(1)"}"#.utf8)
        guard case .failed = await checker(body: body).check() else { Issue.record("expected a failure"); return }
    }

    @Test func automaticChecksRunAtMostDaily() throws {
        let defaults = try #require(UserDefaults(suiteName: "qn-updates-\(UUID().uuidString)"))
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(UpdateChecker.isAutomaticCheckDue(defaults: defaults, now: now))
        UpdateChecker.recordCheck(defaults: defaults, at: now)
        #expect(!UpdateChecker.isAutomaticCheckDue(defaults: defaults, now: now.addingTimeInterval(23 * 3600)))
        #expect(UpdateChecker.isAutomaticCheckDue(defaults: defaults, now: now.addingTimeInterval(25 * 3600)))
        defaults.set(false, forKey: UpdateChecker.automaticKey)
        #expect(!UpdateChecker.isAutomaticCheckDue(defaults: defaults, now: now.addingTimeInterval(48 * 3600)))
    }
}
