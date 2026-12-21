import Foundation
import Testing
@testable import Dottie

@Suite("Review comments on my pull requests")
struct FeedbackTests {
    private func makeBoard(
        _ pr: PullRequestNode,
        _ activity: PullRequestNode?,
        twoApprovalIDs: Set<String> = []
    ) -> Board {
        BoardBuilder.build(
            board: Fixtures.boardData(direct: [], anyone: [], mine: [pr], assigned: [], created: []),
            mentions: nil,
            followUps: activity.map { Fixtures.followUps(mine: [$0]) },
            twoApprovalIDs: twoApprovalIDs,
            now: Fixtures.now
        )
    }

    private func bobAsked(at time: Date = Fixtures.ago(hours: 20)) -> ThreadNode {
        Fixtures.thread(openedBy: "bob", lastBy: "bob", at: time)
    }

    @Test func approvedWithAnOpenCommentIsNotReady() throws {
        let pr = Fixtures.pr("P", number: 9, decision: .approved, checks: "SUCCESS", reviews: [.approved], unresolved: 1)
        let board = makeBoard(pr, Fixtures.activity("P", threads: [bobAsked()]))

        let item = try #require(board.item(withID: "P"))
        #expect(item.kind == .needsAuthor)
        #expect(item.labels == [ItemLabel(text: "1 comment to answer", isAlert: true), ItemLabel(text: "approved")])
        #expect(item.since == Fixtures.ago(hours: 20))
        #expect(item.waitingText(now: Fixtures.now) == "waiting 20 h")

        let pick = try #require(board.picks.first)
        #expect(pick.verb == "Answer")
        #expect(pick.score == 85)
        #expect(pick.reason == "Approved, with 1 comment from bob to answer first.")
        #expect(board.waitingCount == 1)
    }

    @Test func aPushDoesNotSettleAnOpenComment() {
        let pr = Fixtures.pr("P", number: 9, decision: .approved, checks: "SUCCESS")
        let activity = Fixtures.activity("P", lastCommit: Fixtures.ago(hours: 2), threads: [bobAsked()])
        #expect(makeBoard(pr, activity).item(withID: "P")?.kind == .needsAuthor)
    }

    @Test func onlyThreadsWhereAReviewerSpokeLastCount() throws {
        let pr = Fixtures.pr("P", number: 9, decision: .approved, checks: "SUCCESS", unresolved: 3)
        let activity = Fixtures.activity("P", threads: [
            Fixtures.thread(openedBy: "bob", lastBy: Fixtures.me, at: Fixtures.ago(hours: 3)),
            Fixtures.thread(openedBy: "bob", lastBy: "bob", at: Fixtures.ago(hours: 5), resolved: true),
            Fixtures.thread(openedBy: "lint[bot]", lastBy: "lint[bot]", at: Fixtures.ago(hours: 1)),
        ])
        let item = try #require(makeBoard(pr, activity).item(withID: "P"))
        #expect(item.kind == .ready)
        #expect(item.labelTexts == ["approved", "checks passed", "3 unresolved threads"])
    }

    @Test func commentsFromSeveralReviewersBeforeAnyApproval() throws {
        let pr = Fixtures.pr("P", number: 9, decision: .reviewRequired, reviewers: ["dave"])
        let activity = Fixtures.activity("P", threads: [
            bobAsked(),
            Fixtures.thread(openedBy: "bob", lastBy: "bob", at: Fixtures.ago(hours: 30)),
            Fixtures.thread(openedBy: Fixtures.me, lastBy: "carol", at: Fixtures.ago(hours: 4)),
        ])
        let board = makeBoard(pr, activity)
        let item = try #require(board.item(withID: "P"))
        #expect(item.kind == .needsAuthor)
        #expect(item.labelTexts == ["3 comments to answer"])
        #expect(item.since == Fixtures.ago(hours: 30))
        #expect(board.picks.first?.reason == "3 comments from bob and carol are waiting for your answer.")
    }

    @Test func somethingBrokenStillComesFirst() throws {
        let pr = Fixtures.pr("P", number: 9, decision: .changesRequested, checks: "FAILURE", unresolved: 1)
        let board = makeBoard(pr, Fixtures.activity("P", threads: [bobAsked()]))
        let item = try #require(board.item(withID: "P"))
        #expect(item.labelTexts == ["changes requested", "checks failing", "1 comment to answer"])
        #expect(item.since == pr.updatedAt)

        let pick = try #require(board.picks.first)
        #expect(pick.verb == "Fix")
        #expect(pick.score == 80)
        #expect(pick.reason == "Changes requested, checks failing, 1 comment to answer.")
    }

    @Test func withoutFollowUpsThePullRequestStaysWhereItWas() throws {
        let pr = Fixtures.pr("P", number: 9, decision: .approved, checks: "SUCCESS", unresolved: 1)
        let item = try #require(makeBoard(pr, nil).item(withID: "P"))
        #expect(item.kind == .ready)
        #expect(item.labelTexts == ["approved", "checks passed", "1 unresolved thread"])
    }
}
