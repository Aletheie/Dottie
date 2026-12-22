import Testing
@testable import Dottie

struct GitHubErrorTests {
    @Test func messagesFromGitHubAreKeptToOneLine() {
        #expect(GitHubError.singleLine("  Something\n went   wrong ") == "Something went wrong")
        #expect(GitHubError.singleLine(" \n ") == "No further details.")
        #expect(GitHubError.singleLine(String(repeating: "x", count: 500)).count == 240)
    }
}
