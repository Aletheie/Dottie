nonisolated enum ReviewNote {
    /// An approval is often just a sign-off ("LGTM, thanks!"), so only one that asks for something counts.
    static func excerpt(of body: String, isApproval: Bool) -> String? {
        let text = Markdown.plainText(of: body)
        guard !text.isEmpty, !isApproval || asksForSomething(text) else { return nil }
        return Markdown.excerpt(of: body)
    }

    static func asksForSomething(_ text: String) -> Bool {
        if text.contains("?") { return true }
        let lowered = text.lowercased().replacing("\u{2019}", with: "'")
        let words = lowered.split { !($0.isLetter || $0 == "'") }.map(String.init)
        return words.contains { word in cues.contains(word) || stems.contains { word.hasPrefix($0) } }
            || phrases.contains { lowered.contains($0) }
    }

    private static let cues: Set<String> = [
        "nit", "nits", "typo", "typos", "todo", "minor", "optional", "inline", "missing",
        "but", "however", "though", "although", "unless", "if", "instead", "before", "wait",
        "should", "shouldn't", "could", "would", "i'd", "maybe", "perhaps", "consider",
        "please", "pls", "need", "needs", "remember", "thought", "thoughts",
    ]
    private static let stems = ["suggest", "question", "comment", "nitpick"]
    private static let phrases = ["make sure", "feel free", "one thing", "small thing", "follow-up", "follow up"]
}
