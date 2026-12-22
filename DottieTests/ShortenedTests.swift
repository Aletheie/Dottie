import Testing
@testable import Dottie

struct ShortenedTests {
    @Test(arguments: [
        ("just fits", "just fits"),
        ("just too long", "just too…"),
        ("one two three", "one two…"),
    ])
    func textOverTheLimitEndsInAnEllipsis(text: String, expected: String) {
        #expect(text.shortened(to: 9) == expected)
    }
}
