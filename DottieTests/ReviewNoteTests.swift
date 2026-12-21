import Foundation
import Testing
@testable import Dottie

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
