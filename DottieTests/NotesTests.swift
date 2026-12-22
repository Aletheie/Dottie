import Foundation
import Testing
@testable import Dottie

@Suite("Notes")
struct NotesTests {
    @Test func aNumberedListBecomesOneNotePerPoint() {
        let pasted = """
         1.
         #20 (cards): the last piece. It has a conflict,
         fixed once #21 is in.
        2. #22 (question): unblocked.
        3) Run it through the pipeline
        """
        #expect(Notes.points(in: pasted) == [
            "#20 (cards): the last piece. It has a conflict, fixed once #21 is in.",
            "#22 (question): unblocked.",
            "Run it through the pipeline",
        ])
    }

    @Test func bulletsAndCheckboxesLoseTheirMarkers() {
        let pasted = "intro\n- one\n* two\n- [ ] three\n[x] four\n\nafter the list"
        #expect(Notes.points(in: pasted) == ["intro", "one", "two", "three", "four", "after the list"])
    }

    @Test func plainLinesAreAPointEach() {
        #expect(Notes.points(in: "  call noor \n\nsee #5 again\n") == ["call noor", "see #5 again"])
        #expect(Notes.points(in: " \n ").isEmpty)
    }

    @Test func aNumberInsideTheTextIsNotAMarker() {
        #expect(Notes.points(in: "#34 waits\n2025. was a year") == ["#34 waits", "2025. was a year"])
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
        #expect(Notes.settingDone(true, for: gone, in: notes, now: Fixtures.now) == notes)
    }

    @Test func referencesAreFoundInTheirThreeSpellings() {
        let pieces = NotePiece.pieces(of: "See #12, acme/app#7 and https://github.com/acme/web/pull/30#discussion_r1 (soon).")
        #expect(pieces == [
            .text("See "),
            .reference(shown: "#12", repo: nil, number: 12),
            .text(", "),
            .reference(shown: "acme/app#7", repo: "acme/app", number: 7),
            .text(" and "),
            .reference(shown: "acme/web#30", repo: "acme/web", number: 30),
            .text(" (soon)."),
        ])
    }

    @Test(arguments: ["colour #fff", "a#1", "&#39;", "# 12", "no number here"])
    func otherTextIsLeftAlone(_ text: String) {
        #expect(NotePiece.pieces(of: text) == [.text(text)])
    }

    @Test func notesSurviveARoundTripAndStayPrivate() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "DottieTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "notes.json", directoryHint: .notDirectory)
        let notes = [
            Note(text: "one", createdAt: Fixtures.now),
            Note(text: "two", createdAt: Fixtures.now, doneAt: Fixtures.now),
        ]

        #expect(NotesFile.load(from: file).isEmpty)
        #expect(NotesFile.save(notes, to: file))
        #expect(NotesFile.load(from: file) == notes)
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    }
}
