import Foundation
import Testing
@testable import Dottie

struct ClockTimeTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Prague")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func todayShowsTheTimeOnly() {
        #expect(ClockTime.text(for: date(4, 9, 5), relativeTo: date(4, 18, 0), calendar: calendar) == "09:05")
        #expect(ClockTime.text(for: date(4, 0, 0), relativeTo: date(4, 18, 0), calendar: calendar) == "00:00")
        #expect(ClockTime.text(for: date(4, 17, 41), relativeTo: date(4, 18, 0), calendar: calendar) == "17:41")
    }

    @Test func anotherDayShowsTheDateToo() {
        #expect(ClockTime.text(for: date(3, 17, 41), relativeTo: date(4, 8, 0), calendar: calendar) == "3 Dec, 17:41")
    }
}
