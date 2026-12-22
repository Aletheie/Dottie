import Testing
@testable import Dottie

struct BoardItemTests {
    private func makeItem(kind: SectionKind = .ready, title: String = "Fix the Login flow") -> BoardItem {
        BoardItem(
            id: "x", kind: kind, title: title, repo: "acme/app",
            number: 128, author: "bob", since: Fixtures.ago(days: 3)
        )
    }

    @Test(arguments: [
        ("  ", true),
        ("login", true),
        ("acme/app", true),
        ("#128", true),
        ("bob", true),
        ("logout", false),
    ])
    func filterLooksAtTitleRepositoryNumberAndAuthor(query: String, isMatch: Bool) {
        #expect(makeItem().matches(filter: query) == isMatch)
    }

    @Test(arguments: [
        (SectionKind.reviewDirect, "waiting 3 d"),
        (.reviewTeam, "waiting 3 d"),
        (.mentions, "waiting 3 d"),
        (.withReviewers, "idle 3 d"),
        (.ready, "3 d"),
    ])
    func waitingTextUsesThePrefixOfItsSection(kind: SectionKind, text: String) {
        #expect(makeItem(kind: kind).waitingText(now: Fixtures.now) == text)
    }

    @Test func originNamesTheScopeOfTheTitle() {
        #expect(makeItem(title: "feat(console): add the filters menu").origin == "acme/app #128 · console")
        #expect(makeItem(title: "Add the filters menu").origin == "acme/app #128")
    }
}
