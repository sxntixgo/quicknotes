import Foundation

nonisolated struct Note: Identifiable, Hashable, Sendable {
    /// The file URL on disk is used as the identity.
    let id: URL
    var title: String
    var modifiedDate: Date
}

/// A subfolder of the notes folder, shown as a project in the sidebar.
struct NoteFolder: Identifiable, Hashable {
    let id: URL
    var name: String
    var notes: [Note]
}

/// How dates under note names are shown (Settings → Dates).
enum NoteDateFormat: String, CaseIterable, Identifiable {
    case system, monthFirst, dayFirst

    static let storageKey = "noteDateFormat"
    /// Whether the notes list shows dates at all.
    static let showKey = "showNoteDates"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .monthFirst: "MM/DD/YYYY"
        case .dayFirst: "DD/MM/YYYY"
        }
    }

    func string(from date: Date) -> String {
        switch self {
        case .system: date.formatted(date: .long, time: .omitted)
        case .monthFirst: Self.monthFirstFormatter.string(from: date)
        case .dayFirst: Self.dayFirstFormatter.string(from: date)
        }
    }

    // Formatters are slow to create, so each is made once.
    private static let monthFirstFormatter = fixed("MM/dd/yyyy")
    private static let dayFirstFormatter = fixed("dd/MM/yyyy")

    private static func fixed(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }
}
