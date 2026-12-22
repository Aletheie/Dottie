import Foundation
import Testing
@testable import Dottie

struct GitHubJSONTests {
    private func decode<Value: Decodable>(_ json: String) throws -> Value {
        try GitHubJSON.makeDecoder().decode(Value.self, from: Data(json.utf8))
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
        let answer: GraphQLEnvelope<BoardData> = try decode(json)
        #expect(answer.errors?.elements.first?.message == "Resource not accessible")
        let data = try #require(answer.data)
        #expect(data.mine?.items.count == 2)

        let board = BoardBuilder.build(board: data, mentions: MentionsResult(), now: Fixtures.now)
        let item = try #require(board.item(withID: "P"))
        #expect(item.author == "ghost")
        #expect(item.kind == .ready)
        #expect(item.reference == "acme/app #7")
        #expect(board.section(.ready).truncation == Truncation(shown: 2, total: 3))
    }

    @Test func mentionsDecodeFromGitHubsShape() throws {
        let json = """
        {"data": {"viewer": {"login": "anna-test"},
          "prs": {"issueCount": 1, "nodes": [{"__typename": "PullRequest", "id": "PR1", "number": 3,
            "title": "A change", "url": "https://github.com/acme/app/pull/3",
            "createdAt": "2026-11-20T10:00:00Z", "updatedAt": "2026-12-01T10:00:00Z", "body": "",
            "repository": {"nameWithOwner": "acme/app"}, "author": {"login": "bob"},
            "reactionGroups": [{"viewerHasReacted": false}],
            "comments": {"nodes": []},
            "reviews": {"nodes": [{"author": {"login": "bob"}, "body": "@anna-test thoughts?",
              "createdAt": "2026-12-01T09:00:00Z", "submittedAt": "2026-12-01T09:30:00Z",
              "url": "https://github.com/acme/app/pull/3#pullrequestreview-1"}]},
            "reviewThreads": {"nodes": [{"isResolved": true, "comments": {"nodes": [null]}}]}}]},
          "issues": {"issueCount": 0, "nodes": []}}}
        """
        let answer: GraphQLEnvelope<MentionsData> = try decode(json)
        let data = try #require(answer.data)
        let result = MentionFinder.result(in: data, me: "anna-test")
        #expect(result.hits.map(\.nodeID) == ["PR1"])
        #expect(try result.hits.first?.since == Date("2026-12-01T09:30:00Z", strategy: .iso8601))
        #expect(result.truncation == nil)
    }

    @Test func followUpsDecodeFromGitHubsShape() throws {
        let json = """
        {"data": {
          "reviewed": {"issueCount": 1, "nodes": [
            {"id": "F", "number": 9, "title": "Tidy the cart", "url": "https://github.com/acme/app/pull/9",
             "isDraft": false, "updatedAt": "2027-01-14T10:00:00Z",
             "repository": {"nameWithOwner": "acme/app"}, "author": {"login": "carol"},
             "assignees": {"nodes": []},
             "viewerLatestReview": {"state": "CHANGES_REQUESTED", "submittedAt": "2027-01-12T08:00:00Z"},
             "commits": {"nodes": [{"commit": {"committedDate": "2027-01-14T09:30:00Z"}}]},
             "comments": {"nodes": [{"createdAt": "2027-01-13T08:00:00Z", "author": {"__typename": "Bot", "login": "ci"}}]},
             "recentThreads": {"nodes": [{"isResolved": false,
               "opener": {"nodes": [{"author": {"__typename": "User", "login": "anna-test"}}]},
               "latest": {"nodes": [{"createdAt": "2027-01-13T09:00:00Z", "author": null}]}}]}}
          ]},
          "involved": {"issueCount": 0, "nodes": []},
          "talked": {"issueCount": 0, "nodes": [null]},
          "mine": {"nodes": []}
        }}
        """
        let answer: GraphQLEnvelope<FollowUpsData> = try decode(json)
        let followUps = try #require(answer.data)
        let item = try #require(Fixtures.board(followUps: followUps).item(withID: "F:maybe"))
        #expect(item.reason == "New commits since you requested changes.")
        #expect(item.reference == "acme/app #9")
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
        let answer: GraphQLEnvelope<FollowUpsData> = try decode(json)
        let followUps = try #require(answer.data)
        let activity = try #require(followUps.mine?.items.first)
        #expect(activity.verdicts?.items.map(\.note) == ["Fine, but rename the flag first", nil])
        #expect(activity.latestReviews?.items.map(\.note) == [nil])
        #expect(try activity.lastChange == Date("2027-01-11T08:00:00Z", strategy: .iso8601))

        let feedback = Feedback(activity, me: Fixtures.me)
        #expect(feedback.remarks.map(\.author) == ["bob", "dave"])
        #expect(feedback.approvalNote?.text == "Fine, but rename the flag first")

        let stored = String(decoding: try GitHubJSON.makeEncoder().encode(followUps), as: UTF8.self)
        #expect(!stored.contains("\"body\""))
        #expect(!stored.contains("**rename**"))
        let reloaded: FollowUpsData = try decode(stored)
        #expect(Feedback(try #require(reloaded.mine?.items.first), me: Fixtures.me) == feedback)
    }

    @Test func branchesDecodeEvenWhenTheOneUnderneathIsGone() throws {
        let json = """
        {"id": "P", "number": 32355, "baseRefName": "feat/menu", "mergeStateStatus": "CLEAN", "isInMergeQueue": false,
         "repository": {"nameWithOwner": "acme/app", "defaultBranchRef": {"name": "develop"}},
         "baseRef": {"associatedPullRequests": {"nodes": [null, {"number": 32243}]}}}
        """
        let pr: PullRequestNode = try decode(json)
        #expect(MergeTarget(pr, priorityBranchPrefix: "release/") == .stacked(on: 32243))

        let deleted: PullRequestNode = try decode("""
        {"id": "P", "baseRefName": "feat/gone", "baseRef": null,
         "repository": {"nameWithOwner": "acme/app", "defaultBranchRef": {"name": "develop"}}}
        """)
        #expect(MergeTarget(deleted, priorityBranchPrefix: "release/") == .branch("feat/gone"))
    }

    @Test func datesWithFractionalSecondsParse() {
        #expect(GitHubJSON.parseDate("2027-01-15T08:00:00.250Z") == Fixtures.now.addingTimeInterval(0.25))
    }
}
