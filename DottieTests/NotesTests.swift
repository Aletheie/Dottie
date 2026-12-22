import Testing
@testable import Dottie

struct NotesTests {
    private static let numberedList = """
     1.
     #20 (cards): the last piece. It has a conflict,
     fixed once #21 is in.
    2. #22 (question): unblocked.
    3) Run it through the pipeline
    """

    private static let pastes: [(text: String, points: [String])] = [
        (numberedList, [
            "#20 (cards): the last piece. It has a conflict, fixed once #21 is in.",
            "#22 (question): unblocked.",
            "Run it through the pipeline",
        ]),
        (
            "intro\n- one\n* two\n- [ ] three\n[x] four\n\nafter the list",
            ["intro", "one", "two", "three", "four", "after the list"]
        ),
        // Without any markers every line is a point, also one that starts with a year.
        ("  call noor \n\n#34 waits\n2025. was a year", ["call noor", "#34 waits", "2025. was a year"]),
        (" \n ", []),
    ]

    @Test(arguments: pastes)
    func pastedTextBecomesOneNotePerPoint(text: String, points: [String]) {
        #expect(Notes.points(in: text) == points)
    }

    @Test func doneNotesLeaveAfterADay() {
        let open = Note(text: "open", createdAt: Fixtures.ago(days: 9))
        let fresh = Note(text: "fresh", createdAt: Fixtures.ago(days: 9), doneAt: Fixtures.ago(hours: 23))
        let old = Note(text: "old", createdAt: Fixtures.ago(days: 9), doneAt: Fixtures.ago(hours: 25))
        #expect(Notes.pruned([open, fresh, old], now: Fixtures.now) == [open, fresh])
    }

    @Test func editingANoteThatIsGoneChangesNothing() {
        let notes = [Note(text: "one", createdAt: Fixtures.now)]
        let gone = Note(text: "gone", createdAt: Fixtures.now)
        #expect(Notes.settingText("changed", for: gone, in: notes) == notes)
    }

    @Test func referencesAreFoundInTheirThreeSpellings() {
        let text = "See #12, acme/app#7 and https://github.com/acme/web/pull/30#discussion_r1 (soon)."
        #expect(NotePiece.pieces(of: text) == [
            .text("See "),
            .reference(shown: "#12", repo: nil, number: 12),
            .text(", "),
            .reference(shown: "acme/app#7", repo: "acme/app", number: 7),
            .text(" and "),
            .reference(shown: "acme/web#30", repo: "acme/web", number: 30),
            .text(" (soon)."),
        ])
    }

    @Test(arguments: ["colour #fff", "a#1", "&#39;"])
    func otherTextIsLeftAlone(_ text: String) {
        #expect(NotePiece.pieces(of: text) == [.text(text)])
    }
}
