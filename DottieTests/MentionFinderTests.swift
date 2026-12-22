import Foundation
import Testing
@testable import Dottie

@Suite("Unanswered mentions")
struct MentionFinderTests {
    @Test(arguments: [
        (Fixtures.unansweredMention, true),
        (Fixtures.answeredMention, false),
        (Fixtures.mentionInResolvedThread, false),
        (Fixtures.mentionWithMyReaction, false),
        (Fixtures.mentionInReviewBody, true),
    ])
    func mentionWaitsUntilIAnswerOrReactOrTheThreadIsResolved(conversation: ConversationNode, isWaiting: Bool) {
        #expect(MentionFinder.hits(in: [conversation], me: Fixtures.me).isEmpty != isWaiting)
    }

    @Test func mentionItemQuotesAndLinksTheNewestMention() throws {
        let board = Fixtures.fullBoard()
        #expect(board.ids(in: .mentions) == ["T1:mention", "T6:mention"])

        let first = try #require(board.item(withID: "T1:mention"))
        #expect(first.quote == "@anna-test can you look?")
        #expect(first.author == "bob")
        #expect(first.url?.absoluteString == "https://github.com/acme/app/issues/50#issuecomment-1")
        #expect(first.waitingText(now: Fixtures.now) == "waiting 24 h")
        #expect(!first.isLate)

        let second = try #require(board.item(withID: "T6:mention"))
        #expect(second.author == "frank")
        #expect(second.url?.absoluteString == "https://github.com/acme/app/pull/55#pullrequestreview-9")
    }

    @Test func severalMentionsCountFromTheOldestAndQuoteTheNewest() throws {
        let node = Fixtures.conversation("S", number: 70, comments: [
            Fixtures.comment(
                "bob", "@anna-test first ask", at: Fixtures.ago(days: 3),
                url: "https://github.com/acme/app/issues/70#issuecomment-1"
            ),
            Fixtures.comment("carol", "unrelated chatter", at: Fixtures.ago(days: 2)),
            Fixtures.comment(
                "dave", "@anna-test second ask", at: Fixtures.ago(hours: 2),
                url: "https://github.com/acme/app/issues/70#issuecomment-3"
            ),
        ])
        let hit = try #require(MentionFinder.hits(in: [node], me: Fixtures.me).first)
        #expect(hit.count == 2)
        #expect(hit.since == Fixtures.ago(days: 3))
        #expect(hit.who == "dave")
        #expect(hit.quote == "@anna-test second ask")
        #expect(hit.url == "https://github.com/acme/app/issues/70#issuecomment-3")

        let item = try #require(Fixtures.board(mentions: [node]).item(withID: "S:mention"))
        #expect(item.labelTexts == ["2 mentions"])
        #expect(item.isLate)
    }

    @Test func mentionInTheDescriptionCountsAndLinksToTheItem() throws {
        let node = Fixtures.conversation(
            "B", number: 71, author: "bob", body: "Hey @anna-test, thoughts?", created: Fixtures.ago(hours: 5)
        )
        let hit = try #require(MentionFinder.hits(in: [node], me: Fixtures.me).first)
        #expect(hit.since == Fixtures.ago(hours: 5))
        #expect(hit.url == "https://github.com/acme/app/issues/71")
    }

    @Test func myOwnMentionsAndDescriptionsNeverCount() {
        let node = Fixtures.conversation(
            "O", number: 72, author: Fixtures.me, body: "Note to self @anna-test",
            comments: [Fixtures.comment("ANNA-TEST", "@anna-test again", at: Fixtures.ago(hours: 1))]
        )
        #expect(MentionFinder.hits(in: [node], me: Fixtures.me).isEmpty)
    }

    @Test func myReviewAnswersEarlierMentionsEvenWithoutABody() {
        let node = Fixtures.conversation(
            "R", number: 73, isPullRequest: true,
            comments: [Fixtures.comment("bob", "@anna-test please review", at: Fixtures.ago(days: 1))],
            reviews: [Fixtures.comment(Fixtures.me, "", at: Fixtures.ago(hours: 2))]
        )
        #expect(MentionFinder.hits(in: [node], me: Fixtures.me).isEmpty)
    }

    @Test func mentionInAnOpenReviewThreadCounts() {
        let mention = Fixtures.comment("bob", "@anna-test is this right?", at: Fixtures.ago(hours: 6))
        let node = Fixtures.conversation("U", number: 74, isPullRequest: true, threads: [
            ThreadNode(isResolved: false, comments: Connection([mention])),
        ])
        #expect(MentionFinder.hits(in: [node], me: Fixtures.me).map(\.nodeID) == ["U"])
    }

    @Test func unsubmittedReviewIsIgnored() {
        var pending = Fixtures.comment("bob", "@anna-test draft thought", at: Fixtures.ago(hours: 1))
        pending.submittedAt = nil
        let node = Fixtures.conversation("P", number: 75, isPullRequest: true, reviews: [pending])
        #expect(MentionFinder.hits(in: [node], me: Fixtures.me).isEmpty)
    }

    @Test func truncationAddsBothSearches() {
        var data = Fixtures.mentionsData()
        data.prs?.issueCount = 30
        let result = MentionFinder.result(in: data, me: Fixtures.me)
        // 2 pull requests and 4 issues returned; 30 pull requests and 4 issues found.
        #expect(result.truncation == Truncation(shown: 6, total: 34))
    }

    @Test(arguments: [
        ("@anna-test can you look?", true),
        ("ping @Anna-Test", true),
        ("thanks @anna-test.", true),
        ("(@anna-test)", true),
        ("cc @anna-test-other", false),
        ("x@anna-test.dev", false),
        ("@anna-test2", false),
        ("acme/@anna-test", false),
        ("some_@anna-test", false),
        ("a-@anna-test", false),
        ("@anna-test-other then @anna-test", true),
        ("anna-test without the at sign", false),
    ])
    func onlyAWholeHandleCountsAsAMention(body: String, expected: Bool) {
        #expect(MentionFinder.containsMention(of: Fixtures.me, in: body) == expected)
    }
}
