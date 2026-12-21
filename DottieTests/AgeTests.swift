import Foundation
import Testing
@testable import Dottie

@Suite("Ages")
struct AgeTests {
    static let minute = 60.0
    static let hour = 3_600.0
    static let day = 86_400.0

    static let cases: [(seconds: Double, expected: String)] = [
        (seconds: 0, expected: "1 min"),
        (seconds: 20, expected: "1 min"),
        (seconds: 90, expected: "2 min"),
        (seconds: 59 * minute, expected: "59 min"),
        (seconds: 59.6 * minute, expected: "1 h"),
        (seconds: 60 * minute, expected: "1 h"),
        (seconds: 5.4 * hour, expected: "5 h"),
        (seconds: 47 * hour, expected: "47 h"),
        (seconds: 48 * hour, expected: "2 d"),
        (seconds: 3 * day, expected: "3 d"),
        (seconds: 13 * day, expected: "13 d"),
        (seconds: 14 * day, expected: "2 wk"),
        (seconds: 59 * day, expected: "8 wk"),
        (seconds: 60 * day, expected: "2 mo"),
        (seconds: 365 * day, expected: "12 mo"),
        (seconds: -500, expected: "1 min"),
    ]

    @Test(arguments: cases)
    func formatsSeconds(seconds: Double, expected: String) {
        #expect(Age.text(seconds: seconds) == expected)
    }

    @Test func waitingTextUsesThePrefixOfItsSection() {
        func item(_ kind: SectionKind) -> BoardItem {
            BoardItem(id: "x", kind: kind, title: "t", repo: "acme/app", number: 1, author: "bob", since: Fixtures.ago(days: 3))
        }
        #expect(item(.reviewDirect).waitingText(now: Fixtures.now) == "waiting 3 d")
        #expect(item(.reviewTeam).waitingText(now: Fixtures.now) == "waiting 3 d")
        #expect(item(.mentions).waitingText(now: Fixtures.now) == "waiting 3 d")
        #expect(item(.withReviewers).waitingText(now: Fixtures.now) == "idle 3 d")
        #expect(item(.ready).waitingText(now: Fixtures.now) == "3 d")
        #expect(item(.assigned).waitingText(now: Fixtures.now) == "3 d")
    }

    @Test func ageComesApartIntoNumberAndUnit() {
        let parts = Age.parts(seconds: 30 * Self.hour)
        #expect(parts.value == 30)
        #expect(parts.unit == "h")
        #expect(Age.parts(seconds: 0).value == 1)
        #expect(Age.parts(seconds: 0).unit == "min")
    }

    static let waits: [(hours: Double, pips: Int)] = [
        (hours: -3, pips: 1),
        (hours: 0, pips: 1),
        (hours: 0.9, pips: 1),
        (hours: 1, pips: 2),
        (hours: 3.9, pips: 2),
        (hours: 4, pips: 3),
        (hours: 23, pips: 3),
        (hours: 24, pips: 4),
        (hours: 71, pips: 4),
        (hours: 72, pips: 5),
        (hours: 167, pips: 5),
        (hours: 168, pips: 6),
        (hours: 5_000, pips: 6),
    ]

    @Test(arguments: waits)
    func longerWaitsShowMoreDots(hours: Double, pips: Int) {
        let start = Fixtures.now.addingTimeInterval(-hours * Self.hour)
        #expect(Age.pips(from: start, to: Fixtures.now) == pips)
    }
}
