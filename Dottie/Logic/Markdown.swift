import Foundation

nonisolated enum Markdown {
    private static let limit = 180

    static func excerpt(of body: String) -> String {
        plainText(of: body).shortened(to: limit)
    }

    /// The words of a body on one line, without code, images, quotations and markup.
    static func plainText(of body: String) -> String {
        var text = body.replacingOccurrences(of: "\r\n", with: "\n")

        // A code fence or an HTML comment left open runs to the end of the body.
        text = text.replacing(#/```[\s\S]*?(```|$)/#, with: " ")
        text = text.replacing(#/~~~[\s\S]*?(~~~|$)/#, with: " ")
        text = text.replacing(#/<!--[\s\S]*?(-->|$)/#, with: " ")
        // Images go before links: the link rule would keep their alt text.
        text = text.replacing(#/!\[[^\]]*\]\([^)]*\)/#, with: " ")
        text = text.replacing(#/<img\b[^>]*>/#.ignoresCase(), with: " ")
        text = text.replacing(#/\[([^\]]*)\]\([^)]*\)/#) { match in String(match.output.1) }

        // Quoted lines repeat someone else's words.
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).filter { line in
            !line.drop(while: \.isWhitespace).hasPrefix(">")
        }
        text = lines.map { line in
            String(line).replacing(#/^\s*#{1,6}\s+/#, with: "")
        }.joined(separator: " ")

        text = text.replacing(#/[*`]|~~/#, with: "")
        text = strippingEmphasisUnderscores(text)

        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Underscores inside a word, as in `snake_case`, are not emphasis and stay.
    private static func strippingEmphasisUnderscores(_ text: String) -> String {
        let characters = Array(text)
        var result = ""
        var index = 0
        while index < characters.count {
            guard characters[index] == "_" else {
                result.append(characters[index])
                index += 1
                continue
            }
            var end = index
            while end < characters.count, characters[end] == "_" { end += 1 }
            let wordBefore = index > 0 && (characters[index - 1].isLetter || characters[index - 1].isNumber)
            let wordAfter = end < characters.count && (characters[end].isLetter || characters[end].isNumber)
            if wordBefore && wordAfter {
                result.append(contentsOf: characters[index..<end])
            }
            index = end
        }
        return result
    }
}
