import Testing
@testable import Dottie

@MainActor
struct AppModelRefreshTests {
    private static let guess = Fixtures.followed(
        "F1", number: 70, myReview: .changesRequested, lastCommit: Fixtures.ago(hours: 5)
    )
    private static let release = Fixtures.release("R", number: 90, commitAuthors: [Fixtures.me])

    private static let everything = answers(
        board: .success(Fetched(data: boardData(direct: [Fixtures.reviewA]))),
        mentions: .success(Fetched(data: Fixtures.mentionsData())),
        followUps: .success(Fetched(data: Fixtures.followUps(reviewed: [guess]))),
        releases: .success([release])
    )

    private nonisolated static func answers(
        board: Result<Fetched<BoardData>, GitHubError> = .success(Fetched(data: boardData())),
        mentions: Result<Fetched<MentionsData>, GitHubError> = .success(Fetched(data: MentionsData())),
        followUps: Result<Fetched<FollowUpsData>, GitHubError> = .success(Fetched(data: FollowUpsData())),
        releases: Result<[PullRequestNode], GitHubError>? = .success([]),
        priorityBranchPrefix: String = "release/"
    ) -> BoardAnswers {
        BoardAnswers(
            board: board,
            mentions: mentions,
            followUps: followUps,
            releases: releases,
            priorityBranchPrefix: priorityBranchPrefix
        )
    }

    private nonisolated static func boardData(
        direct: [PullRequestNode] = [],
        mine: [PullRequestNode] = []
    ) -> BoardData {
        Fixtures.boardData(direct: direct, anyone: [], mine: mine, assigned: [], created: [])
    }

    private func makeModel(warnings: [String] = []) -> AppModel {
        AppModel.sample(
            board: Fixtures.boardData(),
            mentions: Fixtures.mentionsData(),
            followUps: Fixtures.followUps(reviewed: [Self.guess]),
            releases: [Self.release],
            now: Fixtures.now,
            warnings: warnings
        )
    }

    /// No board is loaded: a failed request would keep its old items on one, so nothing would be missing.
    private func makeModelWithHiddenItems() throws -> AppModel {
        let model = AppModel.sample(board: nil, now: Fixtures.now)
        let board = makeModel().board
        for id in ["A", "T1:mention", "F1:maybe"] {
            model.hide(try #require(board.item(withID: id)))
        }
        return model
    }

    @Test func firstAnswersReplaceTheError() {
        let model = AppModel.sample(board: nil, now: Fixtures.now, error: .notSignedIn)
        model.apply(Self.everything)
        #expect(model.error == nil)
        #expect(model.hasData)
        #expect(model.warnings.isEmpty)
        #expect(model.board.allItems.map(\.id) == ["R", "A", "T1:mention", "T6:mention", "F1:maybe"])
    }

    @Test func failedBoardKeepsWhatIsOnScreen() {
        let model = makeModel(warnings: ["An earlier warning"])
        let before = model.board
        model.apply(Self.answers(board: .failure(.timeout)))
        #expect(model.error == .timeout)
        #expect(model.board == before)
        #expect(model.warnings == ["An earlier warning"])
    }

    @Test(arguments: [
        (
            answers(mentions: .failure(.timeout)),
            ["T1:mention", "T6:mention"],
            "Couldn't load mentions (GitHub didn't respond in time). Showing the last known state."
        ),
        (
            answers(followUps: .failure(.rateLimited), releases: nil),
            ["R", "F1:maybe"],
            "Couldn't check for follow-ups (GitHub is limiting requests). Showing the last known state."
        ),
        (
            answers(releases: .failure(.timeout)),
            ["R"],
            "Couldn't check for open releases (GitHub didn't respond in time). Showing the last known state."
        ),
    ])
    func failedPartKeepsItsLastKnownItems(answers: BoardAnswers, kept: [String], warning: String) {
        let model = makeModel()
        model.apply(answers)
        #expect(model.board.allItems.map(\.id) == kept)
        #expect(model.warnings == [warning])
    }

    @Test func theSameLeftOutPartIsReportedOnce() {
        let model = makeModel(warnings: ["An earlier warning"])
        model.apply(Self.answers(
            board: .success(Fetched(data: Self.boardData(), warning: "No access to acme")),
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

        model.apply(Self.answers(releases: .success([Self.release]), priorityBranchPrefix: "release/"))
        #expect(model.board.ids(in: .reviewDirect).isEmpty)

        model.apply(Self.answers(releases: .failure(.timeout), priorityBranchPrefix: "release/"))
        #expect(model.warnings.isEmpty)
    }

    @Test func selectionGoesWithAnItemThatLeft() {
        let model = makeModel()
        model.selectedItemID = "A"
        model.apply(Self.answers())
        #expect(model.selectedItemID == nil)
    }

    @Test(arguments: [
        (answers(mentions: .failure(.timeout)), "T1:mention"),
        (answers(followUps: .failure(.timeout), releases: nil), "F1:maybe"),
    ])
    func hiddenItemThatLeftIsForgottenUnlessItsRequestFailed(answers: BoardAnswers, kept: String) throws {
        let model = try makeModelWithHiddenItems()
        model.apply(answers)
        model.apply(Self.everything)
        #expect(model.board.hiddenIDs == [kept])
    }

    @Test func boardOfOneOwnerForgetsNoHiddenItem() throws {
        let model = try makeModelWithHiddenItems()
        model.scope = OwnerScope(owners: [RepositoryOwner(login: "acme")])
        model.apply(Self.answers())
        model.apply(Self.everything)
        #expect(model.board.hiddenIDs == ["A", "T1:mention", "F1:maybe"])
    }

    @Test func holdForASecondApprovalEndsWithThePullRequest() {
        let approved = Self.answers(board: .success(Fetched(data: Self.boardData(mine: [Fixtures.approvedPassing]))))
        let model = AppModel.sample(board: nil, twoApprovalIDs: ["M1"], now: Fixtures.now)
        model.apply(approved)
        #expect(model.board.ids(in: .withReviewers) == ["M1"])

        model.apply(Self.answers())
        model.apply(approved)
        #expect(model.board.ids(in: .ready) == ["M1"])
    }
}
