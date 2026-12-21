import SwiftUI

/// A group of cards as the arrow keys see it. A wide group is one card across.
struct CardRun {
    var ids: [BoardItem.ID]
    var isWide = false
}

/// What the pages share: scrolling, the selection with the keys that move and act on it,
/// and the empty state. The content is left out when every run is empty.
struct BoardPage<Content: View>: View {
    private let runs: [CardRun]
    private let emptyText: String
    private let content: Content
    private let margin: CGFloat = 20

    @Environment(AppModel.self) private var model
    @FocusState private var isFocused: Bool
    @State private var width: CGFloat = 0

    init(runs: [CardRun], emptyText: String, @ViewBuilder content: () -> Content) {
        self.runs = runs
        self.emptyText = emptyText
        self.content = content()
    }

    private var isEmpty: Bool {
        runs.allSatisfy(\.ids.isEmpty)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !isEmpty {
                        content
                    }
                }
                .padding(.horizontal, margin)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
            .onTapGesture {
                model.selectedItemID = nil
                isFocused = true
            }
            .onGeometryChange(for: CGFloat.self) { geometry in
                geometry.size.width
            } action: { newWidth in
                width = newWidth
            }
            .onChange(of: model.selectedItemID) { _, id in
                guard let id else { return }
                isFocused = true
                withAnimation(.snappy) {
                    proxy.scrollTo(id)
                }
            }
        }
        .focusable(interactions: .edit)
        .focused($isFocused)
        .focusEffectDisabled()
        .onMoveCommand { direction in
            move(direction)
        }
        .onKeyPress(.return) {
            guard let item = model.selectedItem else { return .ignored }
            model.open(item)
            return .handled
        }
        // With nothing selected, Escape is left for whoever else handles it.
        .onExitCommand(perform: model.selectedItemID == nil ? nil : { model.selectedItemID = nil })
        .onDeleteCommand {
            model.hideSelectedItem()
        }
        .overlay {
            if isEmpty {
                BoardPlaceholder(title: model.isFiltering ? "Nothing here matches the filter." : emptyText)
                    .allowsHitTesting(false)
            }
        }
    }

    private func move(_ direction: MoveCommandDirection) {
        let move: GridMap<BoardItem.ID>.Direction
        switch direction {
        case .left: move = .left
        case .right: move = .right
        case .up: move = .up
        case .down: move = .down
        @unknown default: return
        }

        let columns = CardGrid.columns(in: width - margin * 2)
        var map = GridMap<BoardItem.ID>()
        for run in runs {
            map.add(run.ids, columns: run.isWide ? 1 : columns)
        }
        if let next = map.neighbor(of: model.selectedItem?.id, moving: move) {
            model.selectedItemID = next
        }
    }
}

struct PageNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 2)
    }
}

struct CardGroup<Cards: View>: View {
    private let title: String
    private let cards: Cards

    init(title: String, @ViewBuilder cards: () -> Cards) {
        self.title = title
        self.cards = cards()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title)
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)
                .accessibilityAddTraits(.isHeader)
            CardGrid {
                cards
            }
        }
    }
}
