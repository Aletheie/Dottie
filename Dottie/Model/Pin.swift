import Foundation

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
        item.isKeptByPin = true
        return item
    }
}
