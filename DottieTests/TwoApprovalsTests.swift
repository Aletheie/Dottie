import Testing
@testable import Dottie

struct TwoApprovalsTests {
    private let once = Fixtures.pr(
        "One", number: 9, decision: .approved, checks: "SUCCESS", reviews: [.approved], reviewers: ["carol"]
    )
    private let twice = Fixtures.pr(
        "Two", number: 10, decision: .approved, checks: "SUCCESS", reviews: [.approved, .commented, .approved]
    )

    @Test func oneApprovalIsEnoughUnlessAsked() {
        let board = Fixtures.board(mine: [once, twice])
        #expect(board.ids(in: .ready) == ["One", "Two"])
        #expect(board.item(withID: "One")?.labelTexts == ["approved", "checks passed"])
        #expect(board.item(withID: "Two")?.labelTexts == ["2 approvals", "checks passed"])
        #expect(board.item(withID: "One")?.waitsForTwoApprovals == false)
        #expect(board.picks.first { $0.item.id == "Two" }?.reason == "2 approvals and checks passed. Just hit merge.")
    }

    @Test func heldBackUntilTheSecondApproval() throws {
        let board = Fixtures.board(mine: [once, twice], twoApprovalIDs: ["One", "Two"])
        #expect(board.ids(in: .ready) == ["Two"])

        let item = try #require(board.item(withID: "One"))
        #expect(item.kind == .withReviewers)
        #expect(item.labelTexts == ["1 of 2 approvals", "waiting on carol"])
        #expect(item.waitsForTwoApprovals)
        #expect(board.waitingCount == 1)
        #expect(board.picks.map(\.item.id) == ["Two"])
    }

    @Test func heldBackPullRequestSaysWhoseApprovalIsMissing() {
        let nobodyAsked = Fixtures.pr("A", number: 11, decision: .approved, checks: "PENDING", reviews: [.approved])
        let notReviewed = Fixtures.pr("B", number: 12, decision: .reviewRequired, reviewers: ["bob"])
        let board = Fixtures.board(mine: [nobodyAsked, notReviewed], twoApprovalIDs: ["A", "B"])
        #expect(board.item(withID: "A")?.labelTexts == ["1 of 2 approvals", "checks running", "nobody else is asked"])
        #expect(board.item(withID: "B")?.labelTexts == ["0 of 2 approvals", "waiting on bob"])
    }

    @Test func choiceIsForgottenOnceThePullRequestIsGone() {
        let data = Fixtures.boardData(mine: [once])
        #expect(TwoApprovals.pruned(["One", "Gone"], board: data, scopeIsAll: true) == ["One"])
        #expect(TwoApprovals.pruned(["One", "Gone"], board: data, scopeIsAll: false) == ["One", "Gone"])

        var cut = data
        cut.mine?.issueCount = 80
        #expect(TwoApprovals.pruned(["One", "Gone"], board: cut, scopeIsAll: true) == ["One", "Gone"])
    }
}
