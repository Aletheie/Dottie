import Testing
@testable import Dottie

struct AgeTests {
    private static let minute = 60.0
    private static let hour = 3_600.0
    private static let day = 86_400.0

    private static let ages: [(seconds: Double, text: String)] = [
        (seconds: -500, text: "1 min"),
        (seconds: 0, text: "1 min"),
        (seconds: 90, text: "2 min"),
        (seconds: 59 * minute, text: "59 min"),
        (seconds: 59.6 * minute, text: "1 h"),
        (seconds: 5.4 * hour, text: "5 h"),
        (seconds: 47 * hour, text: "47 h"),
        (seconds: 48 * hour, text: "2 d"),
        (seconds: 13 * day, text: "13 d"),
        (seconds: 14 * day, text: "2 wk"),
        (seconds: 59 * day, text: "8 wk"),
        (seconds: 60 * day, text: "2 mo"),
        (seconds: 365 * day, text: "12 mo"),
    ]

    @Test(arguments: ages)
    func ageIsRoundedToTheUnitThatFits(seconds: Double, text: String) {
        #expect(Age.text(seconds: seconds) == text)
    }

    private static let waits: [(hours: Double, dots: Int)] = [
        (hours: 0.9, dots: 1),
        (hours: 1, dots: 2),
        (hours: 3.9, dots: 2),
        (hours: 4, dots: 3),
        (hours: 23, dots: 3),
        (hours: 24, dots: 4),
        (hours: 71, dots: 4),
        (hours: 72, dots: 5),
        (hours: 167, dots: 5),
        (hours: 168, dots: 6),
    ]

    @Test(arguments: waits)
    func longerWaitsShowMoreDots(hours: Double, dots: Int) {
        #expect(Age.pips(from: Fixtures.ago(hours: hours), to: Fixtures.now) == dots)
    }
}
