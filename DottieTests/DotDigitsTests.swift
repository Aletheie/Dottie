import Testing
@testable import Dottie

@Suite("Dots")
struct DotDigitsTests {
    @Test(arguments: 0...9)
    func everyDigitFitsTheBoard(digit: Int) {
        let cells = DotDigits.cells(of: digit)
        #expect(!cells.isEmpty)
        #expect(cells.allSatisfy { (0..<DotDigits.columns).contains($0.column) && (0..<DotDigits.rows).contains($0.row) })
        #expect(cells.contains { $0.row == 0 })
        #expect(cells.contains { $0.row == DotDigits.rows - 1 })
    }

    @Test func digitsDifferFromEachOther() {
        let shapes = Set((0...9).map { Set(DotDigits.cells(of: $0)) })
        #expect(shapes.count == 10)
        #expect(DotDigits.cells(of: 10).isEmpty)
        #expect(DotDigits.cells(of: -1).isEmpty)
    }

    @Test func numbersAreSetDigitByDigit() {
        #expect(DotDigits.digits(of: 0) == [0])
        #expect(DotDigits.digits(of: 7) == [7])
        #expect(DotDigits.digits(of: 120) == [1, 2, 0])
        #expect(DotDigits.digits(of: -45) == [4, 5])
    }
}
