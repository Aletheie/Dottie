import Testing
@testable import Dottie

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
