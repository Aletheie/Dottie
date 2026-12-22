import Foundation
import Testing
@testable import Dottie

struct HiddenItemsTests {
    @Test func hiddenItemLeavesListsRankingAndCounts() throws {
        let visible = Fixtures.fullBoard()
        let stamp = try #require(visible.item(withID: "A")?.hideStamp)
        let board = Fixtures.fullBoard(hideStamps: ["A": stamp])

        #expect(board.item(withID: "A") == nil)
        #expect(board.waitingCount == visible.waitingCount - 1)
        #expect(board.picks.map(\.item.id) == ["M2", "M1", "M3", "M4", "T1:mention"])
        #expect(board.hiddenIDs == ["A"])
    }

    @Test func hiddenItemComesBackWhenItChanges() {
        let board = Fixtures.fullBoard(hideStamps: ["A": Fixtures.ago(days: 30)])
        #expect(board.item(withID: "A") != nil)
        #expect(board.hiddenIDs.isEmpty)
    }

    @Test func hidingAMentionKeepsTheSamePullRequestElsewhere() throws {
        let own = Fixtures.pr("T6", number: 55, decision: .approved, checks: "SUCCESS")
        let mention = Fixtures.mentionInReviewBody
        let visible = Fixtures.board(mine: [own], mentions: [mention])
        let stamp = try #require(visible.item(withID: "T6:mention")?.hideStamp)

        let board = Fixtures.board(mine: [own], mentions: [mention], hideStamps: ["T6:mention": stamp])
        #expect(board.item(withID: "T6:mention") == nil)
        #expect(board.item(withID: "T6")?.kind == .ready)
    }

    private let strays = [
        "GONE": Fixtures.ago(days: 1),
        "X:mention": Fixtures.ago(days: 1),
        "Y:maybe": Fixtures.ago(days: 1),
    ]

    private func pruned(_ hideStamps: [String: Date], board: Board, scopeIsAll: Bool = true) -> [String: Date] {
        HiddenItems.pruned(
            hideStamps,
            board: board,
            scopeIsAll: scopeIsAll,
            mentionsLoaded: true,
            followUpsLoaded: true
        )
    }

    @Test func unchangedHiddenItemStaysHidden() throws {
        let stamp = try #require(Fixtures.fullBoard().item(withID: "A")?.hideStamp)
        let hideStamps = ["A": stamp]
        let board = Fixtures.fullBoard(hideStamps: hideStamps)
        #expect(pruned(hideStamps, board: board) == hideStamps)
    }

    @Test func changedItemIsForgotten() {
        let hideStamps = ["A": Fixtures.ago(days: 30)]
        let board = Fixtures.fullBoard(hideStamps: hideStamps)
        #expect(pruned(hideStamps, board: board).isEmpty)
        #expect(pruned(hideStamps, board: board, scopeIsAll: false).isEmpty)
    }

    @Test func cutListKeepsWhatMayBeBeyondTheCut() {
        var data = Fixtures.boardData()
        data.mine?.issueCount = 55
        let board = BoardBuilder.build(
            board: data,
            mentions: MentionsResult(),
            followUps: Fixtures.followUps(),
            now: Fixtures.now,
            hideStamps: strays
        )
        #expect(pruned(strays, board: board) == ["GONE": Fixtures.ago(days: 1)])
    }

    @Test func cutMentionsAndGuessesKeepOnlyTheirOwnKind() {
        var followUps = Fixtures.followUps()
        followUps.reviewed?.issueCount = 80
        let board = BoardBuilder.build(
            board: Fixtures.boardData(),
            mentions: MentionsResult(truncation: Truncation(shown: 20, total: 31)),
            followUps: followUps,
            now: Fixtures.now,
            hideStamps: strays
        )
        #expect(pruned(strays, board: board) == [
            "X:mention": Fixtures.ago(days: 1),
            "Y:maybe": Fixtures.ago(days: 1),
        ])
    }
}
