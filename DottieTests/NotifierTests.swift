import Testing
@testable import Dottie

struct NotifierTests {
    private let board = Fixtures.fullBoard()

    @Test func aNewReviewRequestIsNamed() throws {
        let review = try #require(board.item(withID: "A"))
        #expect(Notifier.message(for: [review]) == "New review request: Pull request A (acme/app #20).")
    }

    @Test func mentionLeadsAndCountsTheRest() throws {
        let mention = try #require(board.item(withID: "T1:mention"))
        let review = try #require(board.item(withID: "A"))
        #expect(Notifier.message(for: [mention, review, review])
            == "New mention: Thread T1 (acme/app #50). And 2 more.")
    }
}
