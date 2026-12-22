import Foundation
import Testing
@testable import Dottie

struct ClockTimeTests {
    private func clockText(_ time: String, seenAt now: String) throws -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        return ClockTime.text(
            for: try Date(time, strategy: .iso8601),
            relativeTo: try Date(now, strategy: .iso8601),
            calendar: calendar
        )
    }

    @Test(arguments: [("2026-12-04T09:05:00+09:00", "09:05"), ("2026-12-04T00:00:00+09:00", "00:00")])
    func todayShowsTheTimeOnly(time: String, text: String) throws {
        #expect(try clockText(time, seenAt: "2026-12-04T18:00:00+09:00") == text)
    }

    @Test func anotherDayShowsTheDateToo() throws {
        #expect(try clockText("2026-12-03T17:41:00+09:00", seenAt: "2026-12-04T08:00:00+09:00") == "3 Dec, 17:41")
    }
}
