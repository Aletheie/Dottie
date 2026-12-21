import Foundation
import Testing
@testable import Dottie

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
