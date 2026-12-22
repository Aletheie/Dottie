import SwiftUI

extension View {
    func hoverFeedback(_ isHovered: Binding<Bool>) -> some View {
        onHover { isHovered.wrappedValue = $0 }
            .animation(.easeOut(duration: 0.15), value: isHovered.wrappedValue)
    }
}
