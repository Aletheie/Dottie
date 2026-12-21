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
        let qualifiers = scope.qualifiers
        func scoped(_ query: String) -> String {
            guard !qualifiers.isEmpty else { return query }
            var words = query.split(separator: " ").map(String.init)
            let position = words.firstIndex { $0.hasPrefix("sort:") } ?? words.endIndex
            words.insert(contentsOf: qualifiers, at: position)
            return words.joined(separator: " ")
        }

        direct = scoped("is:open is:pr user-review-requested:@me archived:false sort:updated-desc")
        anyone = scoped("is:open is:pr review-requested:@me archived:false sort:updated-desc")
        mine = scoped("is:open is:pr author:@me archived:false sort:updated-desc")
        assigned = scoped("is:open is:issue assignee:@me archived:false sort:updated-desc")
        created = scoped("is:open is:issue author:@me archived:false sort:updated-desc")
        // Mentions are searched twice: a search without `is:pr` or `is:issue`
        // silently returns nothing for fine-grained tokens.
        mentionsInPullRequests = scoped("is:open is:pr mentions:@me archived:false sort:updated-desc")
        mentionsInIssues = scoped("is:open is:issue mentions:@me archived:false sort:updated-desc")
        reviewed = scoped("is:open is:pr reviewed-by:@me -author:@me archived:false sort:updated-desc")
        involved = scoped("is:open is:pr involves:@me -author:@me archived:false sort:updated-desc")
        talked = scoped("is:open is:issue commenter:@me -author:@me -assignee:@me archived:false sort:updated-desc")
        merged = scoped("is:pr is:merged author:@me archived:false sort:updated-desc")
    }
}
