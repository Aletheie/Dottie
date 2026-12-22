import Foundation
import Testing
@testable import Dottie

@Suite("Board sections")
struct BoardSectionTests {
    let board = Fixtures.board()

    // MARK: My pull requests

    @Test func approvedWithPassingChecksIsReady() throws {
        let item = try #require(board.item(withID: "M1"))
        #expect(item.kind == .ready)
        #expect(item.labelTexts == ["approved", "checks passed"])
    }

    @Test func approvedByReviewWithoutDecisionOrChecksIsReady() throws {
        let item = try #require(board.item(withID: "M2"))
        #expect(item.kind == .ready)
        #expect(item.labelTexts == ["approved"])
    }

    @Test func changesRequestedNeedsMe() throws {
        let item = try #require(board.item(withID: "M3"))
        #expect(item.kind == .needsAuthor)
        #expect(item.labels == [ItemLabel(text: "changes requested", isAlert: true)])
    }

    @Test func approvedButConflictingNeedsMe() throws {
        let item = try #require(board.item(withID: "M4"))
        #expect(item.kind == .needsAuthor)
        #expect(item.labels == [ItemLabel(text: "conflicts", isAlert: true), ItemLabel(text: "approved")])
    }

    @Test func reviewRequiredWaitsOnReviewerAndIsWorthANudge() throws {
        let item = try #require(board.item(withID: "M5"))
        #expect(item.kind == .withReviewers)
        #expect(item.labelTexts == ["waiting on bob", "idle, worth a nudge"])
        #expect(item.waitingText(now: Fixtures.now) == "idle 5 d")
    }

    @Test func draftGoesToDrafts() {
        #expect(board.item(withID: "M6")?.kind == .drafts)
    }

    @Test func approvedWithPendingChecksStaysWithReviewers() throws {
        let item = try #require(board.item(withID: "M7"))
        #expect(item.kind == .withReviewers)
        #expect(item.labelTexts == ["approved, checks running"])
    }

    @Test func everyPullRequestOfMineLandsInExactlyOneSection() {
        #expect(board.ids(in: .ready) == ["M1", "M2"])
        #expect(board.ids(in: .needsAuthor) == ["M3", "M4"])
        #expect(board.ids(in: .withReviewers) == ["M5", "M7"])
        #expect(board.ids(in: .drafts) == ["M6"])
    }

    @Test func needsMeListsReasonsInOrderThenUnresolvedThreads() throws {
        let pr = Fixtures.pr(
            "X", number: 9, decision: .changesRequested, checks: "FAILURE",
            mergeable: "CONFLICTING", unresolved: 2
        )
        let board = BoardBuilder.build(board: Fixtures.boardData(mine: [pr]), mentions: nil, now: Fixtures.now)
        let item = try #require(board.item(withID: "X"))
        #expect(item.labelTexts == ["changes requested", "checks failing", "conflicts", "2 unresolved threads"])
        #expect(item.labels.map(\.isAlert) == [true, true, true, false])
    }

    @Test func changesRequestedInAReviewCountsWithoutADecision() {
        let state = PRState(Fixtures.pr("X", number: 9, decision: nil, reviews: [.approved, .changesRequested]))
        #expect(state.hasChangesRequested)
        #expect(!state.isApproved)
    }

    @Test func waitingLabelsCoverReviewersChecksAndThreads() {
        let many = Fixtures.pr(
            "W1", number: 10, decision: .reviewRequired, checks: "EXPECTED",
            reviewers: ["a", "b"], teams: ["core", "web"], unresolved: 1
        )
        let nobody = Fixtures.pr("W2", number: 11, decision: .reviewRequired)
        let board = BoardBuilder.build(board: Fixtures.boardData(mine: [many, nobody]), mentions: nil, now: Fixtures.now)

        #expect(board.item(withID: "W1")?.labelTexts == ["checks running", "waiting on a, b, core and others", "1 unresolved thread"])
        #expect(board.item(withID: "W2")?.labelTexts == ["no reviewer"])
    }

    @Test func draftWithFailingChecksSaysSo() {
        let pr = Fixtures.pr("D", number: 12, checks: "ERROR", draft: true)
        let board = BoardBuilder.build(board: Fixtures.boardData(mine: [pr]), mentions: nil, now: Fixtures.now)
        #expect(board.item(withID: "D")?.labels == [ItemLabel(text: "checks failing", isAlert: true)])
    }

    // MARK: Reviews

    @Test func directRequestWinsOverTeamRequestWithoutDuplicates() {
        #expect(board.ids(in: .reviewDirect) == ["A"])
        #expect(board.ids(in: .reviewTeam) == ["B"])
    }

    @Test func directReviewCountsFromTheLatestRequestAddressedToMe() throws {
        let item = try #require(board.item(withID: "A"))
        #expect(item.since == Fixtures.ago(days: 3))
        #expect(item.isLate)
        #expect(item.waitingText(now: Fixtures.now) == "waiting 3 d")
        #expect(item.author == "carol")
    }

    @Test func teamReviewCountsFromTheLatestRequestAndIsNeverLate() throws {
        let item = try #require(board.item(withID: "B"))
        #expect(item.since == Fixtures.ago(days: 4))
        #expect(!item.isLate)
    }

    @Test func reviewWithoutRequestEventsCountsFromCreation() {
        let pr = Fixtures.pr("R", number: 22, author: "carol", created: Fixtures.ago(days: 6))
        let itemBuilder = ItemBuilder(
            me: Fixtures.me,
            now: Fixtures.now,
            priorityBranchPrefix: PriorityBranch.defaultPrefix
        )
        #expect(itemBuilder.requestDate(of: pr) == Fixtures.ago(days: 6))
    }

    @Test func draftReviewIsLabelledAndNotLate() throws {
        let pr = Fixtures.pr(
            "R", number: 22, author: "carol", checks: "FAILURE", mergeable: "CONFLICTING",
            draft: true, created: Fixtures.ago(days: 6)
        )
        let board = BoardBuilder.build(board: Fixtures.boardData(direct: [pr], anyone: []), mentions: nil, now: Fixtures.now)
        let item = try #require(board.item(withID: "R"))
        #expect(item.labelTexts == ["draft", "checks failing", "conflicts"])
        #expect(!item.isLate)
        #expect(board.picks.allSatisfy { $0.item.id != "R" })
    }

    @Test func directReviewsAreOldestFirst() {
        let newer = Fixtures.pr("N", number: 23, author: "carol", created: Fixtures.ago(days: 1))
        let older = Fixtures.pr("O", number: 24, author: "carol", created: Fixtures.ago(days: 7))
        let board = BoardBuilder.build(board: Fixtures.boardData(direct: [newer, older], anyone: []), mentions: nil, now: Fixtures.now)
        #expect(board.ids(in: .reviewDirect) == ["O", "N"])
    }

    // MARK: Issues

    @Test func issueAssignedAndCreatedShowsOnlyUnderAssigned() {
        #expect(board.ids(in: .assigned) == ["I1", "I2"])
        #expect(board.ids(in: .created) == ["I3", "I4"])
    }

    @Test func issueLabels() {
        #expect(board.item(withID: "I1")?.labelTexts == ["bug", "p1"])
        #expect(board.item(withID: "I3")?.labelTexts == ["unassigned"])
        #expect(board.item(withID: "I4")?.labelTexts == ["assigned to bob, carol"])
    }

    // MARK: Counts and housekeeping

    @Test func waitingCountAddsUpTheSectionsThatWaitOnMe() {
        // 1 direct review + 2 mentions + 2 ready + 2 needing me.
        #expect(board.waitingCount == 7)
        #expect(board.count(for: .start) == 7)
        #expect(board.count(for: .withReviewers) == 2)
        #expect(board.startSummary == nil)
    }

    @Test func truncatedSearchIsReported() throws {
        var data = Fixtures.boardData()
        data.mine?.issueCount = 55
        let board = BoardBuilder.build(board: data, mentions: nil, now: Fixtures.now)
        let cut = try #require(board.section(.ready).truncation)
        #expect(cut == Truncation(shown: 7, total: 55))
        #expect(board.section(.drafts).truncation == cut)
        #expect(board.section(.assigned).truncation == nil)
        // The seven were sorted into four lists, so the note counts what was read, not the rows.
        #expect(cut.note(for: .ready) == "Dottie read the 7 most recently updated of your 55 open pull requests. Others may be missing here.")
        #expect(cut.note(for: .assigned) == "Showing the first 7 of 55.")
    }

    @Test func nullsEmptyObjectsAndDeletedAuthorsDecode() throws {
        let json = """
        {"data": {"viewer": {"login": "anna-test"},
          "mine": {"issueCount": 3, "nodes": [
            null,
            {},
            {"id": "P", "number": 7, "title": "Keeps going", "isDraft": false,
             "url": "https://github.com/acme/app/pull/7",
             "updatedAt": "2026-11-30T08:15:00Z", "author": null, "reviewDecision": "APPROVED",
             "repository": {"nameWithOwner": "acme/app"},
             "commits": {"nodes": [null, {"commit": {"statusCheckRollup": null}}]}},
            "unexpected"
          ]}},
         "errors": [{"message": "Resource not accessible"}]}
        """
        let envelope = try GitHubJSON.makeDecoder().decode(GraphQLEnvelope<BoardData>.self, from: Data(json.utf8))
        let data = try #require(envelope.data)
        #expect(envelope.errors?.elements.first?.message == "Resource not accessible")
        #expect(data.mine?.items.count == 2)

        let board = BoardBuilder.build(board: data, mentions: nil, now: Fixtures.now)
        let item = try #require(board.item(withID: "P"))
        #expect(item.author == "ghost")
        #expect(item.kind == .ready)
        #expect(item.reference == "acme/app #7")
        #expect(board.section(.ready).truncation == Truncation(shown: 2, total: 3))
    }
}

@Suite("Start here")
struct RankingTests {
    let board = Fixtures.board()

    @Test func topFiveInOrder() {
        #expect(board.picks.map(\.item.id) == ["A", "M2", "M1", "M3", "M4"])
        #expect(board.picks.map(\.score) == [98, 95, 95, 80, 72])
        #expect(board.picks.map(\.verb) == ["Review", "Merge", "Merge", "Fix", "Fix"])
    }

    @Test func reasonLines() {
        let reasons = Dictionary(uniqueKeysWithValues: board.picks.map { ($0.item.id, $0.reason) })
        #expect(reasons["A"] == "carol has been waiting 3 d.")
        #expect(reasons["M1"] == "Approved and checks passed. Just hit merge.")
        #expect(reasons["M2"] == "Approved. Just hit merge.")
        #expect(reasons["M3"] == "Changes requested.")
        #expect(reasons["M4"] == "Conflicts.")
    }

    @Test func mentionsScoreBelowTheTopFive() {
        let onlyMentions = BoardBuilder.build(
            board: Fixtures.boardData(direct: [], anyone: [], mine: []),
            mentions: Fixtures.mentionsData(),
            now: Fixtures.now
        )
        #expect(onlyMentions.picks.map(\.item.id) == ["T1:mention", "T6:mention"])
        #expect(onlyMentions.picks[0].score == 71)
        #expect(abs(onlyMentions.picks[1].score - 65.75) < 0.001)
        #expect(onlyMentions.picks[0].verb == "Reply")
        #expect(onlyMentions.picks[0].reason == "bob mentioned you, 24 h without a reply.")
    }

    @Test func teamReviewScoresLowAndSaysWhy() {
        let teamOnly = BoardBuilder.build(
            board: Fixtures.boardData(direct: [], anyone: [Fixtures.reviewB], mine: []),
            mentions: nil,
            now: Fixtures.now
        )
        #expect(teamOnly.picks.map(\.score) == [47])
        #expect(teamOnly.picks.first?.verb == "Take a look")
        #expect(teamOnly.picks.first?.reason == "Requested from your team, waiting 4 d.")
        #expect(teamOnly.waitingCount == 0)
        #expect(teamOnly.startSummary == "Nobody is waiting on you directly. You could pick up one of these.")
    }

    @Test func oldRequestsStopGainingScore() {
        let ancient = Fixtures.pr("Z", number: 30, author: "carol", created: Fixtures.ago(days: 40))
        let board = BoardBuilder.build(
            board: Fixtures.boardData(direct: [ancient], anyone: [ancient], mine: []),
            mentions: nil,
            now: Fixtures.now
        )
        #expect(board.picks.map(\.score) == [120])
    }

    @Test func nothingScoringFallsBackToAssignedIssues() {
        let issues = (1...4).map { Fixtures.issue("F\($0)", number: 60 + $0, assignees: [Fixtures.me], updated: Fixtures.ago(days: 2)) }
        let board = BoardBuilder.build(
            board: Fixtures.boardData(direct: [], anyone: [], mine: [], assigned: issues, created: []),
            mentions: nil,
            now: Fixtures.now
        )
        #expect(board.picks.map(\.item.id) == ["F1", "F2", "F3"])
        #expect(board.picks.first?.verb == "Pick up")
        #expect(board.picks.first?.reason == "Assigned to you, last activity 2 d ago.")
        #expect(board.startSummary == "Nobody is waiting on you directly. You could pick up one of these.")
    }

    @Test func emptyBoardIsAllClear() {
        let board = BoardBuilder.build(
            board: Fixtures.boardData(direct: [], anyone: [], mine: [], assigned: [], created: []),
            mentions: nil,
            now: Fixtures.now
        )
        #expect(board.picks.isEmpty)
        #expect(board.startSummary == nil)
        #expect(board.waitingCount == 0)
    }
}

@Suite("Issues and their pull requests")
struct IssuePullTests {
    private func open(_ number: Int, draft: Bool = false) -> PullRequestStub {
        PullRequestStub(number: number, state: "OPEN", isDraft: draft)
    }

    private func issues() -> [IssueNode] {
        [
            Fixtures.issue("Open", number: 60, assignees: [Fixtures.me], labels: ["bug"], pulls: [
                PullRequestStub(number: 7, state: "MERGED"), open(8),
            ]),
            Fixtures.issue("Draft", number: 61, assignees: [Fixtures.me], pulls: [open(9, draft: true)]),
            Fixtures.issue("Merged", number: 62, assignees: [Fixtures.me], pulls: [PullRequestStub(number: 5, state: "MERGED")]),
            Fixtures.issue("Free", number: 63, assignees: [Fixtures.me]),
        ]
    }

    @Test func issueSaysWhichPullRequestWillCloseIt() {
        let board = BoardBuilder.build(
            board: Fixtures.boardData(assigned: issues(), created: []),
            mentions: nil,
            now: Fixtures.now
        )
        #expect(board.item(withID: "Open")?.labelTexts == ["in PR #8", "bug"])
        #expect(board.item(withID: "Draft")?.labelTexts == ["draft PR #9"])
        #expect(board.item(withID: "Merged")?.labelTexts == ["PR #5 merged"])
        #expect(board.item(withID: "Free")?.labelTexts == [])
        #expect(board.items(in: .assigned).filter(\.isInProgress).map(\.id) == ["Open", "Draft"])
    }

    @Test func issuesAlreadyInAPullRequestAreNotSuggested() {
        let board = BoardBuilder.build(
            board: Fixtures.boardData(direct: [], anyone: [], mine: [], assigned: issues(), created: []),
            mentions: nil,
            now: Fixtures.now
        )
        #expect(board.picks.map(\.item.id) == ["Merged", "Free"])
    }
}
