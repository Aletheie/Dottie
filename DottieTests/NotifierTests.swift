import Testing
@testable import Dottie

@Suite("Notifications")
struct NotifierTests {
    @Test func nothingNewMeansNoMessage() {
        #expect(Notifier.message(for: []) == nil)
    }

    @Test func oneNewReviewRequest() throws {
        let review = try #require(Fixtures.board().item(withID: "A"))
        #expect(Notifier.message(for: [review]) == "New review request: \(review.title) (acme/app #20).")
    }

    @Test func mentionLeadsAndCountsTheRest() throws {
        let board = Fixtures.board()
        let mention = try #require(board.items(in: .mentions).first)
        let review = try #require(board.item(withID: "A"))
        let message = Notifier.message(for: [mention, review, review])
        #expect(message == "New mention: \(mention.title) (\(mention.reference)). And 2 more.")
    }
}
