import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List(selection: selection) {
            SidebarRow(kind: .start)
                .tag(SectionKind.start)

            ForEach(SectionGroup.allCases) { group in
                Section(group.title) {
                    ForEach(model.sections(in: group)) { kind in
                        SidebarRow(kind: kind)
                            .tag(kind)
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.board.hiddenCount > 0 {
                HiddenItemsFooter()
            }
        }
    }

    /// A list is always selected: a click on empty space keeps the current one.
    private var selection: Binding<SectionKind?> {
        Binding {
            model.selectedSection
        } set: { kind in
            if let kind { model.selectedSection = kind }
        }
    }
}

private struct SidebarRow: View {
    let kind: SectionKind

    @Environment(AppModel.self) private var model

    var body: some View {
        let count = model.board.count(for: kind)

        Label {
            Text(kind.sidebarTitle)
                .foregroundStyle(count > 0 || kind == .start ? .primary : .secondary)
        } icon: {
            SectionDot(symbol: kind.symbol, isEmpty: count == 0)
        }
        .badge(count)
    }
}

/// A list's glyph on a soft grey dot. An empty list keeps only a faint glyph.
private struct SectionDot: View {
    let symbol: String
    let isEmpty: Bool

    @Environment(\.backgroundProminence) private var prominence

    private var isHighlighted: Bool { prominence == .increased }

    var body: some View {
        ZStack {
            if !isEmpty {
                Circle().fill(isHighlighted ? Color.white.opacity(0.25) : Color.primary.opacity(0.07))
            }
            Image(systemName: symbol)
                .font(.system(size: isEmpty ? 12 : 10, weight: isEmpty ? .medium : .bold))
                .foregroundStyle(glyph)
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }

    /// Plain colours instead of the sidebar's tint, so the dots stay grey whatever the accent colour is.
    private var glyph: Color {
        if isHighlighted { return .white }
        return .primary.opacity(isEmpty ? 0.3 : 0.55)
    }
}

private struct HiddenItemsFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            DotMark(shape: .dashed)
            Text("Hidden items: \(model.board.hiddenCount)")
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Button("Show") {
                model.unhideAll()
            }
            .buttonStyle(.borderless)
            .help("Show hidden items")
        }
        .font(.callout)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
}
