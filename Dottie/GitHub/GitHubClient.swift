import Foundation

nonisolated struct Fetched<Payload: Sendable>: Sendable {
    var data: Payload
    /// GraphQL can answer with data and errors at once, for example on a missing permission.
    /// This is the first of those errors.
    var warning: String?
}

nonisolated struct GitHubClient: Sendable {
    static let endpoint = URL(string: "https://api.github.com/graphql")!

    private static let mentionPageSizes = [20, 10, 5]

    private let tokens = TokenSource()
    private let session: URLSession

    init() {
        // Ephemeral: no cookies, no credentials store and no response cache on disk.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration, delegate: RedirectRefuser(), delegateQueue: nil)
    }

    func board(matching queries: SearchQueries) async throws(GitHubError) -> Fetched<BoardData> {
        try await send(GraphQLDocuments.board, variables: [
            "direct": .string(queries.direct),
            "anyone": .string(queries.anyone),
            "mine": .string(queries.mine),
            "assigned": .string(queries.assigned),
            "created": .string(queries.created),
        ])
    }

    /// Comment bodies make this response large; when GitHub gives up on it, ask for fewer items.
    func mentions(matching queries: SearchQueries) async throws(GitHubError) -> Fetched<MentionsData> {
        var lastError = GitHubError.timeout
        for size in Self.mentionPageSizes {
            do {
                return try await send(GraphQLDocuments.mentions, variables: [
                    "prs": .string(queries.mentionsInPullRequests),
                    "issues": .string(queries.mentionsInIssues),
                    "n": .int(size),
                ])
            } catch {
                guard error.isWorthRetryingSmaller else { throw error }
                lastError = error
            }
        }
        throw lastError
    }

    func followUps(matching queries: SearchQueries) async throws(GitHubError) -> Fetched<FollowUpsData> {
        try await send(GraphQLDocuments.followUps, variables: [
            "reviewed": .string(queries.reviewed),
            "involved": .string(queries.involved),
            "talked": .string(queries.talked),
            "mine": .string(queries.mine),
            "merged": .string(queries.merged),
        ])
    }

    func releases(in repositories: [String], prefix: String) async throws(GitHubError) -> Fetched<ReleasesData> {
        let asked = Self.repositoriesToAsk(from: repositories)
        guard !asked.isEmpty, !prefix.isEmpty else { return Fetched(data: [:]) }

        var variables: [String: Variable] = ["prefix": .string(prefix)]
        for (index, repository) in asked.enumerated() {
            variables["o\(index)"] = .string(repository.owner)
            variables["n\(index)"] = .string(repository.name)
        }
        return try await send(GraphQLDocuments.releases(repositories: asked.count), variables: variables)
    }

    static func repositoriesToAsk(from repositories: [String]) -> [(owner: String, name: String)] {
        let parts = repositories
            .map { $0.split(separator: "/", maxSplits: 1).map(String.init) }
            .filter { $0.count == 2 }
        return parts.prefix(GraphQLDocuments.releaseRepositoryLimit).map { (owner: $0[0], name: $0[1]) }
    }

    func owners() async throws(GitHubError) -> [RepositoryOwner] {
        let fetched: Fetched<OwnersData> = try await send(GraphQLDocuments.owners, variables: [:])
        var owners = (fetched.data.viewer?.organizations?.items ?? []).compactMap { organization in
            organization.login.map { RepositoryOwner(login: $0, name: organization.name) }
        }
        if let login = fetched.data.viewer?.login {
            owners.append(RepositoryOwner(login: login, isPersonal: true))
        }
        return owners
    }

    // MARK: - Transport

    private enum Variable: Encodable {
        case string(String)
        case int(Int)

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .string(let value): try container.encode(value)
            case .int(let value): try container.encode(value)
            }
        }
    }

    private struct Body: Encodable {
        var query: String
        var variables: [String: Variable]
    }

    /// Runs off the main actor, so encoding, the network wait and decoding never hold up the UI.
    @concurrent
    private func send<Payload: Codable & Sendable>(
        _ query: String,
        variables: [String: Variable]
    ) async throws(GitHubError) -> Fetched<Payload> {
        guard let body = try? JSONEncoder().encode(Body(query: query, variables: variables)) else {
            throw .api("The request could not be prepared.")
        }

        let token = try await tokens.current()
        var reply = try await post(body, token: token)
        if reply.status == 401 {
            // The token may have been rotated since it was read; fetch it again once.
            reply = try await post(body, token: try await tokens.refreshed(replacing: token))
            if reply.status == 401 { throw .notSignedIn }
        }
        if [502, 503, 504].contains(reply.status) {
            throw .timeout
        }

        let isSuccess = (200..<300).contains(reply.status)
        let envelope = try? GitHubJSON.makeDecoder().decode(GraphQLEnvelope<Payload>.self, from: reply.data)
        let errors = envelope?.errors?.elements ?? []
        let firstError = errors.compactMap(\.message).first

        if isSuccess, let payload = envelope?.data {
            return Fetched(data: payload, warning: firstError.map(GitHubError.singleLine))
        }
        if reply.isRateLimited || errors.contains(where: { $0.type == "RATE_LIMITED" }) {
            throw .rateLimited
        }
        if let message = firstError ?? envelope?.message {
            throw .api(GitHubError.singleLine(message))
        }
        throw .api(isSuccess ? "GitHub's answer couldn't be read." : "GitHub answered with status \(reply.status).")
    }

    private struct Reply {
        var data: Data
        var status: Int
        var isRateLimited: Bool
    }

    private func post(_ body: Data, token: String) async throws(GitHubError) -> Reply {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Dottie", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            let status = http?.statusCode ?? 0
            // A refusal for going too fast says when to come back, or that nothing is left.
            let saysWhen = http?.value(forHTTPHeaderField: "Retry-After") != nil
                || http?.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0"
            return Reply(data: data, status: status, isRateLimited: status == 429 || (status == 403 && saysWhen))
        } catch let error as URLError {
            switch error.code {
            case .timedOut, .notConnectedToInternet, .networkConnectionLost, .cannotFindHost,
                 .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
                throw .timeout
            default:
                throw .api(error.localizedDescription)
            }
        } catch {
            throw .api(error.localizedDescription)
        }
    }
}

/// Refuses redirects, so the token can never be forwarded to another address.
private nonisolated final class RedirectRefuser: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

private extension GitHubError {
    /// A timeout or a failed query may succeed with fewer items. A sign-in problem won't,
    /// and asking again while rate limited only makes the wait longer.
    var isWorthRetryingSmaller: Bool {
        switch self {
        case .timeout, .api: true
        case .cliMissing, .notSignedIn, .rateLimited: false
        }
    }
}
