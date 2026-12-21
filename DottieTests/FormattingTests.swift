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

@Suite("Shortened text")
struct ShortenedTests {
    @Test func shortTextStaysAsItIs() {
        #expect("Short title".shortened(to: 56) == "Short title")
        #expect(String(repeating: "x", count: 56).shortened(to: 56).count == 56)
    }

    @Test func longTextEndsInAnEllipsisWithinTheLimit() {
        let cut = String(repeating: "word ", count: 30).shortened(to: 56)
        #expect(cut.count <= 56)
        #expect(cut.hasSuffix("word…"))
    }
}

@Suite("Organization filter")
struct SearchQueryTests {
    @Test func noScopeLeavesTheSearchesAsWritten() {
        let queries = SearchQueries()
        #expect(queries.direct == "is:open is:pr user-review-requested:@me archived:false sort:updated-desc")
        #expect(queries.anyone == "is:open is:pr review-requested:@me archived:false sort:updated-desc")
        #expect(queries.mine == "is:open is:pr author:@me archived:false sort:updated-desc")
        #expect(queries.assigned == "is:open is:issue assignee:@me archived:false sort:updated-desc")
        #expect(queries.created == "is:open is:issue author:@me archived:false sort:updated-desc")
        #expect(queries.mentionsInPullRequests == "is:open is:pr mentions:@me archived:false sort:updated-desc")
        #expect(queries.mentionsInIssues == "is:open is:issue mentions:@me archived:false sort:updated-desc")
        #expect(queries.reviewed == "is:open is:pr reviewed-by:@me -author:@me archived:false sort:updated-desc")
        #expect(queries.involved == "is:open is:pr involves:@me -author:@me archived:false sort:updated-desc")
        #expect(queries.talked == "is:open is:issue commenter:@me -author:@me -assignee:@me archived:false sort:updated-desc")
        #expect(queries.merged == "is:pr is:merged author:@me archived:false sort:updated-desc")
        #expect(OwnerScope.all.summary == "All organizations")
    }

    @Test func oneOrganizationAddsOneQualifierToEverySearch() {
        let scope = OwnerScope(owners: [RepositoryOwner(login: "acme")])
        let queries = SearchQueries(scope: scope)
        #expect(queries.mine == "is:open is:pr author:@me archived:false org:acme sort:updated-desc")
        let all = [
            queries.direct, queries.anyone, queries.mine, queries.assigned, queries.created,
            queries.mentionsInPullRequests, queries.mentionsInIssues, queries.reviewed, queries.involved,
            queries.talked, queries.merged,
        ]
        #expect(all.allSatisfy { $0.contains(" org:acme ") && $0.hasSuffix("sort:updated-desc") })
        #expect(scope.summary == "Only acme")
    }

    @Test func personalAccountUsesTheUserQualifier() {
        let scope = OwnerScope(owners: [
            RepositoryOwner(login: "acme"),
            RepositoryOwner(login: "globex"),
            RepositoryOwner(login: "anna-test", isPersonal: true),
        ])
        #expect(SearchQueries(scope: scope).assigned
            == "is:open is:issue assignee:@me archived:false org:acme org:globex user:anna-test sort:updated-desc")
        #expect(scope.summary == "Only acme, globex, anna-test")
    }

    @Test func loginThatIsNotALoginIsRefused() {
        let scope = OwnerScope(owners: [RepositoryOwner(login: "acme is:closed"), RepositoryOwner(login: "")])
        #expect(SearchQueries(scope: scope).mine == SearchQueries().mine)
    }
}

@Suite("Filter")
struct FilterTests {
    let item = BoardItem(
        id: "x", kind: .ready, title: "Fix the Login flow", repo: "acme/app",
        number: 128, author: "bob", since: Fixtures.now
    )

    @Test(arguments: ["", "  ", "login", "ACME", "#128", "128", "bob", "acme/app"])
    func matches(query: String) {
        #expect(item.matches(filter: query))
    }

    @Test(arguments: ["carol", "#129", "logout"])
    func doesNotMatch(query: String) {
        #expect(!item.matches(filter: query))
    }
}

@Suite("Titles")
struct TitlePartsTests {
    static let cases: [(title: String, scope: String?, subject: String)] = [
        (title: "feat(console): add the Store filters menu", scope: "console", subject: "Add the Store filters menu"),
        (title: "fix: add rel=\"nofollow\" to links", scope: nil, subject: "Add rel=\"nofollow\" to links"),
        (title: "chore(console): remove the old onboarding flag", scope: "console", subject: "Remove the old onboarding flag"),
        (title: "Feat(API)!: drop the v1 endpoints", scope: "API", subject: "Drop the v1 endpoints"),
        (title: "  docs:   explain the ranking  ", scope: nil, subject: "Explain the ranking"),
        // A first word that looks like a name keeps its case.
        (title: "test: e2e runs against staging", scope: nil, subject: "e2e runs against staging"),
        (title: "fix(ios): iOS 27 crash on launch", scope: "ios", subject: "iOS 27 crash on launch"),
        (title: "chore: rel=canonical on every page", scope: nil, subject: "rel=canonical on every page"),
    ]

    @Test(arguments: cases)
    func prefixIsTakenApart(title: String, scope: String?, subject: String) {
        let parts = TitleParts(title)
        #expect(parts.scope == scope)
        #expect(parts.subject == subject)
    }

    static let untouched = [
        "Release 2.8.1",
        "Search misses products with accents in their name",
        "Note: this is not a prefix",
        "WIP: streaming export",
        "feat:",
        "feat(console):",
        "fix:no space after the colon",
        "",
    ]

    @Test(arguments: untouched)
    func otherTitlesStayAsTheyAre(title: String) {
        let parts = TitleParts(title)
        #expect(parts.scope == nil)
        #expect(parts.subject == title)
    }

    @Test func emptyBracketsAreNoScope() {
        let parts = TitleParts("fix(): handle an empty cart")
        #expect(parts.scope == nil)
        #expect(parts.subject == "Handle an empty cart")
    }

    @Test func placeNamesTheScope() {
        var item = Fixtures.board().item(withID: "A")
        item?.title = "feat(console): add the filters menu"
        #expect(item?.origin == item.map { "\($0.reference) · console" })
        item?.title = "Add the filters menu"
        #expect(item?.origin == item?.reference)
    }
}

@Suite("Dots")
struct DotTests {
    @Test(arguments: 0...9)
    func everyDigitFitsTheBoard(digit: Int) {
        let cells = DotDigits.cells(of: digit)
        #expect(!cells.isEmpty)
        #expect(cells.allSatisfy { (0..<DotDigits.columns).contains($0.column) && (0..<DotDigits.rows).contains($0.row) })
        #expect(cells.contains { $0.row == 0 })
        #expect(cells.contains { $0.row == DotDigits.rows - 1 })
    }

    @Test func digitsDifferFromEachOther() {
        let shapes = Set((0...9).map { Set(DotDigits.cells(of: $0)) })
        #expect(shapes.count == 10)
        #expect(DotDigits.cells(of: 10).isEmpty)
        #expect(DotDigits.cells(of: -1).isEmpty)
    }

    @Test func numbersAreSetDigitByDigit() {
        #expect(DotDigits.digits(of: 0) == [0])
        #expect(DotDigits.digits(of: 7) == [7])
        #expect(DotDigits.digits(of: 120) == [1, 2, 0])
        #expect(DotDigits.digits(of: -45) == [4, 5])
    }
}
