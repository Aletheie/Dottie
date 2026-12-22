import Foundation
import Testing
@testable import Dottie

struct ReleaseFinderTests {
    private static let standings: [(release: PullRequestNode, standing: ReleaseFinder.Standing)] = [
        (Fixtures.release("R", number: 90, commitAuthors: ["bob", "Anna-Test", "carol"]), .needsReview),
        (Fixtures.release("R", number: 90, commitAuthors: ["bob", "anna-test"], myReview: .approved), .nothing),
        (Fixtures.release("R", number: 90, commitAuthors: ["bob", "anna-test"], myReview: .commented), .needsReview),
        (Fixtures.release("R", number: 90, commitAuthors: ["bob", "carol"]), .nothing),
        (Fixtures.release("R", number: 90, commitAuthors: ["bob", "carol"], totalCommits: 240), .unsure),
        (Fixtures.release("R", number: 90, commitAuthors: ["anna-test"], author: "anna-test"), .nothing),
    ]

    @Test(arguments: standings)
    func standingDependsOnMyCommitsAndMyApproval(release: PullRequestNode, standing: ReleaseFinder.Standing) {
        #expect(ReleaseFinder.standing(of: release, me: Fixtures.me) == standing)
    }

    @Test func releaseWithMyChangesIsTheFirstThingToDo() throws {
        let release = Fixtures.release("R", number: 90, commitAuthors: ["bob", Fixtures.me])
        let old = Fixtures.pr("OLD", number: 30, author: "carol", created: Fixtures.ago(days: 40))
        let ready = Fixtures.pr("M", number: 32, decision: .approved, checks: "SUCCESS")
        let board = Fixtures.board(direct: [old], mine: [ready], releases: [release])

        #expect(board.ids(in: .reviewDirect) == ["R", "OLD"])
        let item = try #require(board.item(withID: "R"))
        #expect(item.labelTexts == ["release", "your changes are in it"])
        #expect(item.carriesMyChanges)
        #expect(board.item(withID: "OLD")?.carriesMyChanges == false)
        #expect(item.target == .fromRelease)
        #expect(item.since == Fixtures.ago(hours: 3))
        #expect(Notifier.message(for: [item]) == "A release with your changes: Pull request R (acme/app #90).")

        #expect(board.picks.map(\.item.id) == ["R", "OLD", "M"])
        let pick = try #require(board.picks.first)
        #expect(pick.verb == "Review")
        #expect(pick.reason == "A release. Your changes are in it, open for 3 h.")
        #expect(pick.score == 180.75)
        #expect(board.waitingCount == 3)
    }

    @Test func releaseWithoutMyChangesOrAlreadyApprovedStaysAway() {
        let others = Fixtures.release("R1", number: 90, commitAuthors: ["bob"])
        let approved = Fixtures.release("R2", number: 91, commitAuthors: [Fixtures.me], myReview: .approved)
        let board = Fixtures.board(releases: [others, approved])
        #expect(board.items(in: .reviewDirect).isEmpty)
        #expect(board.items(in: .maybe).isEmpty)
        #expect(board.waitingCount == 0)
    }

    @Test func releaseTooLongToReadIsAGuess() throws {
        let long = Fixtures.release("R", number: 90, commitAuthors: ["bob", "carol"], totalCommits: 240)
        let board = Fixtures.board(releases: [long])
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
        let board = Fixtures.board(direct: [release], releases: [release])
        #expect(board.ids(in: .reviewDirect) == ["R"])
        #expect(board.item(withID: "R")?.labelTexts == ["release"])
        #expect(board.picks.first?.reason == "A release. release-bot has been waiting 2 h.")
    }

    @Test func repositoriesToAskAreWhereMyChangesLanded() {
        func node(_ repo: String) -> PullRequestNode {
            PullRequestNode(id: repo, repository: RepositoryRef(nameWithOwner: repo))
        }
        var followUps = Fixtures.followUps(mine: [node("acme/app"), node("acme/site")])
        followUps.merged = SearchResult([node("acme/api"), node("Acme/App"), node("acme/api")])
        #expect(ReleaseFinder.repositories(from: followUps) == ["acme/api", "Acme/App", "acme/site"])

        followUps.merged = SearchResult((1...9).map { node("acme/r\($0)") })
        #expect(GitHubClient.repositoriesToAsk(from: ReleaseFinder.repositories(from: followUps)).count == 6)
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

        let item = try #require(Fixtures.board(releases: releases).item(withID: "R"))
        #expect(item.kind == .reviewDirect)
        #expect(item.carriesMyChanges)
        #expect(item.since == Fixtures.ago(days: 1))
        #expect(item.reference == "acme/app #900")
    }
}
