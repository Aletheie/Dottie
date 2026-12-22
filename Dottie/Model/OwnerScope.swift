nonisolated struct RepositoryOwner: Codable, Hashable, Sendable, Identifiable {
    var login: String
    var isPersonal = false
    var name: String?

    var id: String { login.lowercased() }

    fileprivate var qualifier: String? {
        // A login with any other character could add qualifiers of its own to the search.
        guard !login.isEmpty, login.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else {
            return nil
        }
        return (isPersonal ? "user:" : "org:") + login
    }
}

nonisolated struct OwnerScope: Codable, Hashable, Sendable {
    var owners: [RepositoryOwner] = []

    static let all = OwnerScope()

    var isAll: Bool { owners.isEmpty }

    /// Repeated `org:` and `user:` qualifiers combine with OR on GitHub.
    var qualifiers: [String] {
        owners.compactMap(\.qualifier)
    }

    var summary: String {
        isAll ? "All organizations" : "Only " + owners.map(\.login).joined(separator: ", ")
    }

    func contains(_ owner: RepositoryOwner) -> Bool {
        owners.contains { $0.id == owner.id }
    }

    func covers(ownerLogin: String) -> Bool {
        isAll || owners.contains { Login.isSame($0.login, as: ownerLogin) }
    }

    func settingSelected(_ selected: Bool, for owner: RepositoryOwner) -> OwnerScope {
        let others = owners.filter { $0.id != owner.id }
        return OwnerScope(owners: selected ? others + [owner] : others)
    }

    /// Owners that are selected but no longer offered stay in the list, so they can be unselected.
    func choices(from candidates: [RepositoryOwner]) -> [RepositoryOwner] {
        let unique = (candidates + owners).uniqued(by: \.id)
        return unique.filter { !$0.isPersonal }.sorted { $0.id < $1.id } + unique.filter(\.isPersonal)
    }
}
