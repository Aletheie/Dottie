import SwiftUI

struct CardRun {
    let ids: [BoardItem.ID]
    var isWide = false
}

struct BoardPage<Content: View>: View {
    let runs: [CardRun]
    let emptyText: String
    @ContentBuilder let content: Content

    @Environment(AppModel.self) private var model
    @FocusState private var isFocused: Bool
    @State private var width: CGFloat = 0

    private let margin: CGFloat = 20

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

struct CardGroup<Cards: View>: View {
    let title: String
    @ContentBuilder let cards: Cards

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            GroupHeading(title: title)
            CardGrid {
                cards
            }
        }
    }
}
