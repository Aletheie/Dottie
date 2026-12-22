import Testing
@testable import Dottie

struct ReviewNoteTests {
    @Test(arguments: [
        "LGTM!",
        "lgtm, thanks ✅",
        "Looks good to me 👍",
        "Great work, this reads really well now. Thanks for sticking with it!",
        "Nothing to add from me.",
        // Words inside other words ask for nothing: "unit", "rebuttal", "Notified".
        "Solid unit tests, a rebuttal to my doubts. Notified the team.",
        "```\nif x { }\n```",
    ])
    func signOffLeavesNoNote(_ body: String) {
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
    func approvalThatAsksForSomethingLeavesANote(_ body: String) {
        #expect(ReviewNote.excerpt(of: body, isApproval: true) != nil)
    }

    @Test func anyOtherReviewWithWordsCounts() {
        #expect(ReviewNote.excerpt(of: "Looks good to me", isApproval: false) == "Looks good to me")
        #expect(ReviewNote.excerpt(of: "  \n", isApproval: false) == nil)
    }

    @Test func noteIsAShortExcerpt() throws {
        let body = "One thing before you merge:\n\n> quoted line\n\n" + String(repeating: "word ", count: 80)
        let note = try #require(ReviewNote.excerpt(of: body, isApproval: true))
        #expect(note.hasPrefix("One thing before you merge: word word"))
        #expect(note.count <= 180)
    }
}
