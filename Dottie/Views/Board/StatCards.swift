import SwiftUI

/// A card for each list that counts as waiting, side by side when there is room
/// and two by two when there isn't. A click shows the list.
struct StartStats: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let kinds = SectionKind.allCases.filter(\.countsAsWaiting)
        let pairs = stride(from: 0, to: kinds.count, by: 2).map { Array(kinds[$0..<min($0 + 2, kinds.count)]) }

        ViewThatFits(in: .horizontal) {
            HStack(spacing: CardGrid.spacing) {
                ForEach(kinds) { kind in
                    card(kind)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            Grid(horizontalSpacing: CardGrid.spacing, verticalSpacing: CardGrid.spacing) {
                ForEach(pairs, id: \.self) { pair in
                    GridRow {
                        ForEach(pair) { kind in
                            card(kind)
                        }
                    }
                }
            }
        }
    }

    private func card(_ kind: SectionKind) -> some View {
        let items = model.board.countedItems(in: kind)
        let late = items.count { $0.isLate }

        return StatCard(
            caption: caption(kind),
            symbol: kind.symbol,
            value: items.count,
            alertNote: late > 0 ? "\(late) late" : nil
        ) {
            model.selectedSection = kind
        }
        .frame(minWidth: 104)
        .help("Show \(kind.sidebarTitle)")
        .accessibilityHint("Shows \(kind.sidebarTitle)")
    }

    private func caption(_ kind: SectionKind) -> String {
        switch kind {
        case .reviewDirect: "Reviews"
        case .mentions: "Mentions"
        case .ready: "To merge"
        case .needsAuthor: "To fix"
        default: kind.sidebarTitle
        }
    }
}

/// A list in numbers: how many, how long the oldest has waited, and how many are late or,
/// where nothing can be late, how many repositories they are spread over.
struct SectionStats: View {
    let kind: SectionKind

    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.board.countedItems(in: kind)

        HStack(spacing: CardGrid.spacing) {
            StatCard(caption: kind.sidebarTitle, symbol: kind.symbol, value: items.count)

            if let oldest = items.map(\.since).min() {
                let age = Age.parts(seconds: model.now.timeIntervalSince(oldest))
                StatCard(caption: waitCaption, symbol: "clock", value: age.value, unit: age.unit)
            }

            if kind.marksLate {
                let late = items.count { $0.isLate }
                StatCard(caption: "Late", symbol: "exclamationmark", value: late, isAlert: late > 0)
            } else {
                let repos = Set(items.map(\.repo)).count
                if repos > 1 {
                    StatCard(caption: "Repositories", symbol: "shippingbox", value: repos)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var waitCaption: String {
        switch kind {
        case .reviewDirect, .reviewTeam, .mentions: "Longest wait"
        case .withReviewers: "Longest idle"
        default: "Oldest"
        }
    }
}

private struct StatCard: View {
    var caption: String
    var symbol: String
    var value: Int
    var unit: String?
    var alertNote: String?
    var isAlert = false
    var action: (() -> Void)?

    @State private var isHovered = false

    var body: some View {
        Group {
            if let action {
                Button(action: action) {
                    face
                }
                .buttonStyle(.plain)
                .onHover { isHovered = $0 }
                .animation(.easeOut(duration: 0.15), value: isHovered)
            } else {
                face
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
        .accessibilityValue(spokenValue)
        .accessibilityAddTraits(action == nil ? [] : .isButton)
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(caption)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }

            HStack(alignment: .lastTextBaseline, spacing: 6) {
                DotNumber(value: value)
                    .foregroundStyle(numberStyle)
                    // The unit's letters sit on the bottom row of dots.
                    .alignmentGuide(.lastTextBaseline) { $0[.bottom] }
                if let unit {
                    Text(unit)
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                if let alertNote {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(.red)
                            .frame(width: 6, height: 6)
                        Text(alertNote)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .lineLimit(1)
                    .fixedSize()
                }
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardFace(isHovered: isHovered)
    }

    private var numberStyle: Color {
        if value == 0 { return .primary.opacity(0.35) }
        return isAlert ? .red : .ink
    }

    private var spokenValue: String {
        let number = unit.map { "\(value) \($0)" } ?? String(value)
        return alertNote.map { "\(number), \($0)" } ?? number
    }
}
