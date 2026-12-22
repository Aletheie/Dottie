nonisolated struct SearchQueries: Hashable, Sendable {
    var direct: String
    var anyone: String
    var mine: String
    var assigned: String
    var created: String
    var mentionsInPullRequests: String
    var mentionsInIssues: String
    var reviewed: String
    var involved: String
    var talked: String
    var merged: String

    init(scope: OwnerScope = .all) {
        func scoped(_ terms: String) -> String {
            ([terms, "archived:false"] + scope.qualifiers + ["sort:updated-desc"]).joined(separator: " ")
        }

        direct = scoped("is:open is:pr user-review-requested:@me")
        anyone = scoped("is:open is:pr review-requested:@me")
        mine = scoped("is:open is:pr author:@me")
        assigned = scoped("is:open is:issue assignee:@me")
        created = scoped("is:open is:issue author:@me")
        // Mentions are searched twice: a search without `is:pr` or `is:issue`
        // silently returns nothing for fine-grained tokens.
        mentionsInPullRequests = scoped("is:open is:pr mentions:@me")
        mentionsInIssues = scoped("is:open is:issue mentions:@me")
        reviewed = scoped("is:open is:pr reviewed-by:@me -author:@me")
        involved = scoped("is:open is:pr involves:@me -author:@me")
        talked = scoped("is:open is:issue commenter:@me -author:@me -assignee:@me")
        merged = scoped("is:pr is:merged author:@me")
    }
}
