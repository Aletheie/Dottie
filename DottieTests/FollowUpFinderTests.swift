import Testing
@testable import Dottie

@Suite("Maybe list")
struct FollowUpFinderTests {
    private func approved(_ id: String, _ number: Int) -> PullRequestNode {
        Fixtures.pr(id, number: number, decision: .approved, checks: "SUCCESS")
    }

    private func reasons(_ board: Board) -> [String: String] {
        Dictionary(uniqueKeysWithValues: board.items(in: .maybe).map { ($0.id, $0.reason ?? "") })
    }

    // MARK: Other people's pull requests

    @Test func newCommitsAfterIRequestedChangesAreAGuess() throws {
        let pushed = Fixtures.followed(
            "F1", number: 70, myReview: .changesRequested, lastCommit: Fixtures.ago(hours: 5)
        )
        let untouched = Fixtures.followed(
            "F2", number: 71, myReview: .changesRequested, lastCommit: Fixtures.ago(days: 4)
        )
        let stillDraft = Fixtures.followed(
            "F3", number: 72, draft: true, myReview: .changesRequested, lastCommit: Fixtures.ago(hours: 5)
        )
        let dismissed = Fixtures.followed("F4", number: 73, myReview: .dismissed, lastCommit: Fixtures.ago(hours: 1))
        let board = Fixtures.board(followUps: Fixtures.followUps(reviewed: [pushed, untouched, stillDraft, dismissed]))

        #expect(reasons(board) == [
            "F1:maybe": "New commits since you requested changes.",
            "F4:maybe": "New commits since your review, which was dismissed.",
        ])
        let item = try #require(board.item(withID: "F1:maybe"))
        #expect(item.kind == .maybe)
        #expect(item.isUncertain)
        #expect(item.since == Fixtures.ago(hours: 5))
        #expect(item.author == "carol")
        #expect(board.ids(in: .maybe) == ["F4:maybe", "F1:maybe"])
    }

    @Test func repliesToMyReviewCommentsAreAGuess() {
        let answered = Fixtures.followed("F1", number: 70, myReview: .commented, threads: [
            Fixtures.thread(openedBy: Fixtures.me, lastBy: "carol", at: Fixtures.ago(hours: 3)),
            Fixtures.thread(openedBy: "Anna-Test", lastBy: "carol", at: Fixtures.ago(hours: 9)),
            Fixtures.thread(openedBy: Fixtures.me, lastBy: Fixtures.me, at: Fixtures.ago(hours: 1)),
            Fixtures.thread(openedBy: "bob", lastBy: "carol", at: Fixtures.ago(hours: 1)),
            Fixtures.thread(openedBy: Fixtures.me, lastBy: "carol", at: Fixtures.ago(hours: 2), resolved: true),
        ])
        let approved = Fixtures.followed("F2", number: 71, myReview: .approved, threads: [
            Fixtures.thread(openedBy: Fixtures.me, lastBy: "carol", at: Fixtures.ago(hours: 3)),
        ])
        let board = Fixtures.board(followUps: Fixtures.followUps(reviewed: [answered, approved]))

        #expect(reasons(board) == ["F1:maybe": "2 replies to your review comments."])
        #expect(board.item(withID: "F1:maybe")?.since == Fixtures.ago(hours: 9))
    }

    @Test func commentsAfterMineAreGuesses() {
        let pull = Fixtures.followed("F1", number: 70, comments: [
            Fixtures.said(Fixtures.me, at: Fixtures.ago(days: 2)),
            Fixtures.said("ci-bot[bot]", at: Fixtures.ago(days: 1), bot: true),
            Fixtures.said("dave", at: Fixtures.ago(hours: 6)),
        ])
        let quiet = Fixtures.followed("F2", number: 71, comments: [
            Fixtures.said("dave", at: Fixtures.ago(days: 2)),
            Fixtures.said(Fixtures.me, at: Fixtures.ago(days: 1)),
        ])
        let issue = Fixtures.issue("I9", number: 90, author: "bob", comments: [
            Fixtures.said(Fixtures.me, at: Fixtures.ago(days: 5)),
            Fixtures.said("bob", at: Fixtures.ago(days: 3)),
            Fixtures.said("erin", at: Fixtures.ago(days: 2)),
        ])
        let neverSpoke = Fixtures.issue("I8", number: 91, author: "bob", comments: [
            Fixtures.said("bob", at: Fixtures.ago(days: 3)),
        ])
        let board = Fixtures.board(followUps: Fixtures.followUps(involved: [pull, quiet], talked: [issue, neverSpoke]))

        #expect(reasons(board) == [
            "F1:maybe": "dave commented after you.",
            "I9:maybe": "2 comments came after yours.",
        ])
        #expect(board.item(withID: "I9:maybe")?.since == Fixtures.ago(days: 3))
    }

    @Test func oldFollowUpsAreHistory() {
        let stale = Fixtures.followed(
            "F1", number: 70, myReview: .changesRequested,
            reviewedAt: Fixtures.ago(days: 90), lastCommit: Fixtures.ago(days: 45)
        )
        #expect(Fixtures.board(followUps: Fixtures.followUps(reviewed: [stale])).items(in: .maybe).isEmpty)
    }

    @Test func bringingABranchUpToDateIsNotANewCommit() {
        let merged = Fixtures.followed(
            "F1", number: 70, myReview: .changesRequested,
            lastCommit: Fixtures.ago(days: 4), broughtUpToDate: Fixtures.ago(hours: 5)
        )
        #expect(Fixtures.board(followUps: Fixtures.followUps(reviewed: [merged])).items(in: .maybe).isEmpty)
    }

    // MARK: My own pull requests

    @Test func commentsOnMyPullRequestAfterMyLastChangeAreGuesses() {
        let withReviewers = Fixtures.pr("W", number: 80, decision: .reviewRequired, reviewers: ["bob"])
        let answered = Fixtures.pr("W2", number: 81, decision: .reviewRequired, reviewers: ["bob"])
        let ready = Fixtures.pr("R", number: 82, decision: .approved, checks: "SUCCESS")
        let said = Fixtures.followUps(mine: [
            Fixtures.activity("W", comments: [
                Fixtures.said("ci-bot[bot]", at: Fixtures.ago(hours: 9), bot: true),
                Fixtures.said("dave", at: Fixtures.ago(hours: 7), note: "Does this also cover the old carts"),
            ]),
            Fixtures.activity("W2", comments: [
                Fixtures.said("dave", at: Fixtures.ago(hours: 7)),
                Fixtures.said(Fixtures.me, at: Fixtures.ago(hours: 6)),
            ]),
            Fixtures.activity("R", comments: [
                Fixtures.said("dave", at: Fixtures.ago(hours: 8)),
                Fixtures.said("erin", at: Fixtures.ago(hours: 3)),
            ]),
        ])
        let board = Fixtures.board(mine: [withReviewers, answered, ready], followUps: said)

        #expect(reasons(board) == [
            "W:maybe": "dave commented after your last change.",
            "R:maybe": "2 comments came after your last change.",
        ])
        #expect(board.item(withID: "W:maybe")?.quote == "Does this also cover the old carts")
        #expect(board.item(withID: "R:maybe")?.since == Fixtures.ago(hours: 8))
        #expect(board.item(withID: "W")?.kind == .withReviewers)
        #expect(board.item(withID: "R")?.kind == .ready)
    }

    @Test func approvalWithANoteIsAlsoAGuess() throws {
        let noted = Fixtures.pr("N", number: 80, decision: .approved, checks: "SUCCESS", reviews: [.approved])
        let plain = Fixtures.pr("P", number: 81, decision: .approved, checks: "SUCCESS", reviews: [.approved])
        let said = Fixtures.followUps(mine: [
            Fixtures.activity("N", verdicts: [
                Fixtures.review("bob", .approved, at: Fixtures.ago(hours: 4), note: "Fine, but rename the flag first"),
            ]),
            // An approval that only signs off decodes without a note.
            Fixtures.activity("P", verdicts: [Fixtures.review("bob", .approved, at: Fixtures.ago(hours: 4))]),
        ])
        let board = Fixtures.board(mine: [noted, plain], followUps: said)

        #expect(reasons(board) == ["N:maybe": "bob approved with a note."])
        let guess = try #require(board.item(withID: "N:maybe"))
        #expect(guess.quote == "Fine, but rename the flag first")
        #expect(guess.since == Fixtures.ago(hours: 4))

        let item = try #require(board.item(withID: "N"))
        #expect(item.kind == .ready)
        #expect(item.labelTexts == ["approved", "checks passed", "note from bob"])
        let pick = try #require(board.picks.first { $0.item.id == "N" })
        #expect(pick.reason == "Approved and checks passed. bob left a note with the approval.")
        #expect(board.item(withID: "P")?.labelTexts == ["approved", "checks passed"])
    }

    @Test func commentRightAfterApprovingCountsAsItsNote() {
        let approval = Fixtures.review("bob", .approved, at: Fixtures.ago(hours: 4))
        let said = Fixtures.followUps(mine: [
            Fixtures.activity("A", comments: [
                Fixtures.said("bob", at: Fixtures.ago(hours: 3.9), note: "Hold this until the copy is final, please"),
            ], verdicts: [approval]),
            Fixtures.activity("B", comments: [
                Fixtures.said("bob", at: Fixtures.ago(hours: 3.9), note: "Thanks for the quick turnaround!"),
            ], verdicts: [approval]),
            // Said before approving: the approval settled it.
            Fixtures.activity("C", comments: [
                Fixtures.said("bob", at: Fixtures.ago(hours: 20), note: "On my list for this week"),
            ], verdicts: [approval]),
        ])
        let board = Fixtures.board(mine: [approved("A", 80), approved("B", 81), approved("C", 82)], followUps: said)

        #expect(reasons(board) == ["A:maybe": "bob approved with a note."])
        #expect(board.item(withID: "A:maybe")?.quote == "Hold this until the copy is final, please")
        #expect(board.item(withID: "A")?.labelTexts.contains("note from bob") == true)
    }

    @Test func onlyAChangeOrAReplyAnswersANote() {
        let note = Fixtures.review("bob", .approved, at: Fixtures.ago(hours: 6), note: "One nit about the naming")
        let said = Fixtures.followUps(mine: [
            Fixtures.activity("Merged", broughtUpToDate: Fixtures.ago(hours: 1), verdicts: [note]),
            Fixtures.activity("Pushed", lastCommit: Fixtures.ago(hours: 2), verdicts: [note]),
            Fixtures.activity(
                "Replied", comments: [Fixtures.said(Fixtures.me, at: Fixtures.ago(hours: 2))], verdicts: [note]
            ),
            Fixtures.activity("InThread", verdicts: [note], repliedInReview: Fixtures.ago(hours: 2)),
        ])
        let board = Fixtures.board(
            mine: [approved("Merged", 80), approved("Pushed", 81), approved("Replied", 82), approved("InThread", 83)],
            followUps: said
        )
        #expect(board.ids(in: .maybe) == ["Merged:maybe"])
    }

    @Test func reviewWithWordsButNoVerdictIsAGuess() {
        let withReviewers = Fixtures.pr("W", number: 80, decision: .reviewRequired, reviewers: ["bob"])
        let said = Fixtures.followUps(mine: [
            Fixtures.activity("W", reviews: [
                Fixtures.review("dave", .commented, at: Fixtures.ago(hours: 5), note: "Shouldn't the worker do this?"),
                // Only a wrapper around review comments; the threads speak for it.
                Fixtures.review("erin", .commented, at: Fixtures.ago(hours: 4)),
            ]),
        ])
        let board = Fixtures.board(mine: [withReviewers], followUps: said)
        #expect(reasons(board) == ["W:maybe": "dave commented after your last change."])
        #expect(board.item(withID: "W:maybe")?.quote == "Shouldn't the worker do this?")
    }

    @Test func pullRequestThatNeedsMeIsNotAGuessToo() throws {
        let approved = Fixtures.pr("X", number: 80, decision: .approved, checks: "SUCCESS")
        let said = Fixtures.followUps(mine: [
            Fixtures.activity(
                "X",
                threads: [Fixtures.thread(openedBy: "bob", lastBy: "bob", at: Fixtures.ago(hours: 6))],
                verdicts: [
                    Fixtures.review("bob", .approved, at: Fixtures.ago(hours: 6), note: "Two small things inline"),
                ]
            ),
        ])
        let board = Fixtures.board(mine: [approved], followUps: said)
        #expect(board.items(in: .maybe).isEmpty)
        let item = try #require(board.item(withID: "X"))
        #expect(item.kind == .needsAuthor)
        #expect(item.quote == "bob: Two small things inline")
    }

    // MARK: What stays out

    @Test func itemListedForAFirmerReasonIsNotAGuess() {
        let requested = Fixtures.followed(
            "A", number: 20, myReview: .changesRequested, lastCommit: Fixtures.ago(hours: 5)
        )
        let mentioned = Fixtures.issue("T1", number: 50, author: "bob", comments: [
            Fixtures.said(Fixtures.me, at: Fixtures.ago(days: 4)),
            Fixtures.said("bob", at: Fixtures.ago(days: 1)),
        ])
        let board = Fixtures.board(
            direct: [Fixtures.reviewA],
            mentions: [Fixtures.unansweredMention],
            followUps: Fixtures.followUps(reviewed: [requested], talked: [mentioned])
        )
        #expect(board.items(in: .maybe).isEmpty)
        #expect(board.ids(in: .reviewDirect) == ["A"])
        #expect(board.ids(in: .mentions) == ["T1:mention"])
    }

    @Test func guessesNeverCountOrRank() {
        let pushed = Fixtures.followed(
            "F1", number: 70, myReview: .changesRequested, lastCommit: Fixtures.ago(hours: 5)
        )
        let board = Fixtures.board(followUps: Fixtures.followUps(reviewed: [pushed]))
        #expect(board.count(for: .maybe) == 1)
        #expect(board.waitingCount == 0)
        #expect(board.picks.isEmpty)
        #expect(board.maybePreview.map(\.id) == ["F1:maybe"])
        #expect(board.ownerLogins.isEmpty)
    }

    // MARK: Assigned pull requests

    @Test func pullRequestAssignedToMeSitsWithTheAssignedIssues() throws {
        let handedOver = Fixtures.followed("H", number: 75, author: "dave", assignees: ["Anna-Test", "bob"])
        let notMine = Fixtures.followed("N", number: 76, author: "dave", assignees: ["bob"])
        let alsoRequested = Fixtures.followed("A", number: 20, assignees: [Fixtures.me])
        let board = Fixtures.board(
            direct: [Fixtures.reviewA],
            assigned: [Fixtures.issueBoth],
            followUps: Fixtures.followUps(reviewed: [handedOver], involved: [handedOver, notMine, alsoRequested])
        )
        #expect(board.ids(in: .assigned) == ["H", "I1"])
        let item = try #require(board.item(withID: "H"))
        #expect(item.labelTexts == ["pull request"])
        #expect(item.author == "dave")
        #expect(board.ids(in: .reviewDirect) == ["A"])
    }
}
