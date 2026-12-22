import Testing
@testable import Dottie

struct GitHubCLITests {
    @Test func cliGetsOnlyAShortListOfVariables() {
        let environment = GitHubCLI.environment(from: [
            "HOME": "/Users/someone",
            "PATH": "/somewhere/odd",
            "GH_CONFIG_DIR": "/Users/someone/.gh",
            "GITHUB_TOKEN": "a",
            "GH_TOKEN": "b",
            "GH_ENTERPRISE_TOKEN": "c",
            "GITHUB_ENTERPRISE_TOKEN": "d",
            "GH_HOST": "example.com",
            "GH_DEBUG": "api",
            "DYLD_INSERT_LIBRARIES": "/tmp/injected.dylib",
            "SSH_AUTH_SOCK": "/tmp/agent",
        ])
        #expect(environment == [
            "HOME": "/Users/someone",
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin",
            "GH_CONFIG_DIR": "/Users/someone/.gh",
            "GH_PROMPT_DISABLED": "1",
            "GH_NO_UPDATE_NOTIFIER": "1",
            "NO_COLOR": "1",
        ])
    }

    @Test(arguments: [
        ("abc_123DEF", true),
        ("", false),
        ("two words", false),
        ("line\nbreak", false),
        ("naïve", false),
    ])
    func tokenMustBeOnePrintableLine(token: String, expected: Bool) {
        #expect(GitHubCLI.isPlausibleToken(token) == expected)
    }
}
