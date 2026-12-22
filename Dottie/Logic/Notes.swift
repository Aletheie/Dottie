import Foundation

nonisolated enum Notes {
    static let doneStaysFor = Age.day

    static func pruned(_ notes: [Note], now: Date) -> [Note] {
        notes.filter { note in
            guard let doneAt = note.doneAt else { return true }
            return now.timeIntervalSince(doneAt) < doneStaysFor
        }
    }

    static func adding(_ text: String, to notes: [Note], now: Date) -> [Note] {
        notes + points(in: text).map { Note(text: $0, createdAt: now) }
    }

    static func settingDone(_ done: Bool, for note: Note, in notes: [Note], now: Date) -> [Note] {
        editing(note, in: notes) { $0.doneAt = done ? now : nil }
    }

    static func settingText(_ text: String, for note: Note, in notes: [Note]) -> [Note] {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return removing(note, from: notes) }
        return editing(note, in: notes) { $0.text = text }
    }

    static func removing(_ note: Note, from notes: [Note]) -> [Note] {
        notes.filter { $0.id != note.id }
    }

    private static func editing(_ note: Note, in notes: [Note], _ edit: (inout Note) -> Void) -> [Note] {
        guard let index = notes.firstIndex(where: { $0.id == note.id }) else { return notes }
        var changed = notes
        edit(&changed[index])
        return changed
    }

    /// A line without a marker continues the point above it, so a point may wrap,
    /// and its number may stand alone on the line before the text.
    /// Text with no markers at all is one point per line.
    static func points(in text: String) -> [String] {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        let marked = lines.map(strippingMarker)
        guard marked.contains(where: { $0 != nil }) else {
            return lines.filter { !$0.isEmpty }
        }

        var points: [String] = []
        var continues = false
        for (line, afterMarker) in zip(lines, marked) {
            if let afterMarker {
                points.append(afterMarker)
                continues = true
            } else if line.isEmpty {
                continues = false
            } else if continues, let last = points.indices.last {
                points[last] += points[last].isEmpty ? line : " " + line
            } else {
                points.append(line)
                continues = true
            }
        }
        return points.filter { !$0.isEmpty }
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
    static func link(to number: Int, in repo: String) -> URL? {
        URL(string: "https://github.com/\(repo)/issues/\(number)")
    }
}
