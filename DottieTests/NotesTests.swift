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

@Suite("Notes in the window")
@MainActor
struct NotesModelTests {
    private func makeModel() -> AppModel {
        AppModel.sample(board: Fixtures.boardData(), mentions: Fixtures.mentionsData(), now: Fixtures.now)
    }

    @Test func tickingMovesANoteToDoneAndBack() throws {
        let model = makeModel()
        model.addNotes(from: "1. first\n2. second")
        let first = try #require(model.openNotes.first)

        model.setDone(true, for: first)
        #expect(model.openNotes.map(\.text) == ["second"])
        #expect(model.doneNotes.map(\.text) == ["first"])

        model.setDone(false, for: try #require(model.doneNotes.first))
        #expect(model.openNotes.map(\.text) == ["first", "second"])
    }

    @Test func anEmptiedNoteIsDeleted() throws {
        let model = makeModel()
        model.addNotes(from: "first\nsecond")
        model.setText("  changed ", for: try #require(model.openNotes.first))
        model.setText(" ", for: try #require(model.openNotes.last))
        #expect(model.notes.map(\.text) == ["changed"])
    }

    @Test func aBareNumberLeadsToTheBoardsRepositoryUnlessOneIsSet() throws {
        let model = makeModel()
        let repo = try #require(model.board.mostCommonRepository)
        let known = try #require(model.board.allItems.first { $0.repo == repo })
        #expect(model.referenceRepository == repo)
        #expect(model.link(to: known.number, in: nil) == known.url)
        #expect(model.link(to: 5, in: "acme/other")?.absoluteString == "https://github.com/acme/other/issues/5")

        model.setNotesRepository(" acme/notes ")
        #expect(model.link(to: 5, in: nil)?.absoluteString == "https://github.com/acme/notes/issues/5")
    }
}

@Suite("Pins")
@MainActor
struct PinTests {
    private func makeModel() -> AppModel {
        AppModel.sample(board: Fixtures.boardData(), mentions: Fixtures.mentionsData(), now: Fixtures.now)
    }

    @Test func aPinnedItemLeadsItsList() throws {
        let model = makeModel()
        model.selectedSection = .assigned
        let last = try #require(model.visibleItems.last)
        try #require(model.visibleItems.count >= 2)

        model.setPinned(true, for: last)
        #expect(model.visibleItems.first?.id == last.id)
        #expect(model.visibleItems.first?.isPinned == true)
        #expect(model.visibleItems.first?.isKeptByPin == false)

        model.setPinned(false, for: last)
        #expect(model.board == Fixtures.board())
    }

    @Test func aPinKeepsAnItemThatLeftItsListWithoutCountingIt() throws {
        let plain = Fixtures.board()
        var gone = try #require(plain.item(withID: "A"))
        gone.id = "GONE"
        gone.number = 999
        let pin = Pin(gone)

        let board = Fixtures.board(pins: [pin])
        let kept = try #require(board.items(in: gone.kind).first)
        #expect(kept.id == "GONE")
        #expect(kept.isKeptByPin && kept.isPinned)
        #expect(kept.labels.map(\.text) == ["no longer in this list"])
        #expect(kept.waitingText(now: Fixtures.now) == "pinned")
        #expect(board.count(for: gone.kind) == plain.count(for: gone.kind))
        #expect(board.waitingCount == plain.waitingCount)
        #expect(board.picks == plain.picks)
    }

    @Test func aKeptItemSaysWhereItIsNow() throws {
        let plain = Fixtures.board()
        let live = try #require(plain.items(in: .needsAuthor).first)
        var moved = live
        moved.kind = .withReviewers

        let board = Fixtures.board(pins: [Pin(moved)])
        let kept = try #require(board.items(in: .withReviewers).first)
        #expect(kept.id == live.id)
        #expect(kept.labels.map(\.text) == ["now in Needs you"])
        #expect(board.items(in: .needsAuthor).first?.isPinned == false)
    }

    @Test func hidingAKeptItemOnlyTakesThePinAway() throws {
        let model = makeModel()
        var gone = try #require(model.board.item(withID: "A"))
        gone.id = "GONE"
        model.setPinned(true, for: gone)
        let kept = try #require(model.board.item(withID: "GONE"))

        model.hide(kept)
        #expect(model.pins.isEmpty)
        #expect(model.board == Fixtures.board())
    }

    @Test func pinsAreRemembered() throws {
        let name = "DottieTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let pin = Pin(try #require(Fixtures.board().item(withID: "A")))

        #expect(Preferences(defaults: defaults).pins.isEmpty)
        Preferences(defaults: defaults).pins = [pin]
        #expect(Preferences(defaults: defaults).pins == [pin])
    }
}
