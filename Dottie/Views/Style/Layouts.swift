import SwiftUI

/// Lays its views out in a line and wraps to the next one when the line is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(for: subviews, width: proposal.width ?? .infinity)
        let width = lines.map(\.width).max() ?? 0
        let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in line.indices {
                let size = subviews[index].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (line.height - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    private struct Line {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func lines(for subviews: Subviews, width available: CGFloat) -> [Line] {
        var lines: [Line] = []
        var current = Line()
        for index in subviews.indices {
            // Proposing the whole line squeezes a view wider than it instead of letting it run off the edge.
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: available, height: nil))
            if !current.indices.isEmpty, current.width + spacing + size.width > available {
                lines.append(current)
                current = Line()
            }
            current.width += (current.indices.isEmpty ? 0 : spacing) + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { lines.append(current) }
        return lines
    }
}

/// Cards in columns of equal width, as many as fit. The cards of a row are as tall as its tallest.
struct CardGrid: Layout {
    static let minColumnWidth: CGFloat = 250
    static let spacing: CGFloat = 10

    static func columns(in width: CGFloat) -> Int {
        guard width.isFinite else { return 1 }
        return max(1, Int((width + spacing) / (minColumnWidth + spacing)))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? Self.minColumnWidth
        return CGSize(width: width, height: arrangement(of: subviews, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrangement(of: subviews, width: bounds.width).frames
        for (index, frame) in frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrangement(of subviews: Subviews, width: CGFloat) -> (frames: [CGRect], height: CGFloat) {
        let columns = Self.columns(in: width)
        let columnWidth = (width - Self.spacing * CGFloat(columns - 1)) / CGFloat(columns)
        var frames: [CGRect] = []
        var y: CGFloat = 0
        var first = 0

        while first < subviews.count {
            let row = first..<min(first + columns, subviews.count)
            let height = row
                .map { subviews[$0].sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height }
                .max() ?? 0
            for column in 0..<row.count {
                frames.append(CGRect(
                    x: CGFloat(column) * (columnWidth + Self.spacing),
                    y: y,
                    width: columnWidth,
                    height: height
                ))
            }
            y += height + Self.spacing
            first = row.upperBound
        }
        return (frames, max(y - Self.spacing, 0))
    }
}
