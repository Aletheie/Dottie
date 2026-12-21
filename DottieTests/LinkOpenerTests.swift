import Foundation
import Testing
@testable import Dottie

@Suite("Links")
struct LinkOpenerTests {
    @Test(arguments: [
        "https://github.com/acme/app/pull/1",
        "https://GitHub.com/acme/app/issues/2#issuecomment-3",
    ])
    func gitHubLinksOpen(_ link: String) throws {
        #expect(LinkOpener.isAllowed(try #require(URL(string: link))))
    }

    @Test(arguments: [
        "http://github.com/acme/app/pull/1",
        "https://github.com.example.org/acme/app",
        "https://example.org/github.com",
        "https://gist.github.com/someone/1",
        "file:///Applications/Calculator.app",
        "javascript:alert(1)",
        "x-apple.systempreferences:com.apple.preference.security",
    ])
    func everythingElseIsRefused(_ link: String) throws {
        #expect(!LinkOpener.isAllowed(try #require(URL(string: link))))
    }
}
