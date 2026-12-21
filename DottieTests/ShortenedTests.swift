import Testing
@testable import Dottie

@Suite("Shortened text")
struct ShortenedTests {
    @Test func shortTextStaysAsItIs() {
        #expect("Short title".shortened(to: 56) == "Short title")
        #expect(String(repeating: "x", count: 56).shortened(to: 56).count == 56)
    }

    @Test func longTextEndsInAnEllipsisWithinTheLimit() {
        let cut = String(repeating: "word ", count: 30).shortened(to: 56)
        #expect(cut.count <= 56)
        #expect(cut.hasSuffix("word…"))
    }
}
