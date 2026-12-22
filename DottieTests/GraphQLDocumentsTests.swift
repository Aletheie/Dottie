import Foundation
import Testing
@testable import Dottie

struct GraphQLDocumentsTests {
    private static let documents = [
        GraphQLDocuments.board,
        GraphQLDocuments.mentions,
        GraphQLDocuments.followUps,
        GraphQLDocuments.owners,
        GraphQLDocuments.releases(repositories: 1),
    ]

    @Test(arguments: documents)
    func everyDocumentIsAReadOnlyQuery(document: String) {
        #expect(document.contains("query "))
        #expect(!document.localizedCaseInsensitiveContains("mutation"))
        #expect(!document.localizedCaseInsensitiveContains("subscription"))
    }

    @Test func releasesDocumentAsksOnlyThroughVariables() {
        let document = GraphQLDocuments.releases(repositories: 3)
        #expect(document.contains("$o0: String!, $n0: String!, $o1: String!, $n1: String!, $o2: String!, $n2: String!"))
        #expect(document.contains("r2: repository(owner: $o2, name: $n2)"))
        #expect(!document.contains("r3:"))
        #expect(document.contains("query: $prefix"))

        let longest = GraphQLDocuments.releases(repositories: 40)
        #expect(longest.contains("r5:"))
        #expect(!longest.contains("r6:"))
    }
}
