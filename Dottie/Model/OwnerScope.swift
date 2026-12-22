nonisolated struct RepositoryOwner: Codable, Hashable, Sendable, Identifiable {
    var login: String
    var isPersonal = false
    var name: String?

    var id: String { login.lowercased() }

    var qualifier: String? {
        // Logins are letters, digits and hyphens. Anything else is refused,
        // so a login can never add qualifiers of its own to the search.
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
        var chosen = owners.filter { $0.id != owner.id }
        if selected { chosen.append(owner) }
        return OwnerScope(owners: chosen)
    }

    /// Owners that are selected but no longer offered stay in the list, so they can be unselected.
    func choices(from candidates: [RepositoryOwner]) -> [RepositoryOwner] {
        var seen = Set<String>()
        let unique = (candidates + owners).filter { seen.insert($0.id).inserted }
        return unique.filter { !$0.isPersonal }.sorted { $0.id < $1.id } + unique.filter(\.isPersonal)
    }
}
