nonisolated struct BoardAnswers: Sendable {
    var board: Result<Fetched<BoardData>, GitHubError>
    var mentions: Result<Fetched<MentionsData>, GitHubError>
    var followUps: Result<Fetched<FollowUpsData>, GitHubError>
    /// Nil when the follow-ups failed: they name the repositories to look for open releases in.
    var releases: Result<[PullRequestNode], GitHubError>?
    var priorityBranchPrefix: String

    static func fetch(
        from client: GitHubClient,
        matching queries: SearchQueries,
        priorityBranchPrefix: String
    ) async -> BoardAnswers {
        async let board = attempt { () throws(GitHubError) in try await client.board(matching: queries) }
        async let mentions = attempt { () throws(GitHubError) in try await client.mentions(matching: queries) }
        async let followUpsAndReleases = followUpsAndReleases(
            from: client, matching: queries, priorityBranchPrefix: priorityBranchPrefix
        )
        let (followUps, releases) = await followUpsAndReleases
        return await BoardAnswers(
            board: board,
            mentions: mentions,
            followUps: followUps,
            releases: releases,
            priorityBranchPrefix: priorityBranchPrefix
        )
    }

    private static func followUpsAndReleases(
        from client: GitHubClient,
        matching queries: SearchQueries,
        priorityBranchPrefix: String
    ) async -> (
        followUps: Result<Fetched<FollowUpsData>, GitHubError>,
        releases: Result<[PullRequestNode], GitHubError>?
    ) {
        let followUps = await attempt { () throws(GitHubError) in try await client.followUps(matching: queries) }
        guard case .success(let found) = followUps else { return (followUps, nil) }

        let repositories = priorityBranchPrefix.isEmpty ? [] : ReleaseFinder.repositories(from: found.data)
        guard !repositories.isEmpty else { return (followUps, .success([])) }

        let releases = await attempt { () throws(GitHubError) in
            let answer = try await client.releases(in: repositories, prefix: priorityBranchPrefix)
            return ReleaseFinder.releases(in: answer.data, prefix: priorityBranchPrefix)
        }
        return (followUps, releases)
    }

    /// Callers spell out `throws(GitHubError)` on the closure: Swift doesn't infer a closure's thrown type.
    private static func attempt<Value: Sendable>(
        _ request: @Sendable () async throws(GitHubError) -> Value
    ) async -> Result<Value, GitHubError> {
        do throws(GitHubError) {
            return .success(try await request())
        } catch {
            return .failure(error)
        }
    }
}
