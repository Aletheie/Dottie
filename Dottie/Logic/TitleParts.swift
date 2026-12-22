import Foundation

nonisolated struct TitleParts: Hashable, Sendable {
    var scope: String?
    var subject: String

    /// Anything else before a colon, like "Note:", is part of the title.
    private static let prefixes: Set<String> = [
        "feat", "fix", "hotfix", "chore", "docs", "doc", "refactor", "test", "tests",
        "perf", "build", "ci", "style", "revert", "deps",
    ]

    init(_ title: String) {
        let whole = title.trimmingCharacters(in: .whitespaces)
        subject = whole

        guard let colon = whole.range(of: ": ") else { return }
        var prefix = whole[..<colon.lowerBound]
        // "feat!:" marks a breaking change.
        if prefix.hasSuffix("!") { prefix = prefix.dropLast() }

        var named: String?
        if prefix.hasSuffix(")"), let open = prefix.firstIndex(of: "(") {
            named = prefix[prefix.index(after: open)..<prefix.index(before: prefix.endIndex)]
                .trimmingCharacters(in: .whitespaces)
            prefix = prefix[..<open]
        }

        let rest = whole[colon.upperBound...].trimmingCharacters(in: .whitespaces)
        guard Self.prefixes.contains(prefix.lowercased()), !rest.isEmpty else { return }

        scope = named.flatMap { $0.isEmpty ? nil : $0 }
        subject = Self.startingWithCapital(rest)
    }

    /// A first word like "e2e", "iOS" or "rel=" is probably a name, so it stays as it is.
    private static func startingWithCapital(_ text: String) -> String {
        let firstWord = text.prefix { !$0.isWhitespace }
        guard let first = text.first, firstWord.allSatisfy({ $0.isLetter && $0.isLowercase }) else { return text }
        return first.uppercased() + text.dropFirst()
    }
}

nonisolated extension BoardItem {
    var titleParts: TitleParts { TitleParts(title) }

    var origin: String {
        guard let scope = titleParts.scope else { return reference }
        return "\(reference) · \(scope)"
    }
}
