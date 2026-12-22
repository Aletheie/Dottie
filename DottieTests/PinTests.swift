import Testing
@testable import Dottie

@MainActor
struct PinTests {
    private let model = Fixtures.model()

    @Test func aPinnedItemLeadsItsList() throws {
        model.selectedSection = .assigned
        #expect(model.visibleItems.map(\.id) == ["I1", "I2"])

        model.setPinned(true, for: try #require(model.visibleItems.last))
        #expect(model.visibleItems.map(\.id) == ["I2", "I1"])
        let pinned = try #require(model.visibleItems.first)
        #expect(pinned.isPinned)
        #expect(!pinned.isKeptByPin)

        model.setPinned(false, for: pinned)
        #expect(model.board == Fixtures.fullBoard())
    }

    @Test func aPinKeepsAnItemThatLeftItsListWithoutCountingIt() throws {
        let plain = Fixtures.fullBoard()
        var gone = try #require(plain.item(withID: "A"))
        gone.id = "GONE"
        gone.number = 999

        let board = Fixtures.fullBoard(pins: [Pin(gone)])
        let kept = try #require(board.items(in: .reviewDirect).first)
        #expect(kept.id == "GONE")
        #expect(kept.isKeptByPin)
        #expect(kept.isPinned)
        #expect(kept.labelTexts == ["no longer in this list"])
        #expect(kept.waitingText(now: Fixtures.now) == "pinned")
        #expect(board.count(for: .reviewDirect) == plain.count(for: .reviewDirect))
        #expect(board.waitingCount == plain.waitingCount)
        #expect(board.picks == plain.picks)
    }

    @Test func aKeptItemSaysWhereItIsNow() throws {
        var moved = try #require(Fixtures.fullBoard().item(withID: "M3"))
        moved.kind = .withReviewers

        let board = Fixtures.fullBoard(pins: [Pin(moved)])
        let kept = try #require(board.items(in: .withReviewers).first)
        #expect(kept.id == "M3")
        #expect(kept.labelTexts == ["now in Needs you"])
        #expect(board.items(in: .needsAuthor).first?.isPinned == false)
    }

    @Test func hidingAKeptItemOnlyTakesThePinAway() throws {
        var gone = try #require(model.board.item(withID: "A"))
        gone.id = "GONE"
        model.setPinned(true, for: gone)
        let kept = try #require(model.board.item(withID: "GONE"))

        model.hide(kept)
        #expect(model.pins.isEmpty)
        #expect(model.board == Fixtures.fullBoard())
    }
}
