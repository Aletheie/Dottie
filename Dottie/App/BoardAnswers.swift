nonisolated struct BoardAnswers: Sendable {
    var board: Result<Fetched<BoardData>, GitHubError>
    var mentions: Result<Fetched<MentionsData>, GitHubError>
    var followUps: Result<Fetched<FollowUpsData>, GitHubError>
    /// Nil when the follow-ups failed: they name the repositories to look for open releases in.
    var releases: Result<[PullRequestNode], GitHubError>?
    var priorityBranchPrefix: String

    var warnings: [String] {
        let boardWarning = (try? board.get()).flatMap(Self.leftOutWarning)
        let mentionsWarning = switch mentions {
        case .success(let fetched):
            Self.leftOutWarning(for: fetched)
        case .failure(let failure):
            "Couldn't load mentions (\(failure.shortReason)). Showing the last known state."
        }
        let followUpsWarning = switch followUps {
        case .success(let fetched):
            Self.leftOutWarning(for: fetched)
        case .failure(let failure):
            "Couldn't check for follow-ups (\(failure.shortReason)). Showing the last known state."
        }
        let releasesWarning: String? = if case .failure(let failure)? = releases {
            "Couldn't check for open releases (\(failure.shortReason)). Showing the last known state."
        } else {
            nil
        }
        return [boardWarning, mentionsWarning, followUpsWarning, releasesWarning].compactMap(\.self).uniqued { $0 }
    }

    static func fetch(
        from client: GitHubClient,
        matching queries: SearchQueries,
        priorityBranchPrefix: String
    ) async -> BoardAnswers {
        async let board = attempt { () throws(GitHubError) in try await client.board(matching: queries) }
        async let mentions = attempt { () throws(GitHubError) in try await client.mentions(matching: queries) }
        let followUps = await attempt { () throws(GitHubError) in try await client.followUps(matching: queries) }
        let releases = await openReleases(after: followUps, from: client, priorityBranchPrefix: priorityBranchPrefix)
        return await BoardAnswers(
            board: board,
            mentions: mentions,
            followUps: followUps,
            releases: releases,
            priorityBranchPrefix: priorityBranchPrefix
        )
    }

    private static func openReleases(
        after followUps: Result<Fetched<FollowUpsData>, GitHubError>,
        from client: GitHubClient,
        priorityBranchPrefix: String
    ) async -> Result<[PullRequestNode], GitHubError>? {
        guard case .success(let found) = followUps else { return nil }
        let repositories = priorityBranchPrefix.isEmpty ? [] : ReleaseFinder.repositories(from: found.data)
        guard !repositories.isEmpty else { return .success([]) }

        return await attempt { () throws(GitHubError) in
            let answer = try await client.releases(in: repositories, prefix: priorityBranchPrefix)
            return ReleaseFinder.releases(in: answer.data, prefix: priorityBranchPrefix)
        }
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

    private static func leftOutWarning<Payload>(for fetched: Fetched<Payload>) -> String? {
        fetched.warning.map { "GitHub left some parts out: \($0)" }
    }
}
