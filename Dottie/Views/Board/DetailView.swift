import SwiftUI

struct DetailView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.hasData {
                if model.selectedSection == .start {
                    StartPage()
                } else {
                    SectionPage(kind: model.selectedSection)
                }
            } else if let error = model.error {
                BoardPlaceholder(title: error.title, detail: error.advice, mark: .failed) {
                    Button("Refresh") {
                        Task { await model.refresh() }
                    }
                    .buttonStyle(PrimaryPillButtonStyle())
                }
            } else {
                BoardPlaceholder(title: "Loading from GitHub", mark: .busy)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            NoticeBar()
        }
        .background {
            Color.canvas
                .overlay {
                    DotGrid()
                        .foregroundStyle(Color.primary.opacity(0.1))
                }
                .ignoresSafeArea(edges: .vertical)
        }
    }
}

private struct StartPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let picks = model.visiblePicks
        let guesses = model.maybePreview

        BoardPage(
            runs: [CardRun(ids: picks.map(\.id)), CardRun(ids: guesses.map(\.id))],
            emptyText: SectionKind.start.emptyText
        ) {
            if model.board.waitingCount > 0 {
                StartStats()
            } else if let summary = model.board.startSummary {
                PageNote(text: summary)
            }

            if !picks.isEmpty {
                CardGroup(title: "Next moves") {
                    ForEach(picks) { ranked in
                        PickCard(rank: ranked.rank, pick: ranked.pick)
                    }
                }
            }

            if !guesses.isEmpty {
                CardGroup(title: "Maybe") {
                    ForEach(guesses) { item in
                        ItemCard(item: item)
                    }
                }
            }
        }
    }
}

private struct SectionPage: View {
    let kind: SectionKind

    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.visibleItems

        BoardPage(
            runs: [CardRun(ids: items.map(\.id), isWide: kind.showsRows)],
            emptyText: kind.emptyText
        ) {
            SectionStats(kind: kind)

            if let hint = kind.hint {
                PageNote(text: hint)
            }

            if kind.showsRows {
                VStack(spacing: 8) {
                    ForEach(items) { item in
                        ItemRow(item: item)
                    }
                }
            } else {
                CardGrid {
                    ForEach(items) { item in
                        ItemCard(item: item)
                    }
                }
            }

            if let truncation = model.board.section(kind).truncation {
                PageNote(text: truncation.note(for: kind))
            }
        }
    }
}

private extension SectionKind {
    /// Issues have little to say beyond their title, so they are rows, one under the other.
    var showsRows: Bool {
        self == .assigned || self == .created
    }
}
