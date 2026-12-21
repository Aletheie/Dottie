import Foundation
import Testing
@testable import Dottie

@Suite("Hidden items")
struct HiddenItemTests {
    @Test func hiddenItemLeavesListsRankingAndCounts() throws {
        let visible = Fixtures.board()
        let stamp = try #require(visible.item(withID: "A")?.hideStamp)
        let board = Fixtures.board(hideStamps: ["A": stamp])

        #expect(board.item(withID: "A") == nil)
        #expect(board.waitingCount == visible.waitingCount - 1)
        #expect(board.picks.map(\.item.id) == ["M2", "M1", "M3", "M4", "T1:mention"])
        #expect(board.hiddenIDs == ["A"])
        #expect(board.hiddenCount == 1)
    }

    @Test func hiddenItemComesBackWhenItChanges() {
        let board = Fixtures.board(hideStamps: ["A": Fixtures.ago(days: 30)])
        #expect(board.item(withID: "A") != nil)
        #expect(board.hiddenIDs.isEmpty)
    }

    @Test func hidingAMentionKeepsTheSamePullRequestElsewhere() throws {
        // T6 is a pull request of mine that also carries an unanswered mention.
        let own = Fixtures.pr("T6", number: 55, decision: .approved, checks: "SUCCESS")
        let data = Fixtures.boardData(mine: [own])
        let visible = BoardBuilder.build(board: data, mentions: Fixtures.mentionsData(), now: Fixtures.now)
        let stamp = try #require(visible.item(withID: "T6:mention")?.hideStamp)

        let board = BoardBuilder.build(
            board: data,
            mentions: Fixtures.mentionsData(),
            now: Fixtures.now,
            hideStamps: ["T6:mention": stamp]
        )
        #expect(board.item(withID: "T6:mention") == nil)
        #expect(board.item(withID: "T6")?.kind == .ready)
    }
}

@Suite("Hidden list upkeep")
struct HiddenUpkeepTests {
    private func pruned(
        _ hideStamps: [String: Date],
        board: Board,
        scopeIsAll: Bool = true,
        mentionsLoaded: Bool = true
    ) -> [String: Date] {
        HiddenItems.pruned(
            hideStamps,
            board: board,
            scopeIsAll: scopeIsAll,
            mentionsLoaded: mentionsLoaded,
            followUpsLoaded: true
        )
    }

    @Test func unchangedHiddenItemStaysHidden() throws {
        let stamp = try #require(Fixtures.board().item(withID: "A")?.hideStamp)
        let hideStamps = ["A": stamp]
        let board = Fixtures.board(hideStamps: hideStamps)
        #expect(pruned(hideStamps, board: board) == hideStamps)
    }

    @Test func changedItemIsForgotten() {
        let hideStamps = ["A": Fixtures.ago(days: 30)]
        let board = Fixtures.board(hideStamps: hideStamps)
        #expect(pruned(hideStamps, board: board).isEmpty)
        #expect(pruned(hideStamps, board: board, scopeIsAll: false).isEmpty)
    }

    @Test func itemThatLeftGitHubIsForgotten() {
        let hideStamps = ["GONE": Fixtures.ago(days: 1)]
        let board = Fixtures.board(hideStamps: hideStamps)
        #expect(pruned(hideStamps, board: board).isEmpty)
    }

    @Test func limitedScopeKeepsWhatItCannotSee() {
        let hideStamps = ["ELSEWHERE": Fixtures.ago(days: 1)]
        let board = Fixtures.board(hideStamps: hideStamps)
        #expect(pruned(hideStamps, board: board, scopeIsAll: false) == hideStamps)
    }

    @Test func failedMentionsRequestKeepsHiddenMentions() {
        let hideStamps = ["X:mention": Fixtures.ago(days: 1), "GONE": Fixtures.ago(days: 1)]
        let board = BoardBuilder.build(
            board: Fixtures.boardData(),
            mentions: MentionsResult(),
            now: Fixtures.now,
            hideStamps: hideStamps
        )
        #expect(pruned(hideStamps, board: board, mentionsLoaded: false) == ["X:mention": Fixtures.ago(days: 1)])
    }

    private let strays = [
        "GONE": Fixtures.ago(days: 1),
        "X:mention": Fixtures.ago(days: 1),
        "Y:maybe": Fixtures.ago(days: 1),
    ]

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
        #expect(board.section(.maybe).truncation != nil)
        #expect(pruned(strays, board: board) == [
            "X:mention": Fixtures.ago(days: 1),
            "Y:maybe": Fixtures.ago(days: 1),
        ])
    }
}
