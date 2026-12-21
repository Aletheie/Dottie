import Foundation

nonisolated enum ReviewNote {
    /// What a review says, as a short excerpt, or nil when it says nothing to act on.
    /// An approval is often just a sign-off ("LGTM, thanks!"), so of those only the ones
    /// that ask for something count. Any other review with words in it does.
    static func excerpt(of body: String, isApproval: Bool) -> String? {
        let text = Markdown.plainText(of: body)
        guard !text.isEmpty, !isApproval || asksForSomething(text) else { return nil }
        return Markdown.excerpt(of: body)
    }

    /// A guess from the wording: a question, or a word reviewers use when they approve
    /// and still want something ("one nit", "but", "before merging", "please").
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
