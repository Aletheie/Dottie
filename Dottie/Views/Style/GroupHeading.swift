import SwiftUI

struct GroupHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(.headline, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 2)
            .accessibilityAddTraits(.isHeader)
    }
}
