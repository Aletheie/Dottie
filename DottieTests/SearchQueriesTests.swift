import Testing
@testable import Dottie

@Suite("Organization filter")
struct SearchQueriesTests {
    @Test func noScopeLeavesTheSearchesAsWritten() {
        let queries = SearchQueries()
        #expect(queries.direct == "is:open is:pr user-review-requested:@me archived:false sort:updated-desc")
        #expect(queries.anyone == "is:open is:pr review-requested:@me archived:false sort:updated-desc")
        #expect(queries.mine == "is:open is:pr author:@me archived:false sort:updated-desc")
        #expect(queries.assigned == "is:open is:issue assignee:@me archived:false sort:updated-desc")
        #expect(queries.created == "is:open is:issue author:@me archived:false sort:updated-desc")
        #expect(queries.mentionsInPullRequests == "is:open is:pr mentions:@me archived:false sort:updated-desc")
        #expect(queries.mentionsInIssues == "is:open is:issue mentions:@me archived:false sort:updated-desc")
        #expect(queries.reviewed == "is:open is:pr reviewed-by:@me -author:@me archived:false sort:updated-desc")
        #expect(queries.involved == "is:open is:pr involves:@me -author:@me archived:false sort:updated-desc")
        #expect(queries.talked == "is:open is:issue commenter:@me -author:@me -assignee:@me archived:false sort:updated-desc")
        #expect(queries.merged == "is:pr is:merged author:@me archived:false sort:updated-desc")
        #expect(OwnerScope.all.summary == "All organizations")
    }

    @Test func oneOrganizationAddsOneQualifierToEverySearch() {
        let scope = OwnerScope(owners: [RepositoryOwner(login: "acme")])
        let queries = SearchQueries(scope: scope)
        #expect(queries.mine == "is:open is:pr author:@me archived:false org:acme sort:updated-desc")
        let all = [
            queries.direct, queries.anyone, queries.mine, queries.assigned, queries.created,
            queries.mentionsInPullRequests, queries.mentionsInIssues, queries.reviewed, queries.involved,
            queries.talked, queries.merged,
        ]
        #expect(all.allSatisfy { $0.contains(" org:acme ") && $0.hasSuffix("sort:updated-desc") })
        #expect(scope.summary == "Only acme")
    }

    @Test func personalAccountUsesTheUserQualifier() {
        let scope = OwnerScope(owners: [
            RepositoryOwner(login: "acme"),
            RepositoryOwner(login: "globex"),
            RepositoryOwner(login: "anna-test", isPersonal: true),
        ])
        #expect(SearchQueries(scope: scope).assigned
            == "is:open is:issue assignee:@me archived:false org:acme org:globex user:anna-test sort:updated-desc")
        #expect(scope.summary == "Only acme, globex, anna-test")
    }

    @Test func loginThatIsNotALoginIsRefused() {
        let scope = OwnerScope(owners: [RepositoryOwner(login: "acme is:closed"), RepositoryOwner(login: "")])
        #expect(SearchQueries(scope: scope).mine == SearchQueries().mine)
    }
}
