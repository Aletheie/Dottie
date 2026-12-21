import Testing
@testable import Dottie

@Suite("Filter")
struct BoardItemTests {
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
