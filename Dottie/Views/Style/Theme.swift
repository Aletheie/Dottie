import AppKit
import SwiftUI

// The window is black and grey: ink for what is the user's to do now, grey for the rest, red only for what is late
// or broken, the system accent on the selection and the primary button. Brand colours stay in the icon, the mark
// and the About window.

extension Color {
    static let ink = Color(nsColor: .textColor)
    static let paper = Color(nsColor: .textBackgroundColor)
    static let canvas = Color(lightWhite: 0.955, darkWhite: 0.115)
    static let card = Color(lightWhite: 1, darkWhite: 0.175)

    private init(lightWhite: CGFloat, darkWhite: CGFloat) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(white: isDark ? darkWhite : lightWhite, alpha: 1)
        })
    }
}

extension SectionKind {
    var symbol: String {
        switch self {
        case .start: "circle.grid.2x2.fill"
        case .reviewDirect: "eye.fill"
        case .mentions: "at"
        case .ready: "checkmark"
        case .needsAuthor: "wrench.adjustable.fill"
        case .reviewTeam: "person.2.fill"
        case .maybe: "questionmark"
        case .withReviewers: "hourglass"
        case .drafts: "pencil"
        case .assigned: "person.fill"
        case .created: "plus"
        }
    }
}

extension BoardItem {
    var dotShape: DotShape {
        if isKeptByPin { return .ring }
        if mergesAfterParent || isUncertain || isDraft { return .dashed }
        switch kind {
        case .reviewDirect, .mentions, .ready, .needsAuthor: return .solid
        case .reviewTeam, .withReviewers: return .half
        case .drafts, .maybe: return .dashed
        case .start, .assigned, .created: return .ring
        }
    }
}
