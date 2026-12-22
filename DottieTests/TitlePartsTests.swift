import Testing
@testable import Dottie

struct TitlePartsTests {
    private static let prefixed: [(title: String, scope: String?, subject: String)] = [
        (title: "feat(console): add the Store filters menu", scope: "console", subject: "Add the Store filters menu"),
        (title: "fix: add rel=\"nofollow\" to links", scope: nil, subject: "Add rel=\"nofollow\" to links"),
        (title: "fix(): handle an empty cart", scope: nil, subject: "Handle an empty cart"),
        (title: "Feat(API)!: drop the v1 endpoints", scope: "API", subject: "Drop the v1 endpoints"),
        (title: "  docs:   explain the ranking  ", scope: nil, subject: "Explain the ranking"),
        // A first word that looks like a name keeps its case.
        (title: "test: e2e runs against staging", scope: nil, subject: "e2e runs against staging"),
        (title: "fix(ios): iOS 27 crash on launch", scope: "ios", subject: "iOS 27 crash on launch"),
    ]

    @Test(arguments: prefixed)
    func prefixIsTakenApart(title: String, scope: String?, subject: String) {
        let parts = TitleParts(title)
        #expect(parts.scope == scope)
        #expect(parts.subject == subject)
    }

    @Test(arguments: ["Release 2.8.1", "Note: this is not a prefix", "fix:no space after the colon"])
    func otherTitlesStayAsTheyAre(title: String) {
        let parts = TitleParts(title)
        #expect(parts.scope == nil)
        #expect(parts.subject == title)
    }
}
