import SwiftUI

struct BoardPlaceholder<Actions: View>: View {
    enum Mark {
        case empty
        case busy
        case failed
    }

    let title: String
    var detail: String?
    let mark: Mark
    @ContentBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 16) {
            Group {
                switch mark {
                case .empty:
                    DottieMark(size: 56, palette: .quiet, isHollow: true)
                case .busy:
                    DottieMark(size: 56, palette: .quiet, isHollow: true, isOrbiting: true)
                case .failed:
                    Circle()
                        .strokeBorder(.quaternary, lineWidth: 4.2)
                        .overlay {
                            Capsule()
                                .fill(.quaternary)
                                .frame(width: 4.2, height: 50)
                                .rotationEffect(.degrees(45))
                        }
                        .frame(width: 56, height: 56)
                }
            }
            .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text(title)
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .foregroundStyle(.secondary)
                if let detail {
                    Text(detail)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .multilineTextAlignment(.center)

            actions
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension BoardPlaceholder where Actions == EmptyView {
    init(title: String, mark: Mark = .empty) {
        self.init(title: title, mark: mark) { EmptyView() }
    }
}
