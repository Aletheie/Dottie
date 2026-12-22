import Testing
@testable import Dottie

struct BoardSectionTests {
    private let board = Fixtures.fullBoard()

    private static let states: [(pr: PullRequestNode, section: SectionKind, labels: [String])] = [
        (Fixtures.approvedPassing, .ready, ["approved", "checks passed"]),
        (Fixtures.approvedByReviewOnly, .ready, ["approved"]),
        (Fixtures.changesRequested, .needsAuthor, ["changes requested"]),
        (
            Fixtures.pr("R", number: 8, reviews: [.approved, .changesRequested]),
            .needsAuthor, ["changes requested"]
        ),
        (Fixtures.approvedConflicting, .needsAuthor, ["conflicts", "approved"]),
        (Fixtures.waitingOnBob, .withReviewers, ["waiting on bob", "idle, worth a nudge"]),
        (Fixtures.pr("N", number: 11, decision: .reviewRequired), .withReviewers, ["no reviewer"]),
        (
            Fixtures.pr(
                "W", number: 10, decision: .reviewRequired, checks: "EXPECTED",
                reviewers: ["a", "b"], teams: ["core", "web"], unresolved: 1
            ),
            .withReviewers, ["checks running", "waiting on a, b, core and others", "1 unresolved thread"]
        ),
        (Fixtures.approvedPending, .withReviewers, ["approved, checks running"]),
        (Fixtures.draft, .drafts, []),
    ]

    @Test(arguments: states)
    func myPullRequestLandsWhereItsStatePutsIt(pr: PullRequestNode, section: SectionKind, labels: [String]) throws {
        let item = try #require(Fixtures.board(mine: [pr]).allItems.first)
        #expect(item.kind == section)
        #expect(item.labelTexts == labels)
    }

    @Test func needsMeListsReasonsInOrderThenUnresolvedThreads() throws {
        let pr = Fixtures.pr(
            "X", number: 9, decision: .changesRequested, checks: "FAILURE",
            mergeable: "CONFLICTING", unresolved: 2
        )
        let item = try #require(Fixtures.board(mine: [pr]).item(withID: "X"))
        #expect(item.labelTexts == ["changes requested", "checks failing", "conflicts", "2 unresolved threads"])
        #expect(item.labels.map(\.isAlert) == [true, true, true, false])
    }

    @Test(arguments: [
        (Fixtures.pr("D", number: 12, checks: "ERROR", draft: true), "checks failing"),
        (Fixtures.pr("D", number: 12, mergeable: "CONFLICTING", draft: true), "conflicts"),
    ])
    func brokenDraftSaysWhatIsWrong(draft: PullRequestNode, label: String) {
        let board = Fixtures.board(mine: [draft])
        #expect(board.items(in: .drafts).map(\.labels) == [[ItemLabel(text: label, isAlert: true)]])
    }

    @Test func directRequestWinsOverTeamRequestWithoutDuplicates() {
        #expect(board.ids(in: .reviewDirect) == ["A"])
        #expect(board.ids(in: .reviewTeam) == ["B"])
    }

    @Test func directReviewCountsFromTheLatestRequestAddressedToMe() throws {
        let item = try #require(board.item(withID: "A"))
        #expect(item.since == Fixtures.ago(days: 3))
        #expect(item.isLate)
        #expect(item.author == "carol")
    }

    @Test func teamReviewCountsFromTheLatestRequestAndIsNeverLate() throws {
        let item = try #require(board.item(withID: "B"))
        #expect(item.since == Fixtures.ago(days: 4))
        #expect(!item.isLate)
    }

    @Test func draftReviewIsLabelledAndNotLate() throws {
        let pr = Fixtures.pr(
            "R", number: 22, author: "carol", checks: "FAILURE", mergeable: "CONFLICTING",
            draft: true, created: Fixtures.ago(days: 6)
        )
        let board = Fixtures.board(direct: [pr])
        let item = try #require(board.item(withID: "R"))
        #expect(item.labelTexts == ["draft", "checks failing", "conflicts"])
        #expect(!item.isLate)
        #expect(board.picks.isEmpty)
    }

    @Test func directReviewsAreOldestFirst() {
        let newer = Fixtures.pr("N", number: 23, author: "carol", created: Fixtures.ago(days: 1))
        let older = Fixtures.pr("O", number: 24, author: "carol", created: Fixtures.ago(days: 7))
        #expect(Fixtures.board(direct: [newer, older]).ids(in: .reviewDirect) == ["O", "N"])
    }

    @Test func issueAssignedAndCreatedShowsOnlyUnderAssigned() {
        #expect(board.ids(in: .assigned) == ["I1", "I2"])
        #expect(board.ids(in: .created) == ["I3", "I4"])
    }

    @Test func assignedIssueShowsTwoLabelsAndACreatedOneWhoHasIt() {
        #expect(board.item(withID: "I1")?.labelTexts == ["bug", "p1"])
        #expect(board.item(withID: "I3")?.labelTexts == ["unassigned"])
        #expect(board.item(withID: "I4")?.labelTexts == ["assigned to bob, carol"])
    }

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
        let board = BoardBuilder.build(board: data, mentions: MentionsResult(), now: Fixtures.now)
        let cut = try #require(board.section(.ready).truncation)
        #expect(cut == Truncation(shown: 7, total: 55))
        #expect(board.section(.drafts).truncation == cut)
        #expect(board.section(.assigned).truncation == nil)
        // The seven were sorted into four lists, so the note counts what was read, not the rows.
        #expect(cut.note(for: .ready)
            == "Dottie read the 7 most recently updated of your 55 open pull requests. Others may be missing here.")
        #expect(cut.note(for: .assigned) == "Showing the first 7 of 55.")
    }
}

@Suite("Start here")
struct RankingTests {
    @Test func picksAreTheFiveHighestScores() {
        let picks = Fixtures.fullBoard().picks
        #expect(picks.map(\.item.id) == ["A", "M2", "M1", "M3", "M4"])
        #expect(picks.map(\.score) == [98, 95, 95, 80, 72])
        #expect(picks.map(\.verb) == ["Review", "Merge", "Merge", "Fix", "Fix"])
        #expect(picks.map(\.reason) == [
            "carol has been waiting 3 d.",
            "Approved. Just hit merge.",
            "Approved and checks passed. Just hit merge.",
            "Changes requested.",
            "Conflicts.",
        ])
    }

    @Test func mentionsRankByHowLongTheyWait() {
        let picks = Fixtures.board(mentions: Fixtures.conversationNodes).picks
        #expect(picks.map(\.item.id) == ["T1:mention", "T6:mention"])
        #expect(picks.map(\.score) == [71, 65.75])
        #expect(picks.first?.verb == "Reply")
        #expect(picks.first?.reason == "bob mentioned you, 24 h without a reply.")
    }

    @Test func teamReviewScoresLowAndSaysWhy() {
        let board = Fixtures.board(team: [Fixtures.reviewB], assigned: [Fixtures.issueAssignedOnly])
        #expect(board.picks.map(\.score) == [47])
        #expect(board.picks.first?.verb == "Take a look")
        #expect(board.picks.first?.reason == "Requested from your team, waiting 4 d.")
        #expect(board.waitingCount == 0)
        #expect(board.startSummary == "Nobody is waiting on you directly. You could pick up one of these.")
    }

    @Test func nothingScoringFallsBackToAssignedIssues() {
        let issues = (1...4).map {
            Fixtures.issue("F\($0)", number: 60 + $0, assignees: [Fixtures.me], updated: Fixtures.ago(days: 2))
        }
        let board = Fixtures.board(assigned: issues)
        #expect(board.picks.map(\.item.id) == ["F1", "F2", "F3"])
        #expect(board.picks.first?.verb == "Pick up")
        #expect(board.picks.first?.reason == "Assigned to you, last activity 2 d ago.")
        #expect(board.startSummary == "Nobody is waiting on you directly. You could pick up one of these.")
    }

    @Test func emptyBoardIsAllClear() {
        let board = Fixtures.board()
        #expect(board.picks.isEmpty)
        #expect(board.startSummary == nil)
        #expect(board.waitingCount == 0)
    }
}

struct IssuePullTests {
    private func open(_ number: Int, draft: Bool = false) -> PullRequestStub {
        PullRequestStub(number: number, state: "OPEN", isDraft: draft)
    }

    private var board: Board {
        let merged = PullRequestStub(number: 5, state: "MERGED")
        return Fixtures.board(assigned: [
            Fixtures.issue("Open", number: 60, assignees: [Fixtures.me], labels: ["bug"], pulls: [merged, open(8)]),
            Fixtures.issue("Draft", number: 61, assignees: [Fixtures.me], pulls: [open(9, draft: true)]),
            Fixtures.issue("Merged", number: 62, assignees: [Fixtures.me], pulls: [merged]),
            Fixtures.issue("Free", number: 63, assignees: [Fixtures.me]),
        ])
    }

    @Test func issueSaysWhichPullRequestWillCloseIt() {
        #expect(board.item(withID: "Open")?.labelTexts == ["in PR #8", "bug"])
        #expect(board.item(withID: "Draft")?.labelTexts == ["draft PR #9"])
        #expect(board.item(withID: "Merged")?.labelTexts == ["PR #5 merged"])
        #expect(board.item(withID: "Free")?.labelTexts == [])
        #expect(board.items(in: .assigned).filter(\.isInProgress).map(\.id) == ["Open", "Draft"])
    }

    @Test func issuesAlreadyInAPullRequestAreNotSuggested() {
        #expect(board.picks.map(\.item.id) == ["Merged", "Free"])
    }
}

struct StackedAndReleaseTests {
    private let parent = Fixtures.pr("P1", number: 1, decision: .approved, checks: "SUCCESS", base: "main")
    private let child = Fixtures.pr(
        "P2", number: 2, decision: .approved, checks: "SUCCESS", base: "feat/menu", stackedOn: 1
    )

    @Test func stackedPullRequestWaitsForTheOneUnderIt() throws {
        // GitHub lists the newer, stacked one first.
        let board = Fixtures.board(mine: [child, parent])
        #expect(board.ids(in: .ready) == ["P1", "P2"])

        let stacked = try #require(board.item(withID: "P2"))
        #expect(stacked.mergesAfterParent)
        #expect(stacked.labelTexts == ["merge after #1", "approved", "checks passed"])
        #expect(board.item(withID: "P1")?.mergesAfterParent == false)

        #expect(board.picks.map(\.item.id) == ["P1"])
        #expect(board.count(for: .ready) == 1)
        #expect(board.waitingCount == 1)
    }

    @Test func aTallStackReadsFromTheBottomUp() {
        let third = Fixtures.pr(
            "P3", number: 3, decision: .approved, checks: "SUCCESS", base: "feat/more", stackedOn: 2
        )
        // Stacked on someone else's pull request: one step up, as far as my own stack goes.
        let aside = Fixtures.pr(
            "P9", number: 9, decision: .approved, checks: "SUCCESS", base: "feat/theirs", stackedOn: 500
        )
        let board = Fixtures.board(mine: [third, aside, child, parent])
        #expect(board.ids(in: .ready) == ["P1", "P9", "P2", "P3"])
        #expect(board.item(withID: "P3")?.labelTexts.first == "merge after #2")
        #expect(board.count(for: .ready) == 1)
    }

    @Test func stackedPullRequestThatNeedsMeStillCounts() throws {
        let stuck = Fixtures.pr("P3", number: 3, decision: .changesRequested, base: "feat/menu", stackedOn: 1)
        let board = Fixtures.board(mine: [stuck])
        let item = try #require(board.item(withID: "P3"))
        #expect(item.kind == .needsAuthor)
        #expect(item.labelTexts == ["stacked on #1", "changes requested"])
        #expect(!item.mergesAfterParent)
        #expect(board.waitingCount == 1)
    }

    @Test func branchWithoutAPullRequestOfItsOwnIsNamed() {
        let odd = Fixtures.pr("P4", number: 4, decision: .approved, checks: "SUCCESS", base: "feat/gone")
        let board = Fixtures.board(mine: [odd])
        #expect(board.item(withID: "P4")?.labelTexts == ["into feat/gone", "approved", "checks passed"])
        #expect(board.picks.first?.reason == "Approved and checks passed. Merges into feat/gone.")
    }

    @Test func releaseBranchComesFirstEverywhere() {
        let old = Fixtures.pr("OLD", number: 30, author: "carol", created: Fixtures.ago(days: 40))
        let hotfix = Fixtures.pr(
            "HOT", number: 31, author: "dave", base: "release/2.8", created: Fixtures.ago(hours: 2)
        )
        let mineReady = Fixtures.pr("M", number: 32, decision: .approved, checks: "SUCCESS")
        let mineRelease = Fixtures.pr("MR", number: 33, decision: .changesRequested, base: "release/2.8")
        let board = Fixtures.board(direct: [old, hotfix], mine: [mineReady, mineRelease])

        #expect(board.ids(in: .reviewDirect) == ["HOT", "OLD"])
        #expect(board.item(withID: "HOT")?.labelTexts == ["into release/2.8"])

        #expect(board.picks.map(\.item.id) == ["HOT", "MR", "OLD", "M"])
        // Two hours of waiting add half a point to the newer request; forty days stop at 40 points.
        #expect(board.picks.map(\.score) == [180.5, 180, 120, 95])
        #expect(board.picks.prefix(2).map(\.reason) == [
            "Goes into release/2.8. dave has been waiting 2 h.",
            "Goes into release/2.8. Changes requested.",
        ])
    }

    @Test func teamRequestForAReleaseStillOutranksOrdinaryWork() {
        let hotfix = Fixtures.pr(
            "HOT", number: 31, author: "dave", base: "release/2.8", requests: [(login: nil, at: Fixtures.ago(hours: 1))]
        )
        let mineReady = Fixtures.pr("M", number: 32, decision: .approved, checks: "SUCCESS")
        let board = Fixtures.board(team: [hotfix], mine: [mineReady])
        #expect(board.picks.map(\.item.id) == ["HOT", "M"])
    }

    @Test func openThreadsReplaceJustHitMerge() {
        let one = Fixtures.pr("T1", number: 40, decision: .approved, checks: "SUCCESS", unresolved: 1)
        let many = Fixtures.pr("T6", number: 41, decision: .approved, unresolved: 6)
        #expect(Fixtures.board(mine: [one, many]).picks.map(\.reason) == [
            "Approved and checks passed. 1 thread is still open.",
            "Approved. 6 threads are still open.",
        ])
    }

    @Test func mergeQueueAndBranchRulesKeepItOutOfReady() {
        var queued = Fixtures.pr("Q", number: 50, decision: .approved, checks: "SUCCESS")
        queued.isInMergeQueue = true
        let blocked = Fixtures.pr("B", number: 51, decision: .approved, checks: "SUCCESS", mergeState: "BLOCKED")
        let behind = Fixtures.pr("H", number: 52, decision: .approved, checks: "SUCCESS", mergeState: "BEHIND")
        let board = Fixtures.board(mine: [queued, blocked, behind])

        #expect(board.ids(in: .ready) == ["H"])
        #expect(board.item(withID: "Q")?.labelTexts == ["in the merge queue"])
        #expect(board.item(withID: "B")?.labelTexts == ["approved, blocked by a branch rule"])
        #expect(board.item(withID: "H")?.labelTexts == ["approved", "checks passed", "branch out of date"])
        #expect(board.picks.map(\.reason) == ["Approved and checks passed. Update the branch, then merge."])
    }
}
