import Foundation
import Testing
@testable import QuickNotes

struct NoteDateFormatTests {
    /// 3 April 2026, local time (so day/month can't be confused).
    private let date = Calendar.current.date(from: DateComponents(year: 2026, month: 4, day: 3, hour: 12))!

    @Test func monthFirst() {
        #expect(NoteDateFormat.monthFirst.string(from: date) == "04/03/2026")
    }

    @Test func dayFirst() {
        #expect(NoteDateFormat.dayFirst.string(from: date) == "03/04/2026")
    }

    @Test func systemUsesTheUsersLocaleStyle() {
        let expected = date.formatted(date: .long, time: .omitted)
        #expect(NoteDateFormat.system.string(from: date) == expected)
    }

    @Test func everyFormatHasAPickerTitle() {
        #expect(NoteDateFormat.allCases.map(\.title) == ["System", "MM/DD/YYYY", "DD/MM/YYYY"])
    }

    @Test func formattingIsCheapEnoughForEveryRowOnEveryRedraw() {
        let date = Date()
        let t = PerfClock.best { for _ in 0..<200 { _ = NoteDateFormat.dayFirst.string(from: date) } }
        PerfClock.report("sidebar dates, 200 rows DD/MM/YYYY: \(PerfClock.ms(t))")
        #expect(t < 0.002, "200 rows took \(PerfClock.ms(t))")
    }
}
