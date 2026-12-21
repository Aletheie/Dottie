import Foundation
import Testing
@testable import Dottie

@Suite("GitHub access")
struct GitHubTests {
    @Test func everyDocumentIsAReadOnlyQuery() {
        #expect(GraphQLDocuments.all.count == 5)
        for document in GraphQLDocuments.all {
            #expect(!document.localizedCaseInsensitiveContains("mutation"))
            #expect(!document.localizedCaseInsensitiveContains("subscription"))
            #expect(document.contains("query "))
        }
    }

    @Test func onlyGitHubIsEverContacted() {
        #expect(GitHubClient.endpoint.absoluteString == "https://api.github.com/graphql")
        #expect(GitHubCLI.host == "github.com")
    }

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
        #expect(environment["HOME"] == "/Users/someone")
        #expect(environment["GH_CONFIG_DIR"] == "/Users/someone/.gh")
        #expect(environment["PATH"] == "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin")
        #expect(environment["GH_PROMPT_DISABLED"] == "1")
        let allowed = Set(GitHubCLI.inheritedVariables + ["PATH", "GH_PROMPT_DISABLED", "GH_NO_UPDATE_NOTIFIER", "NO_COLOR"])
        #expect(Set(environment.keys).isSubset(of: allowed))
        #expect(!environment.keys.contains { $0.contains("TOKEN") || $0.hasPrefix("DYLD") })
    }

    @Test func cliIsLookedUpInTheUsualPlaces() {
        #expect(GitHubCLI.candidatePaths(home: "/Users/someone") == [
            "/opt/homebrew/bin/gh",
            "/usr/local/bin/gh",
            "/Users/someone/.local/bin/gh",
        ])
    }

    @Test(arguments: [
        ("abc_123DEF", true),
        ("", false),
        ("two words", false),
        ("line\nbreak", false),
        ("tab\there", false),
        ("naïve", false),
    ])
    func tokenMustBeOnePrintableLine(token: String, expected: Bool) {
        #expect(GitHubCLI.isPlausibleToken(token) == expected)
    }

    @Test func errorsUseTheAgreedWording() {
        #expect(GitHubError.cliMissing.title == "The GitHub CLI (gh) isn't installed on this Mac")
        #expect(GitHubError.cliMissing.advice == "Install it with brew install gh, sign in with gh auth login, then refresh.")
        #expect(GitHubError.notSignedIn.title == "gh isn't signed in to GitHub")
        #expect(GitHubError.notSignedIn.advice == "Run gh auth login in Terminal, then refresh.")
        #expect(GitHubError.timeout.title == "GitHub didn't respond in time")
        #expect(GitHubError.timeout.advice == "Try again in a moment.")
        #expect(GitHubError.api("Bad credentials").title == "GitHub returned an error")
        #expect(GitHubError.api("Bad credentials").advice == "Bad credentials")
    }

    @Test func messagesFromGitHubAreKeptToOneLine() {
        #expect(GitHubError.singleLine("  Something\n went   wrong ") == "Something went wrong")
        #expect(GitHubError.singleLine(" \n ") == "No further details.")
        #expect(GitHubError.singleLine(String(repeating: "x", count: 500)).count == 240)
    }

    @Test func mentionsResponseDecodesBothSearches() throws {
        let json = """
        {"data": {"viewer": {"login": "anna-test"},
          "prs": {"issueCount": 1, "nodes": [{"__typename": "PullRequest", "id": "PR1", "number": 3,
            "title": "A change", "url": "https://github.com/acme/app/pull/3",
            "createdAt": "2026-11-20T10:00:00Z", "updatedAt": "2026-12-01T10:00:00Z", "body": "",
            "repository": {"nameWithOwner": "acme/app"}, "author": {"login": "bob"},
            "reactionGroups": [{"viewerHasReacted": false}],
            "comments": {"nodes": []},
            "reviews": {"nodes": [{"author": {"login": "bob"}, "body": "@anna-test thoughts?",
              "createdAt": "2026-12-01T09:00:00Z", "submittedAt": "2026-12-01T09:30:00Z",
              "url": "https://github.com/acme/app/pull/3#pullrequestreview-1"}]},
            "reviewThreads": {"nodes": [{"isResolved": true, "comments": {"nodes": [null]}}]}}]},
          "issues": {"issueCount": 0, "nodes": []}}}
        """
        let envelope = try GitHubJSON.makeDecoder().decode(GraphQLEnvelope<MentionsData>.self, from: Data(json.utf8))
        let data = try #require(envelope.data)
        let result = MentionFinder.result(in: data, me: "anna-test")
        #expect(result.hits.map(\.nodeID) == ["PR1"])
        #expect(result.hits.first?.since == GitHubJSON.parseDate("2026-12-01T09:30:00Z"))
        #expect(result.truncation == nil)
    }

    @Test func datesWithFractionalSecondsParse() {
        #expect(GitHubJSON.parseDate("2026-12-01T09:30:00Z") != nil)
        #expect(GitHubJSON.parseDate("2026-12-01T09:30:00.123Z") != nil)
        #expect(GitHubJSON.parseDate("yesterday") == nil)
    }
}
