import Foundation

nonisolated struct Fetched<Payload: Sendable>: Sendable {
    var data: Payload
    /// GraphQL can answer with data and errors at once, for example on a missing permission.
    var warning: String?
}

nonisolated struct GitHubClient: Sendable {
    struct Repository {
        fileprivate var owner: String
        fileprivate var name: String

        fileprivate init?(_ nameWithOwner: String) {
            let parts = nameWithOwner.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            owner = parts[0]
            name = parts[1]
        }
    }

    private static let endpoint = URL(string: "https://api.github.com/graphql")!

    private static let mentionPageSizes = [20, 10, 5]

    private let tokens = TokenSource()
    private let session: URLSession

    init() {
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

    static func repositoriesToAsk(from repositories: [String]) -> [Repository] {
        Array(repositories.compactMap(Repository.init).prefix(GraphQLDocuments.releaseRepositoryLimit))
    }

    func owners() async throws(GitHubError) -> [RepositoryOwner] {
        let fetched: Fetched<OwnersData> = try await send(GraphQLDocuments.owners, variables: [:])
        let viewer = fetched.data.viewer
        let organizations = (viewer?.organizations?.items ?? []).compactMap { organization in
            organization.login.map { RepositoryOwner(login: $0, name: organization.name) }
        }
        guard let login = viewer?.login else { return organizations }
        return organizations + [RepositoryOwner(login: login, isPersonal: true)]
    }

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

    @concurrent
    private func send<Payload: Codable & Sendable>(
        _ query: String,
        variables: [String: Variable]
    ) async throws(GitHubError) -> Fetched<Payload> {
        guard let body = try? JSONEncoder().encode(Body(query: query, variables: variables)) else {
            throw .api("The request could not be prepared.")
        }
        return try Self.fetched(from: await postSignedIn(body))
    }

    private func postSignedIn(_ body: Data) async throws(GitHubError) -> Reply {
        let token = try await tokens.current()
        let reply = try await post(body, token: token)
        guard reply.status == 401 else { return reply }

        // The token may have been rotated since it was read; fetch it again once.
        let secondReply = try await post(body, token: try await tokens.refresh(replacing: token))
        guard secondReply.status != 401 else { throw .notSignedIn }
        return secondReply
    }

    private static func fetched<Payload: Codable & Sendable>(
        from reply: Reply
    ) throws(GitHubError) -> Fetched<Payload> {
        guard ![502, 503, 504].contains(reply.status) else { throw .timeout }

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
            // GitHub sends 403 for a missing permission too; only a rate limit says when to come back
            // or that nothing is left.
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

/// Following a redirect could forward the token to another address.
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

nonisolated extension GitHubError {
    fileprivate var isWorthRetryingSmaller: Bool {
        switch self {
        case .timeout, .api: true
        case .cliMissing, .notSignedIn, .rateLimited: false
        }
    }
}
