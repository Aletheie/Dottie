import Foundation

nonisolated struct NoteTask: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var text: String
    var createdAt: Date
    var doneAt: Date?

    var isDone: Bool { doneAt != nil }
}

nonisolated enum Notes {
    static let doneStaysFor = Age.day

    static func pruned(_ tasks: [NoteTask], now: Date) -> [NoteTask] {
        tasks.filter { task in
            guard let doneAt = task.doneAt else { return true }
            return now.timeIntervalSince(doneAt) < doneStaysFor
        }
    }

    /// One task per point of a pasted list. A line without a marker continues the point above it,
    /// so a point may wrap, and its number may stand alone on the line before the text.
    /// Text with no markers at all is one task per line.
    static func tasks(in text: String) -> [String] {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        let marked = lines.map(strippingMarker)
        guard marked.contains(where: { $0 != nil }) else {
            return lines.filter { !$0.isEmpty }
        }

        var tasks: [String] = []
        var continues = false
        for (line, afterMarker) in zip(lines, marked) {
            if let afterMarker {
                tasks.append(afterMarker)
                continues = true
            } else if line.isEmpty {
                continues = false
            } else if continues, let last = tasks.indices.last {
                tasks[last] += tasks[last].isEmpty ? line : " " + line
            } else {
                tasks.append(line)
                continues = true
            }
        }
        return tasks.filter { !$0.isEmpty }
    }

    private static let marker = try? NSRegularExpression(
        pattern: #"^(?:[-*•–]|\d{1,3}[.)])(?:\s+|$)(?:\[[ xX]?\](?:\s+|$))?|^\[[ xX]?\](?:\s+|$)"#
    )

    private static func strippingMarker(_ line: String) -> String? {
        let whole = NSRange(line.startIndex..., in: line)
        guard let match = marker?.firstMatch(in: line, range: whole), let range = Range(match.range, in: line) else {
            return nil
        }
        return String(line[range.upperBound...])
    }
}

/// A piece of a note: plain text, or a mention of an issue or pull request.
nonisolated enum NotePiece: Hashable, Sendable {
    case text(String)
    /// `repo` is nil for a bare "#123", which belongs to whichever repository the notes default to.
    case reference(shown: String, repo: String?, number: Int)

    private static let pattern = try? NSRegularExpression(
        pattern: #"https://github\.com/([\w.-]+/[\w.-]+)/(?:issues|pull)/(\d{1,9})[^\s)\],]*"#
            + #"|(?<![\w/.-])([\w.-]+/[\w.-]+)#(\d{1,9})\b"#
            + #"|(?<![\w&#])#(\d{1,9})\b"#
    )

    static func pieces(of text: String) -> [NotePiece] {
        var pieces: [NotePiece] = []
        var rest = text.startIndex
        let matches = pattern?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
        for match in matches {
            guard let range = Range(match.range, in: text) else { continue }
            func group(_ index: Int) -> String? {
                Range(match.range(at: index), in: text).map { String(text[$0]) }
            }
            let repo = group(1) ?? group(3)
            guard let number = (group(2) ?? group(4) ?? group(5)).flatMap(Int.init) else { continue }
            if rest < range.lowerBound {
                pieces.append(.text(String(text[rest..<range.lowerBound])))
            }
            pieces.append(.reference(shown: repo.map { "\($0)#\(number)" } ?? "#\(number)", repo: repo, number: number))
            rest = range.upperBound
        }
        if rest < text.endIndex {
            pieces.append(.text(String(text[rest...])))
        }
        return pieces
    }

    /// GitHub sends an issue link on to the pull request when the number is one.
    static func link(repo: String, number: Int) -> URL? {
        URL(string: "https://github.com/\(repo)/issues/\(number)")
    }
}

/// An item the user pinned to a list. It stays there after GitHub's answers stop putting it in that list.
nonisolated struct Pin: Codable, Hashable, Sendable {
    var id: String
    var kind: SectionKind
    var title: String
    var url: URL?
    var repo: String
    var number: Int
    var author: String
    var since: Date
    var updatedAt: Date?

    init(_ item: BoardItem) {
        id = item.id
        kind = item.kind
        title = item.title
        url = item.url
        repo = item.repo
        number = item.number
        author = item.author
        since = item.since
        updatedAt = item.updatedAt
    }

    func isFor(_ item: BoardItem) -> Bool {
        id == item.id && kind == item.kind
    }

    var owner: String {
        repo.split(separator: "/").first.map(String.init) ?? ""
    }

    func keptItem(nowIn current: SectionKind?) -> BoardItem {
        let place = current.map { "now in \($0.sidebarTitle)" } ?? "no longer in this list"
        var item = BoardItem(
            id: id, kind: kind, title: title, url: url, repo: repo, number: number,
            author: author, since: since, updatedAt: updatedAt,
            labels: [ItemLabel(text: place)]
        )
        item.isPinned = true
        item.isKept = true
        return item
    }
}
