import Foundation
import Testing
@testable import Dottie

@MainActor
struct WindowStateTests {
    private let model = Fixtures.model()

    @Test func statusLineSaysWhenTheBoardWasUpdated() {
        #expect(model.statusLine.hasPrefix("Updated "))
    }

    @Test func filterNarrowsTheListAndKeepsTheRanks() throws {
        let third = try #require(model.visiblePicks.dropFirst(2).first)
        model.filter = "  #\(third.pick.item.number) "
        #expect(model.isFiltering)
        #expect(model.visiblePicks.map(\.id) == [third.id])
        #expect(model.visiblePicks.first?.rank == 3)

        model.filter = "no such thing anywhere"
        #expect(model.visibleItems.isEmpty)
    }

    @Test func hidingSelectsTheNextRowAndUnhidingBringsItBack() {
        model.selectedItemID = "A"
        model.hideSelectedItem()
        #expect(model.board.hiddenCount == 1)
        #expect(model.visibleItems.map(\.id) == ["M2", "M1", "M3", "M4", "T1:mention"])
        #expect(model.selectedItemID == "M2")

        model.unhideAll()
        #expect(model.board == Fixtures.fullBoard())
    }

    @Test func hidingTheLastRowSelectsTheOneAbove() {
        model.selectedSection = .assigned
        #expect(model.visibleItems.map(\.id) == ["I1", "I2"])
        model.selectedItemID = "I2"
        model.hideSelectedItem()
        #expect(model.selectedItemID == "I1")
    }

    @Test func changingTheListClearsTheSelectedRow() {
        model.selectedItemID = model.visibleItems.first?.id
        model.selectedSection = .needsAuthor
        #expect(model.selectedItemID == nil)
        #expect(model.visibleItems.map(\.id) == ["M3", "M4"])
    }

    @Test func windowRequestsAreServedOnce() {
        #expect(!model.takeWindowRequest())
        model.showMainWindow(selecting: .mentions)
        #expect(model.selectedSection == .mentions)
        #expect(model.takeWindowRequest())
        #expect(!model.takeWindowRequest())
    }

    @Test func notificationWithAForeignLinkOpensDottieInstead() {
        model.openNotification(link: "https://example.org/acme/app/pull/1", section: "reviewDirect")
        #expect(model.selectedSection == .reviewDirect)
        #expect(model.takeWindowRequest())
    }

    @Test func anotherOrganizationFilterStartsFromAnEmptyBoard() {
        model.selectedItemID = "A"
        model.scope = OwnerScope(owners: [RepositoryOwner(login: "acme")])
        #expect(!model.hasData)
        #expect(model.board == .empty)
        #expect(model.selectedItemID == nil)
        #expect(model.statusLine == "Only acme")
    }
}

@MainActor
struct NotesModelTests {
    private let model = Fixtures.model()

    @Test func tickingMovesANoteToDoneAndBack() throws {
        model.addNotes(from: "1. first\n2. second")
        let first = try #require(model.openNotes.first)

        model.setDone(true, for: first)
        #expect(model.openNotes.map(\.text) == ["second"])
        #expect(model.doneNotes.map(\.text) == ["first"])

        model.setDone(false, for: try #require(model.doneNotes.first))
        #expect(model.openNotes.map(\.text) == ["first", "second"])
    }

    @Test func anEmptiedNoteIsDeleted() throws {
        model.addNotes(from: "first\nsecond")
        model.setText("  changed ", for: try #require(model.openNotes.first))
        model.setText(" ", for: try #require(model.openNotes.last))
        #expect(model.notes.map(\.text) == ["changed"])
    }

    @Test func aBareNumberLeadsToTheBoardsRepositoryUnlessOneIsSet() throws {
        let known = try #require(model.board.item(withID: "A"))
        #expect(model.referenceRepository == "acme/app")
        #expect(model.link(to: known.number, in: nil) == known.url)
        #expect(model.link(to: 5, in: "acme/other")?.absoluteString == "https://github.com/acme/other/issues/5")

        model.setNotesRepository(" acme/notes ")
        #expect(model.link(to: 5, in: nil)?.absoluteString == "https://github.com/acme/notes/issues/5")
    }
}

@MainActor
struct MaybeSettingTests {
    private let model = AppModel.sample(
        board: Fixtures.boardData(),
        mentions: Fixtures.mentionsData(),
        followUps: Fixtures.followUps(reviewed: [
            Fixtures.followed("F1", number: 70, myReview: .changesRequested, lastCommit: Fixtures.ago(hours: 5)),
        ]),
        now: Fixtures.now
    )

    @Test func guessesFollowTheRankingInStartHere() {
        #expect(model.maybePreview.map(\.id) == ["F1:maybe"])
        #expect(model.visibleItems.map(\.id) == ["A", "M2", "M1", "M3", "M4", "F1:maybe"])
        #expect(model.sections(in: .yourMove).contains(.maybe))
    }

    @Test func turningThemOffRemovesTheListAndThePreview() {
        model.selectedSection = .maybe
        model.selectedItemID = "F1:maybe"
        model.showsMaybe = false

        #expect(model.selectedSection == .start)
        #expect(model.selectedItemID == nil)
        #expect(model.maybePreview.isEmpty)
        #expect(model.visibleItems.map(\.id) == ["A", "M2", "M1", "M3", "M4"])
        #expect(!model.sections(in: .yourMove).contains(.maybe))
        #expect(model.sections(in: .theirMove) == [.withReviewers, .drafts])
    }
}

@MainActor
struct PriorityBranchSettingTests {
    @Test func changingItReordersTheBoardAtOnce() {
        let hotfix = Fixtures.pr("H", number: 31, author: "dave", base: "hotfix/12", created: Fixtures.ago(hours: 2))
        let old = Fixtures.pr("OLD", number: 30, author: "carol", created: Fixtures.ago(days: 9))
        let model = AppModel.sample(
            board: Fixtures.boardData(direct: [old, hotfix], anyone: [], mine: [], assigned: [], created: []),
            now: Fixtures.now
        )
        #expect(model.board.ids(in: .reviewDirect) == ["OLD", "H"])

        model.setPriorityBranchPrefix("  hotfix/ ")
        #expect(model.priorityBranchPrefix == "hotfix/")
        #expect(model.board.ids(in: .reviewDirect) == ["H", "OLD"])
        #expect(model.board.picks.first?.reason == "Goes into hotfix/12. dave has been waiting 2 h.")

        model.setPriorityBranchPrefix("")
        #expect(model.board.ids(in: .reviewDirect) == ["OLD", "H"])
    }
}

@MainActor
struct TwoApprovalSettingTests {
    @Test func rightClickChoiceMovesThePullRequest() throws {
        let once = Fixtures.pr("One", number: 9, decision: .approved, checks: "SUCCESS", reviews: [.approved])
        let model = AppModel.sample(board: Fixtures.boardData(mine: [once]), now: Fixtures.now)
        let item = try #require(model.board.item(withID: "One"))
        #expect(item.kind == .ready)

        model.setWaitsForTwoApprovals(true, for: item)
        let held = try #require(model.board.item(withID: "One"))
        #expect(held.kind == .withReviewers)
        #expect(held.waitsForTwoApprovals)

        model.setWaitsForTwoApprovals(false, for: held)
        #expect(model.board.item(withID: "One")?.kind == .ready)
    }

    @Test(arguments: ["A", "I1"])
    func onlyMyOwnPullRequestsCanBeHeldBack(id: String) throws {
        let model = Fixtures.model()
        let item = try #require(model.board.item(withID: id))
        #expect(!item.isOwnPullRequest)

        model.setWaitsForTwoApprovals(true, for: item)
        #expect(model.board == Fixtures.fullBoard())
    }
}
