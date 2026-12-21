import Foundation
import Testing
@testable import Dottie

@Suite("Status line")
struct StatusLineTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Prague")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func todayShowsTheTimeOnly() {
        #expect(AppModel.clockText(date(4, 9, 5), relativeTo: date(4, 18, 0), calendar: calendar) == "09:05")
        #expect(AppModel.clockText(date(4, 0, 0), relativeTo: date(4, 18, 0), calendar: calendar) == "00:00")
        #expect(AppModel.clockText(date(4, 17, 41), relativeTo: date(4, 18, 0), calendar: calendar) == "17:41")
    }

    @Test func anotherDayShowsTheDateToo() {
        #expect(AppModel.clockText(date(3, 17, 41), relativeTo: date(4, 8, 0), calendar: calendar) == "3 Dec, 17:41")
    }
}

@Suite("Window state")
@MainActor
struct WindowStateTests {
    private func makeModel() -> AppModel {
        AppModel.sample(board: Fixtures.boardData(), mentions: Fixtures.mentionsData(), now: Fixtures.now)
    }

    @Test func showsTheSameBoardAsTheBuilder() {
        let model = makeModel()
        #expect(model.board == Fixtures.board())
        #expect(model.selectedSection == .start)
        #expect(model.visibleItems.map(\.id) == Fixtures.board().picks.map(\.id))
        #expect(model.statusLine == "Updated \(AppModel.clockText(Fixtures.now, relativeTo: Fixtures.now))")
    }

    @Test func withoutDataThereIsNothingToShow() {
        let model = AppModel.sample(board: nil, error: .notSignedIn)
        #expect(!model.hasData)
        #expect(model.visibleItems.isEmpty)
        #expect(model.statusLine.isEmpty)
    }

    @Test func filterNarrowsTheListAndKeepsTheRanks() throws {
        let model = makeModel()
        let third = try #require(model.visiblePicks.dropFirst(2).first)
        model.filter = "  #\(third.pick.item.number) "
        #expect(model.isFiltering)
        #expect(model.visiblePicks.map(\.id) == [third.id])
        #expect(model.visiblePicks.first?.rank == 3)

        model.filter = "no such thing anywhere"
        #expect(model.visibleItems.isEmpty)
    }

    @Test func hidingMovesTheSelectionToTheNextRow() {
        let model = makeModel()
        let before = model.visibleItems
        let waiting = model.board.waitingCount
        model.selectedItemID = before[0].id

        model.hideSelectedItem()

        #expect(model.board.hiddenCount == 1)
        #expect(model.board.waitingCount == waiting - 1)
        #expect(!model.visibleItems.contains { $0.id == before[0].id })
        #expect(model.selectedItemID == before[1].id)

        model.unhideAll()
        #expect(model.board.hiddenCount == 0)
        #expect(model.board == Fixtures.board())
    }

    @Test func hidingTheLastRowSelectsTheOneAbove() throws {
        let model = makeModel()
        model.selectedSection = .assigned
        let rows = model.visibleItems
        try #require(rows.count >= 2)
        model.selectedItemID = rows[rows.count - 1].id
        model.hideSelectedItem()
        #expect(model.selectedItemID == rows[rows.count - 2].id)
    }

    @Test func changingTheListClearsTheSelectedRow() {
        let model = makeModel()
        model.selectedItemID = model.visibleItems.first?.id
        model.selectedSection = .needsAuthor
        #expect(model.selectedItemID == nil)
        #expect(model.visibleItems.map(\.id) == Fixtures.board().ids(in: .needsAuthor))
    }

    @Test func windowRequestsAreServedOnce() {
        let model = makeModel()
        #expect(!model.takeWindowRequest())
        model.showMainWindow(selecting: .mentions)
        #expect(model.selectedSection == .mentions)
        #expect(model.takeWindowRequest())
        #expect(!model.takeWindowRequest())
    }

    @Test func notificationWithAForeignLinkOpensDottieInstead() {
        let model = makeModel()
        model.openNotification(link: "https://example.org/acme/app/pull/1", section: SectionKind.reviewDirect.rawValue)
        #expect(model.selectedSection == .reviewDirect)
        #expect(model.takeWindowRequest())
    }

    @Test func anotherOrganizationFilterStartsFromAnEmptyBoard() {
        let model = makeModel()
        model.selectedItemID = "A"
        model.scope = OwnerScope(owners: [RepositoryOwner(login: "acme")])
        #expect(!model.hasData)
        #expect(model.board == .empty)
        #expect(model.selectedItemID == nil)
        #expect(model.statusLine == "Only acme")
    }
}

@Suite("Notes in the window")
@MainActor
struct NotesModelTests {
    private func makeModel() -> AppModel {
        AppModel.sample(board: Fixtures.boardData(), mentions: Fixtures.mentionsData(), now: Fixtures.now)
    }

    @Test func tickingMovesANoteToDoneAndBack() throws {
        let model = makeModel()
        model.addNotes(from: "1. first\n2. second")
        let first = try #require(model.openNotes.first)

        model.setDone(true, for: first)
        #expect(model.openNotes.map(\.text) == ["second"])
        #expect(model.doneNotes.map(\.text) == ["first"])

        model.setDone(false, for: try #require(model.doneNotes.first))
        #expect(model.openNotes.map(\.text) == ["first", "second"])
    }

    @Test func anEmptiedNoteIsDeleted() throws {
        let model = makeModel()
        model.addNotes(from: "first\nsecond")
        model.setText("  changed ", for: try #require(model.openNotes.first))
        model.setText(" ", for: try #require(model.openNotes.last))
        #expect(model.notes.map(\.text) == ["changed"])
    }

    @Test func aBareNumberLeadsToTheBoardsRepositoryUnlessOneIsSet() throws {
        let model = makeModel()
        let repo = try #require(model.board.mostCommonRepository)
        let known = try #require(model.board.allItems.first { $0.repo == repo })
        #expect(model.referenceRepository == repo)
        #expect(model.link(to: known.number, in: nil) == known.url)
        #expect(model.link(to: 5, in: "acme/other")?.absoluteString == "https://github.com/acme/other/issues/5")

        model.setNotesRepository(" acme/notes ")
        #expect(model.link(to: 5, in: nil)?.absoluteString == "https://github.com/acme/notes/issues/5")
    }
}

@Suite("Maybe setting")
@MainActor
struct MaybeSettingTests {
    private func makeModel() -> AppModel {
        let pushed = Fixtures.followed("F1", number: 70, myReview: .changesRequested, lastCommit: Fixtures.ago(hours: 5))
        return AppModel.sample(
            board: Fixtures.boardData(),
            mentions: Fixtures.mentionsData(),
            followUps: Fixtures.followUps(reviewed: [pushed]),
            now: Fixtures.now
        )
    }

    @Test func guessesFollowTheRankingInStartHere() {
        let model = makeModel()
        #expect(model.showsMaybe)
        #expect(model.maybePreview.map(\.id) == ["F1:maybe"])
        #expect(model.visibleItems.map(\.id) == model.board.picks.map(\.id) + ["F1:maybe"])
        #expect(model.sections(in: .yourMove).contains(.maybe))
        #expect(model.board.picks == Fixtures.board().picks)
        #expect(model.board.waitingCount == Fixtures.board().waitingCount)
    }

    @Test func turningThemOffRemovesTheListAndThePreview() {
        let model = makeModel()
        model.selectedSection = .maybe
        model.selectedItemID = "F1:maybe"
        model.showsMaybe = false

        #expect(model.selectedSection == .start)
        #expect(model.selectedItemID == nil)
        #expect(model.maybePreview.isEmpty)
        #expect(model.visibleItems.map(\.id) == model.board.picks.map(\.id))
        #expect(!model.sections(in: .yourMove).contains(.maybe))
        #expect(model.sections(in: .theirMove) == [.withReviewers, .drafts])
    }

    @Test func hidingAGuessFromItsRow() {
        let model = makeModel()
        model.selectedSection = .maybe
        let item = model.visibleItems[0]
        model.hide(item)
        #expect(model.visibleItems.isEmpty)
        #expect(model.board.hiddenIDs == ["F1:maybe"])
    }

    @Test func settingIsRememberedAndOnByDefault() throws {
        let suite = "DottieTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        #expect(preferences.showsMaybe)
        preferences.showsMaybe = false
        #expect(!Preferences(defaults: defaults).showsMaybe)
    }
}

@Suite("High-priority branch setting")
@MainActor
struct PriorityBranchSettingTests {
    @Test func changingItReordersTheBoardAtOnce() {
        let hotfix = Fixtures.pr("H", number: 31, author: "dave", base: "hotfix/12", created: Fixtures.ago(hours: 2))
        let old = Fixtures.pr("OLD", number: 30, author: "carol", created: Fixtures.ago(days: 9))
        let model = AppModel.sample(
            board: Fixtures.boardData(direct: [old, hotfix], anyone: [], mine: [], assigned: [], created: []),
            now: Fixtures.now
        )
        #expect(model.priorityBranchPrefix == "release/")
        #expect(model.board.ids(in: .reviewDirect) == ["OLD", "H"])

        model.setPriorityBranchPrefix("  hotfix/ ")
        #expect(model.priorityBranchPrefix == "hotfix/")
        #expect(model.board.ids(in: .reviewDirect) == ["H", "OLD"])
        #expect(model.board.picks.first?.reason == "Goes into hotfix/12. dave has been waiting 2 h.")

        model.setPriorityBranchPrefix("")
        #expect(model.board.ids(in: .reviewDirect) == ["OLD", "H"])
    }

    @Test func settingIsRememberedAndStartsAsRelease() throws {
        let suite = "DottieTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        #expect(preferences.priorityBranchPrefix == "release/")
        preferences.priorityBranchPrefix = ""
        #expect(Preferences(defaults: defaults).priorityBranchPrefix == "")
    }
}

@Suite("Two approvals in the app")
@MainActor
struct TwoApprovalSettingTests {
    @Test func rightClickChoiceMovesThePullRequest() throws {
        let once = Fixtures.pr("One", number: 9, decision: .approved, checks: "SUCCESS", reviews: [.approved])
        let model = AppModel.sample(board: Fixtures.boardData(mine: [once]), now: Fixtures.now)
        let item = try #require(model.board.item(withID: "One"))
        #expect(item.isOwnPullRequest)
        #expect(item.kind == .ready)

        model.setWaitsForTwoApprovals(true, for: item)
        let held = try #require(model.board.item(withID: "One"))
        #expect(held.kind == .withReviewers)
        #expect(held.waitsForTwoApprovals)

        model.setWaitsForTwoApprovals(false, for: held)
        #expect(model.board.item(withID: "One")?.kind == .ready)
    }

    @Test func onlyMyOwnPullRequestsCanBeHeldBack() throws {
        let model = AppModel.sample(board: Fixtures.boardData(), mentions: Fixtures.mentionsData(), now: Fixtures.now)
        let review = try #require(model.board.item(withID: "A"))
        let issue = try #require(model.board.item(withID: "I1"))
        #expect(!review.isOwnPullRequest)
        #expect(!issue.isOwnPullRequest)

        let before = model.board
        model.setWaitsForTwoApprovals(true, for: review)
        #expect(model.board == before)
    }

    @Test func choiceIsRemembered() throws {
        let suite = "DottieTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(Preferences(defaults: defaults).twoApprovalIDs.isEmpty)
        Preferences(defaults: defaults).twoApprovalIDs = ["One", "Two"]
        #expect(Preferences(defaults: defaults).twoApprovalIDs == ["One", "Two"])
    }
}
