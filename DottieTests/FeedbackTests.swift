import Foundation
import Testing
@testable import Dottie

@Suite("Review comments on my pull requests")
struct OpenCommentTests {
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

@Suite("Two approvals")
struct TwoApprovalTests {
    private func makeBoard(_ mine: [PullRequestNode], twoApprovalIDs: Set<String>) -> Board {
        BoardBuilder.build(
            board: Fixtures.boardData(direct: [], anyone: [], mine: mine, assigned: [], created: []),
            mentions: nil,
            twoApprovalIDs: twoApprovalIDs,
            now: Fixtures.now
        )
    }

    private let once = Fixtures.pr(
        "One", number: 9, decision: .approved, checks: "SUCCESS", reviews: [.approved], reviewers: ["carol"]
    )
    private let twice = Fixtures.pr(
        "Two", number: 10, decision: .approved, checks: "SUCCESS", reviews: [.approved, .commented, .approved]
    )

    @Test func oneApprovalIsEnoughUnlessAsked() {
        let board = makeBoard([once, twice], twoApprovalIDs: [])
        #expect(board.ids(in: .ready) == ["One", "Two"])
        #expect(board.item(withID: "One")?.labelTexts == ["approved", "checks passed"])
        #expect(board.item(withID: "Two")?.labelTexts == ["2 approvals", "checks passed"])
        #expect(board.item(withID: "One")?.waitsForTwoApprovals == false)
        #expect(board.picks.first { $0.item.id == "Two" }?.reason == "2 approvals and checks passed. Just hit merge.")
    }

    @Test func heldBackUntilTheSecondApproval() throws {
        let board = makeBoard([once, twice], twoApprovalIDs: ["One", "Two"])
        #expect(board.ids(in: .ready) == ["Two"])

        let item = try #require(board.item(withID: "One"))
        #expect(item.kind == .withReviewers)
        #expect(item.labelTexts == ["1 of 2 approvals", "waiting on carol"])
        #expect(item.waitsForTwoApprovals)
        #expect(board.waitingCount == 1)
        #expect(board.picks.map(\.item.id) == ["Two"])
    }

    @Test func labelsWhileWaitingForTheSecondOne() {
        let nobodyAsked = Fixtures.pr("A", number: 11, decision: .approved, checks: "PENDING", reviews: [.approved])
        let notReviewed = Fixtures.pr("B", number: 12, decision: .reviewRequired, reviewers: ["bob"])
        let board = makeBoard([nobodyAsked, notReviewed], twoApprovalIDs: ["A", "B"])
        #expect(board.item(withID: "A")?.labelTexts == ["1 of 2 approvals", "checks running", "nobody else is asked"])
        #expect(board.item(withID: "B")?.labelTexts == ["0 of 2 approvals", "waiting on bob"])
    }

    @Test func choiceIsForgottenOnceThePullRequestIsGone() {
        let data = Fixtures.boardData(mine: [once])
        #expect(TwoApprovals.pruned(["One", "Gone"], board: data, scopeIsAll: true) == ["One"])
        // Limited to some owners, the refresh never saw the rest.
        #expect(TwoApprovals.pruned(["One", "Gone"], board: data, scopeIsAll: false) == ["One", "Gone"])

        var cut = data
        cut.mine?.issueCount = 80
        #expect(TwoApprovals.pruned(["One", "Gone"], board: cut, scopeIsAll: true) == ["One", "Gone"])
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

@Suite("Review notes")
struct ReviewNoteTests {
    @Test(arguments: [
        "LGTM!",
        "lgtm, thanks ✅",
        "Looks good to me 👍",
        "Great work, this reads really well now. Thanks for sticking with it!",
        "Nothing to add from me.",
        "",
        "```\nif x { }\n```",
    ])
    func approvalThatOnlySignsOff(_ body: String) {
        #expect(ReviewNote.excerpt(of: body, isApproval: true) == nil)
    }

    @Test(arguments: [
        "Fine by me, hold it until the copy is final though",
        "Approving, one small nit about the empty cart.",
        "Looks good ✅ Will guests see this too?",
        "Please rename the two helpers, then go ahead",
        "Suggestion: nothing calls the old parser now, so I'd drop it here.",
        "Read it quickly. However, the importer wants the same change.",
        "Seems fine, but try it on a phone first.",
        "Left a few things inline, pre-approving",
    ])
    func approvalThatAsksForSomething(_ body: String) {
        #expect(ReviewNote.excerpt(of: body, isApproval: true) != nil)
    }

    @Test func wordsInsideOtherWordsAreNotCues() {
        #expect(!ReviewNote.asksForSomething("Solid unit tests, a rebuttal to my doubts. Notified the team."))
    }

    @Test func anyOtherReviewWithWordsCounts() {
        #expect(ReviewNote.excerpt(of: "Looks good to me", isApproval: false) == "Looks good to me")
        #expect(ReviewNote.excerpt(of: "  \n", isApproval: false) == nil)
    }

    @Test func noteIsAShortExcerpt() throws {
        let body = "One thing before you merge:\n\n> quoted line\n\n" + String(repeating: "word ", count: 80)
        let note = try #require(ReviewNote.excerpt(of: body, isApproval: true))
        #expect(note.hasPrefix("One thing before you merge: word word"))
        #expect(note.count <= 181)
    }

    @Test func wholeBodiesStopAtDecoding() throws {
        let json = """
        {"data": {"mine": {"nodes": [{"id": "P",
          "viewerLatestReview": {"submittedAt": "2027-01-10T08:00:00Z"},
          "commits": {"nodes": [
            {"commit": {"committedDate": "2027-01-11T08:00:00Z", "parents": {"totalCount": 1}}},
            {"commit": {"committedDate": "2027-01-14T08:00:00Z", "parents": {"totalCount": 2}}}]},
          "verdicts": {"nodes": [
            {"state": "APPROVED", "submittedAt": "2027-01-12T08:00:00Z",
             "author": {"__typename": "User", "login": "bob"}, "body": "Fine, but **rename** the flag first"},
            {"state": "APPROVED", "submittedAt": "2027-01-12T09:00:00Z",
             "author": {"__typename": "User", "login": "carol"}, "body": "LGTM!"}]},
          "latestReviews": {"nodes": [
            {"state": "COMMENTED", "submittedAt": "2027-01-12T10:00:00Z",
             "author": {"__typename": "Bot", "login": "review-bot"}, "body": "Changes recommended, please look"}]},
          "comments": {"nodes": [
            {"createdAt": "2027-01-12T11:00:00Z", "author": {"__typename": "User", "login": "dave"},
             "body": "Could this wait for the next release?"}]},
          "recentThreads": {"nodes": []}}]}}}
        """
        let envelope = try GitHubJSON.makeDecoder().decode(GraphQLEnvelope<FollowUpsData>.self, from: Data(json.utf8))
        let followUps = try #require(envelope.data)
        let activity = try #require(followUps.mine?.items.first)
        #expect(activity.verdicts?.items.map(\.note) == ["Fine, but rename the flag first", nil])
        #expect(activity.latestReviews?.items.map(\.note) == [nil])
        #expect(activity.lastChange == GitHubJSON.parseDate("2027-01-11T08:00:00Z"))

        let feedback = Feedback(activity, me: Fixtures.me)
        #expect(feedback.remarks.map(\.author) == ["bob", "dave"])
        #expect(feedback.approvalNote?.text == "Fine, but rename the flag first")

        let stored = String(decoding: try GitHubJSON.makeEncoder().encode(followUps), as: UTF8.self)
        #expect(!stored.contains("\"body\""))
        #expect(!stored.contains("**rename**"))
        let reloaded = try GitHubJSON.makeDecoder().decode(FollowUpsData.self, from: Data(stored.utf8))
        #expect(Feedback(try #require(reloaded.mine?.items.first), me: Fixtures.me) == feedback)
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
