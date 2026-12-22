import Foundation
import Testing
@testable import Dottie

@Suite("Applying a refresh")
@MainActor
struct AppModelRefreshTests {
    private let guess = Fixtures.followed(
        "F1", number: 70, myReview: .changesRequested, lastCommit: Fixtures.ago(hours: 5)
    )
    private let release = Fixtures.release("R", number: 90, commitAuthors: [Fixtures.me])

    private func makeModel(warnings: [String] = []) -> AppModel {
        AppModel.sample(
            board: Fixtures.boardData(),
            mentions: Fixtures.mentionsData(),
            followUps: Fixtures.followUps(reviewed: [guess]),
            releases: [release],
            now: Fixtures.now,
            warnings: warnings
        )
    }

    /// Everything succeeds and the lists are empty, except for what a test puts in.
    private func answers(
        board: Result<Fetched<BoardData>, GitHubError>? = nil,
        mentions: Result<Fetched<MentionsData>, GitHubError> = .success(Fetched(data: MentionsData())),
        followUps: Result<Fetched<FollowUpsData>, GitHubError> = .success(Fetched(data: FollowUpsData())),
        releases: Result<[PullRequestNode], GitHubError>? = .success([]),
        priorityBranchPrefix: String = "release/"
    ) -> BoardAnswers {
        BoardAnswers(
            board: board ?? .success(Fetched(data: boardData())),
            mentions: mentions,
            followUps: followUps,
            releases: releases,
            priorityBranchPrefix: priorityBranchPrefix
        )
    }

    private func boardData(direct: [PullRequestNode] = [], mine: [PullRequestNode] = []) -> BoardData {
        Fixtures.boardData(direct: direct, anyone: [], mine: mine, assigned: [], created: [])
    }

    @Test func firstAnswersReplaceTheError() {
        let model = AppModel.sample(board: nil, now: Fixtures.now, error: .notSignedIn)
        model.apply(answers(
            board: .success(Fetched(data: boardData(direct: [Fixtures.reviewA]))),
            mentions: .success(Fetched(data: Fixtures.mentionsData())),
            followUps: .success(Fetched(data: Fixtures.followUps(reviewed: [guess]))),
            releases: .success([release])
        ))
        #expect(model.error == nil)
        #expect(model.hasData)
        #expect(model.warnings.isEmpty)
        #expect(model.board.ids(in: .reviewDirect) == ["R", "A"])
        #expect(model.board.ids(in: .mentions) == ["T1:mention", "T6:mention"])
        #expect(model.board.ids(in: .maybe) == ["F1:maybe"])
    }

    @Test func failedBoardKeepsWhatIsOnScreen() {
        let model = makeModel(warnings: ["An earlier warning"])
        let before = model.board
        model.apply(answers(board: .failure(.timeout)))
        #expect(model.error == .timeout)
        #expect(model.board == before)
        #expect(model.warnings == ["An earlier warning"])
    }

    @Test func failedMentionsKeepTheLastKnownOnes() {
        let model = makeModel()
        model.apply(answers(mentions: .failure(.timeout)))
        #expect(model.warnings == [
            "Couldn't load mentions (GitHub didn't respond in time). Showing the last known state.",
        ])
        #expect(model.board.ids(in: .mentions) == ["T1:mention", "T6:mention"])
        #expect(model.board.ids(in: .reviewDirect).isEmpty)
        #expect(model.board.ids(in: .maybe).isEmpty)
    }

    @Test func failedFollowUpsKeepTheLastKnownOnesAndTheReleases() {
        let model = makeModel()
        model.apply(answers(followUps: .failure(.rateLimited), releases: nil))
        #expect(model.warnings == [
            "Couldn't check for follow-ups (GitHub is limiting requests). Showing the last known state.",
        ])
        #expect(model.board.ids(in: .maybe) == ["F1:maybe"])
        #expect(model.board.ids(in: .reviewDirect) == ["R"])
        #expect(model.board.ids(in: .mentions).isEmpty)
    }

    @Test func failedReleasesKeepTheLastKnownOnes() {
        let model = makeModel()
        model.apply(answers(releases: .failure(.timeout)))
        #expect(model.warnings == [
            "Couldn't check for open releases (GitHub didn't respond in time). Showing the last known state.",
        ])
        #expect(model.board.ids(in: .reviewDirect) == ["R"])
        #expect(model.board.ids(in: .maybe).isEmpty)
    }

    @Test func theSameLeftOutPartIsReportedOnce() {
        let model = makeModel(warnings: ["An earlier warning"])
        model.apply(answers(
            board: .success(Fetched(data: boardData(), warning: "No access to acme")),
            mentions: .success(Fetched(data: MentionsData(), warning: "No access to acme")),
            followUps: .success(Fetched(data: FollowUpsData(), warning: "Too many comments"))
        ))
        #expect(model.warnings == [
            "GitHub left some parts out: No access to acme",
            "GitHub left some parts out: Too many comments",
        ])
    }

    @Test func releasesAskedForWithAnEarlierPrefixAreDropped() {
        let model = makeModel()
        model.setPriorityBranchPrefix("hotfix/")
        #expect(model.board.ids(in: .reviewDirect) == ["A"])

        model.apply(answers(releases: .success([release]), priorityBranchPrefix: "release/"))
        #expect(model.board.ids(in: .reviewDirect).isEmpty)

        model.apply(answers(releases: .failure(.timeout), priorityBranchPrefix: "release/"))
        #expect(model.warnings.isEmpty)
    }

    @Test func selectionGoesWithAnItemThatLeft() {
        let model = makeModel()
        model.selectedItemID = "A"
        model.apply(answers())
        #expect(model.selectedItemID == nil)
    }

    // MARK: What the user hid or held back

    private var everything: BoardAnswers {
        answers(
            board: .success(Fetched(data: boardData(direct: [Fixtures.reviewA]))),
            mentions: .success(Fetched(data: Fixtures.mentionsData())),
            followUps: .success(Fetched(data: Fixtures.followUps(reviewed: [guess])))
        )
    }

    /// As after a launch without a cache: the items are hidden, but no answer has shown them yet.
    private func makeModelHiding(_ ids: [String]) throws -> AppModel {
        let model = AppModel.sample(board: nil, now: Fixtures.now)
        for id in ids {
            model.hide(try #require(makeModel().board.item(withID: id)))
        }
        return model
    }

    @Test func hiddenItemsThatLeftTheAnswersAreForgotten() throws {
        let model = try makeModelHiding(["A", "T1:mention", "F1:maybe"])
        model.apply(answers())
        model.apply(everything)
        #expect(model.board.hiddenIDs.isEmpty)
    }

    @Test func hiddenItemsStillInTheAnswersStayHidden() throws {
        let model = try makeModelHiding(["A", "T1:mention", "F1:maybe"])
        model.apply(everything)
        model.apply(everything)
        #expect(model.board.hiddenIDs == ["A", "T1:mention", "F1:maybe"])
    }

    @Test func failedRequestForgetsNothingOfItsKind() throws {
        let model = try makeModelHiding(["A", "T1:mention", "F1:maybe"])
        model.apply(answers(mentions: .failure(.timeout)))
        model.apply(everything)
        #expect(model.board.hiddenIDs == ["T1:mention"])

        let other = try makeModelHiding(["A", "T1:mention", "F1:maybe"])
        other.apply(answers(followUps: .failure(.timeout), releases: nil))
        other.apply(everything)
        #expect(other.board.hiddenIDs == ["F1:maybe"])
    }

    @Test func boardOfOneOwnerForgetsNothing() throws {
        let model = try makeModelHiding(["A", "T1:mention", "F1:maybe"])
        model.scope = OwnerScope(owners: [RepositoryOwner(login: "acme")])
        model.apply(answers())
        model.apply(everything)
        #expect(model.board.hiddenIDs == ["A", "T1:mention", "F1:maybe"])
    }

    @Test func holdForASecondApprovalEndsWithThePullRequest() {
        let approved = Result<Fetched<BoardData>, GitHubError>.success(
            Fetched(data: boardData(mine: [Fixtures.approvedPassing]))
        )
        let model = AppModel.sample(board: nil, twoApprovalIDs: ["M1"], now: Fixtures.now)
        model.apply(answers(board: approved))
        #expect(model.board.ids(in: .withReviewers) == ["M1"])

        model.apply(answers())
        model.apply(answers(board: approved))
        #expect(model.board.ids(in: .ready) == ["M1"])
    }
}
