import SwiftUI

enum CornerRadius {
    static let card: CGFloat = 14
    static let row: CGFloat = 12
}

extension View {
    func cardFace(radius: CGFloat = CornerRadius.card, isSelected: Bool = false, isHovered: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let edge = if isSelected {
            AnyShapeStyle(Color.accentColor)
        } else {
            AnyShapeStyle(Color.primary.opacity(isHovered ? 0.17 : 0.07))
        }

        return background {
            shape
                .fill(Color.card)
                .shadow(color: .black.opacity(0.05), radius: 3, y: 1)
        }
        .overlay {
            shape.strokeBorder(edge, lineWidth: isSelected ? 2 : 1)
        }
        .contentShape(shape)
    }
}
