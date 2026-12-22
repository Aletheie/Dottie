import SwiftUI

struct Chip: View {
    enum Tone {
        case plain
        case alert
        case ink
    }

    let text: String
    var tone = Tone.plain

    var body: some View {
        Text(text)
            .font(.subheadline)
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, 7)
            .padding(.vertical, 1.5)
            .background(background, in: .capsule)
    }

    private var foreground: AnyShapeStyle {
        switch tone {
        case .plain: AnyShapeStyle(.secondary)
        case .alert: AnyShapeStyle(.red)
        case .ink: AnyShapeStyle(Color.paper)
        }
    }

    private var background: AnyShapeStyle {
        switch tone {
        case .plain: AnyShapeStyle(HierarchicalShapeStyle.quaternary.opacity(0.7))
        case .alert: AnyShapeStyle(Color.red.opacity(0.12))
        case .ink: AnyShapeStyle(Color.ink)
        }
    }
}
