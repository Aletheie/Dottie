import SwiftUI

/// A suggestion on the start page, with its place in the order as a number in dots.
/// The first one is the thing to do now, so its verb and number are set in ink.
struct PickCard: View {
    let rank: Int
    let pick: Pick

    var body: some View {
        let isFirst = rank == 1

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 11) {
                ItemDie(item: pick.item)

                VStack(alignment: .leading, spacing: 2) {
                    VerbLink(pick: pick, isProminent: isFirst)
                    Text(pick.item.titleParts.subject)
                        .fontWeight(.medium)
                        .lineLimit(2)
                    Text(pick.reason)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .padding(.top, 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                DotNumber(value: rank, dot: 3)
                    .foregroundStyle(isFirst ? .primary : .secondary)
                    .accessibilityHidden(true)
            }

            Spacer(minLength: 12)

            OriginLine(item: pick.item)
        }
        .padding(12)
        .modifier(SelectableCard(item: pick.item))
        .accessibilityLabel("\(rank). \(pick.spokenSummary)")
    }
}

struct ItemCard: View {
    let item: BoardItem

    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 11) {
                    ItemDie(item: item)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.titleParts.subject)
                            .fontWeight(.medium)
                            .lineLimit(2)
                            .foregroundStyle(item.isUncertain || item.mergesAfterParent ? .secondary : .primary)
                        WaitText(item: item)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let reason = item.reason {
                    Text(reason)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                if let quote = item.quote, !quote.isEmpty {
                    QuoteText(text: quote)
                }

                if !item.labels.isEmpty {
                    FlowLayout(spacing: 6, lineSpacing: 4) {
                        LabelChips(item: item)
                    }
                }
            }

            Spacer(minLength: 11)

            HStack(spacing: 8) {
                OriginLine(item: item)
                // A guess is easy to be wrong about, so the way to dismiss it sits on the card.
                if item.isUncertain {
                    Spacer(minLength: 4)
                    Button("Hide") {
                        model.hide(item)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Hide until something changes")
                }
            }
        }
        .padding(12)
        .modifier(SelectableCard(item: item))
    }
}

struct ItemRow: View {
    let item: BoardItem

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ItemDie(item: item, size: 30)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.titleParts.subject)
                    .fontWeight(.medium)
                    .lineLimit(2)
                FlowLayout(spacing: 8, lineSpacing: 4) {
                    OriginLine(item: item)
                    LabelChips(item: item)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            WaitText(item: item)
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .modifier(SelectableCard(item: item, radius: 12))
    }
}

// MARK: - Parts

/// What to do with a pick. A click opens it in the browser.
private struct VerbLink: View {
    let pick: Pick
    let isProminent: Bool

    @Environment(AppModel.self) private var model
    @State private var isHovered = false

    var body: some View {
        Button {
            model.open(pick.item)
        } label: {
            HStack(spacing: 3) {
                Text(pick.verb)
                Image(systemName: "arrow.up.right")
                    .imageScale(.small)
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(isProminent || isHovered ? .primary : .secondary)
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .onHover { isHovered = $0 }
        .help("Open in browser")
    }
}

/// What every item card shares: the surface, selecting and opening it, and its menu.
private struct SelectableCard: ViewModifier {
    let item: BoardItem
    var radius: CGFloat = 14

    @Environment(AppModel.self) private var model
    @State private var isHovered = false
    @State private var lastClick: Date?

    func body(content: Content) -> some View {
        let isSelected = model.selectedItemID == item.id

        content
            // CardGrid makes the cards of a row equally tall; the content stays at the top.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .cardFace(radius: radius, isSelected: isSelected, isHovered: isHovered)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.15), value: isHovered)
            .onTapGesture {
                click()
            }
            .contextMenu {
                Button("Open in browser") {
                    model.open(item)
                }
                if item.isOwnPullRequest {
                    Toggle("Wait for two approvals", isOn: Binding {
                        item.waitsForTwoApprovals
                    } set: { waits in
                        model.setWaitsForTwoApprovals(waits, for: item)
                    })
                }
                Toggle("Pin to this list", isOn: Binding {
                    model.isPinned(item)
                } set: { pinned in
                    model.setPinned(pinned, for: item)
                })
                Button(item.isKeptByPin ? "Unpin and remove" : "Hide") {
                    model.hide(item)
                }
            }
            .help(item.title)
            .id(item.id)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityAction {
                model.open(item)
            }
            .accessibilityAction(named: "Hide") {
                model.hide(item)
            }
    }

    /// A second click soon after the first opens the item. The clicks are timed here because
    /// a two-click gesture beside a one-click one would hold the selection back until it gave up.
    private func click() {
        let now = Date()
        if model.selectedItemID == item.id, let lastClick, now.timeIntervalSince(lastClick) < NSEvent.doubleClickInterval {
            self.lastClick = nil
            model.open(item)
        } else {
            lastClick = now
            model.selectedItemID = item.id
        }
    }
}

private struct ItemDie: View {
    let item: BoardItem
    var size: CGFloat = 36

    @Environment(AppModel.self) private var model

    var body: some View {
        WaitDie(pips: Age.pips(from: item.since, to: model.now), tone: tone, size: size)
            .help("More dots mean a longer wait")
    }

    private var tone: WaitDie.Tone {
        if item.isLate { return .alert }
        return item.dotShape == .solid ? .ink : .quiet
    }
}

private struct WaitText: View {
    let item: BoardItem

    @Environment(AppModel.self) private var model

    var body: some View {
        let text = item.waitingText(now: model.now)

        Text(text)
            .font(.callout)
            .monospacedDigit()
            .foregroundStyle(item.isLate ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            .accessibilityLabel(item.isLate ? "\(text), late" : text)
    }
}

/// Someone's words, set off with a bar the way a quotation is.
private struct QuoteText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(3)
            .padding(.leading, 9)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(.tertiary)
                    .frame(width: 2.5)
                    .padding(.vertical, 1)
            }
    }
}

private struct LabelChips: View {
    let item: BoardItem

    var body: some View {
        ForEach(item.labels.indices, id: \.self) { index in
            let label = item.labels[index]
            Chip(text: label.text, tone: tone(of: label, isFirst: index == 0))
        }
    }

    private func tone(of label: ItemLabel, isFirst: Bool) -> Chip.Tone {
        if label.isAlert { return .alert }
        // The first label of a release says where it merges.
        return isFirst && item.isRelease ? .ink : .plain
    }
}

/// "owner/repo #12 · console · by someone", behind the dot that says whose move it is.
private struct OriginLine: View {
    let item: BoardItem

    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            DotMark(shape: item.dotShape, size: 8)
            Text(text)
                .lineLimit(1)
            if model.isPinned(item) {
                Image(systemName: "pin.fill")
                    .imageScale(.small)
                    .accessibilityLabel("Pinned")
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }

    private var text: String {
        let isOwn = Login.isSame(item.author, as: model.board.login)
        return item.author.isEmpty || isOwn ? item.origin : "\(item.origin) · by \(item.author)"
    }
}

private extension Pick {
    var spokenSummary: String {
        "\(verb) \(item.title). \(reason) \(item.reference)\(item.isLate ? ", late" : "")"
    }
}
