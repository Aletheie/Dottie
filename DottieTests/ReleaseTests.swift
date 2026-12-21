import Foundation
import Testing
@testable import Dottie

@Suite("Open releases")
struct ReleaseTests {
    private func makeBoard(
        releases: [PullRequestNode],
        direct: [PullRequestNode] = [],
        mine: [PullRequestNode] = [],
        priorityBranchPrefix: String = PriorityBranch.defaultPrefix
    ) -> Board {
        BoardBuilder.build(
            board: Fixtures.boardData(direct: direct, anyone: direct, mine: mine, assigned: [], created: []),
            mentions: nil,
            followUps: Fixtures.followUps(),
            releases: releases,
            priorityBranchPrefix: priorityBranchPrefix,
            now: Fixtures.now
        )
    }

    @Test func standingDependsOnMyCommitsAndMyApproval() {
        let mine = Fixtures.release("R", number: 90, commitAuthors: ["bob", "Anna-Test", "carol"])
        let approved = Fixtures.release("R", number: 90, commitAuthors: ["bob", Fixtures.me], myReview: .approved)
        let commented = Fixtures.release("R", number: 90, commitAuthors: ["bob", Fixtures.me], myReview: .commented)
        let others = Fixtures.release("R", number: 90, commitAuthors: ["bob", "carol"])
        let long = Fixtures.release("R", number: 90, commitAuthors: ["bob", "carol"], totalCommits: 240)
        let myOwn = Fixtures.release("R", number: 90, commitAuthors: [Fixtures.me], author: Fixtures.me)

        #expect(ReleaseFinder.standing(of: mine, me: Fixtures.me) == .needsReview)
        #expect(ReleaseFinder.standing(of: approved, me: Fixtures.me) == .nothing)
        #expect(ReleaseFinder.standing(of: commented, me: Fixtures.me) == .needsReview)
        #expect(ReleaseFinder.standing(of: others, me: Fixtures.me) == .nothing)
        #expect(ReleaseFinder.standing(of: long, me: Fixtures.me) == .unsure)
        #expect(ReleaseFinder.standing(of: myOwn, me: Fixtures.me) == .nothing)
        #expect(ReleaseFinder.standing(of: mine, me: "") == .nothing)
    }

    @Test func releaseWithMyChangesIsTheFirstThingToDo() throws {
        let release = Fixtures.release("R", number: 90, commitAuthors: ["bob", Fixtures.me])
        let old = Fixtures.pr("OLD", number: 30, author: "carol", created: Fixtures.ago(days: 40))
        let ready = Fixtures.pr("M", number: 32, decision: .approved, checks: "SUCCESS")
        let board = makeBoard(releases: [release], direct: [old], mine: [ready])

        #expect(board.ids(in: .reviewDirect) == ["R", "OLD"])
        let item = try #require(board.item(withID: "R"))
        #expect(item.labelTexts == ["release", "your changes are in it"])
        #expect(item.carriesMyChanges)
        #expect(board.item(withID: "OLD")?.carriesMyChanges == false)
        #expect(item.target == .fromRelease("release/v2.8.0"))
        #expect(item.since == Fixtures.ago(hours: 3))
        #expect(Notifier.message(for: [item]) == "A release with your changes: \(item.title) (acme/app #90).")

        #expect(board.picks.map(\.item.id) == ["R", "OLD", "M"])
        #expect(board.picks[0].verb == "Review")
        #expect(board.picks[0].reason == "A release. Your changes are in it, open for 3 h.")
        #expect(board.picks[0].score == 180.75)
        #expect(board.waitingCount == 3)
    }

    @Test func releaseWithoutMyChangesOrAlreadyApprovedStaysAway() {
        let others = Fixtures.release("R1", number: 90, commitAuthors: ["bob"])
        let approved = Fixtures.release("R2", number: 91, commitAuthors: [Fixtures.me], myReview: .approved)
        let board = makeBoard(releases: [others, approved])
        #expect(board.items(in: .reviewDirect).isEmpty)
        #expect(board.items(in: .maybe).isEmpty)
        #expect(board.waitingCount == 0)
    }

    @Test func releaseTooLongToReadIsAGuess() throws {
        let long = Fixtures.release("R", number: 90, commitAuthors: ["bob", "carol"], totalCommits: 240)
        let board = makeBoard(releases: [long])
        #expect(board.items(in: .reviewDirect).isEmpty)
        let item = try #require(board.item(withID: "R:maybe"))
        #expect(item.reason == "An open release, too long to tell whether your changes are in it.")
        #expect(board.waitingCount == 0)
    }

    @Test func releaseAlsoAskedByNameIsListedOnce() {
        var release = Fixtures.release("R", number: 90, commitAuthors: [Fixtures.me])
        release.timelineItems = Connection([TimelineNode(
            createdAt: Fixtures.ago(hours: 2),
            requestedReviewer: UserRef(login: Fixtures.me)
        )])
        let board = makeBoard(releases: [release], direct: [release])
        #expect(board.ids(in: .reviewDirect) == ["R"])
        #expect(board.item(withID: "R")?.labelTexts == ["release"])
        #expect(board.picks.first?.reason == "A release. release-bot has been waiting 2 h.")
    }

    @Test func anotherPrefixMovesThePriority() {
        let hotfix = Fixtures.pr("H", number: 31, author: "dave", base: "hotfix/12", created: Fixtures.ago(hours: 2))
        let release = Fixtures.pr("REL", number: 33, author: "dave", base: "release/2.8", created: Fixtures.ago(hours: 2))
        let board = makeBoard(releases: [], direct: [release, hotfix], priorityBranchPrefix: " hotfix/ ")
        #expect(board.ids(in: .reviewDirect) == ["H", "REL"])
        #expect(board.item(withID: "H")?.isRelease == true)
        #expect(board.item(withID: "REL")?.isRelease == false)
        #expect(board.item(withID: "REL")?.labelTexts == ["into release/2.8"])
        #expect(board.picks.map(\.item.id) == ["H", "REL"])
    }

    @Test func repositoriesToAskAreWhereMyChangesLanded() {
        func node(_ repo: String) -> PullRequestNode {
            PullRequestNode(id: repo, repository: RepositoryRef(nameWithOwner: repo))
        }
        var followUps = Fixtures.followUps(mine: [node("acme/app"), node("acme/site")])
        followUps.merged = SearchResult([node("acme/api"), node("Acme/App"), node("acme/api")])
        #expect(ReleaseFinder.repositories(from: followUps) == ["acme/api", "Acme/App", "acme/site"])

        followUps.merged = SearchResult((1...9).map { node("acme/r\($0)") })
        #expect(ReleaseFinder.repositories(from: followUps).count == GraphQLDocuments.releaseRepositoryLimit)
    }

    @Test func answerKeepsOnlyBranchesThatStartWithThePrefix() throws {
        let json = """
        {"data": {
          "r0": {"refs": {"nodes": [
            {"name": "release/v3.4.0", "associatedPullRequests": {"nodes": [
              {"id": "R", "number": 900, "title": "Release v3.4.0", "url": "https://github.com/acme/app/pull/900",
               "isDraft": false, "createdAt": "2027-01-14T08:00:00Z", "updatedAt": "2027-01-14T09:00:00Z",
               "repository": {"nameWithOwner": "acme/app", "defaultBranchRef": {"name": "develop"}},
               "author": {"login": "release-bot"}, "reviewDecision": "REVIEW_REQUIRED",
               "headRefName": "release/v3.4.0", "baseRefName": "master", "viewerLatestReview": null,
               "commits": {"totalCount": 3, "nodes": [
                 {"commit": {"author": {"user": {"login": "bob"}}}},
                 {"commit": {"author": {"user": null}}},
                 {"commit": {"author": {"user": {"login": "anna-test"}}}}]}}]}},
            {"name": "feat/release/notes", "associatedPullRequests": {"nodes": [{"id": "X", "number": 1}]}},
            {"name": "release/v3.3.0", "associatedPullRequests": {"nodes": []}}
          ]}},
          "r1": null,
          "r2": {"refs": {"nodes": []}}
        }, "errors": [{"message": "Could not resolve to a Repository"}]}
        """
        let envelope = try GitHubJSON.makeDecoder().decode(GraphQLEnvelope<ReleasesData>.self, from: Data(json.utf8))
        let releases = ReleaseFinder.releases(in: try #require(envelope.data), prefix: "release/")
        #expect(releases.map(\.id) == ["R"])
        #expect(ReleaseFinder.standing(of: releases[0], me: Fixtures.me) == .needsReview)

        let now = try #require(GitHubJSON.parseDate("2027-01-14T10:00:00Z"))
        let board = BoardBuilder.build(
            board: Fixtures.boardData(direct: [], anyone: [], mine: [], assigned: [], created: []),
            mentions: nil,
            releases: releases,
            now: now
        )
        #expect(board.picks.map(\.reason) == ["A release. Your changes are in it, open for 2 h."])
        #expect(board.item(withID: "R")?.reference == "acme/app #900")
    }

    @Test func releasesDocumentAsksOnlyThroughVariables() {
        let document = GraphQLDocuments.releases(repositories: 3)
        #expect(document.contains("$o0: String!, $n0: String!, $o1: String!, $n1: String!, $o2: String!, $n2: String!"))
        #expect(document.contains("r2: repository(owner: $o2, name: $n2)"))
        #expect(!document.contains("r3:"))
        #expect(document.contains("query: $prefix"))
        #expect(
            GraphQLDocuments.releases(repositories: 40).contains("r\(GraphQLDocuments.releaseRepositoryLimit - 1):")
        )
        #expect(!GraphQLDocuments.releases(repositories: 40).contains("r\(GraphQLDocuments.releaseRepositoryLimit):"))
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
