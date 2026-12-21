import SwiftUI

/// Whose move it is: solid is the user's, half is other people's, a ring is parked,
/// dashed is not yet or not sure.
enum DotShape {
    case solid
    case half
    case ring
    case dashed
}

struct DotMark: View {
    var shape: DotShape
    var isAlert = false
    var size: CGFloat = 11

    var body: some View {
        let line = max(1.5, size * 0.16)

        Group {
            switch shape {
            case .solid:
                Circle().fill(style)
            case .half:
                Circle().strokeBorder(style, lineWidth: line)
                    .background {
                        // The filled half stops just inside the ring: where they overlapped,
                        // a translucent colour would add up to a darker rim.
                        Circle().inset(by: line - 0.25).trim(from: 0.25, to: 0.75).fill(style)
                    }
            case .ring:
                Circle().strokeBorder(style, lineWidth: line)
            case .dashed:
                // Dashes of almost no length with round caps: eight dots around the edge.
                Circle()
                    .inset(by: line / 2)
                    .stroke(style, style: StrokeStyle(
                        lineWidth: line,
                        lineCap: .round,
                        dash: [0.01, (size - line) * .pi / 8 - 0.01]
                    ))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var style: AnyShapeStyle {
        if isAlert { return AnyShapeStyle(.red) }
        return shape == .solid ? AnyShapeStyle(Color.ink) : AnyShapeStyle(.secondary)
    }
}

/// A number as on a flip-dot board: the digit's dots in the foreground style,
/// the unlit rest of the board faintly behind them.
struct DotNumber: View {
    var value: Int
    var dot: CGFloat = 4

    var body: some View {
        let digits = DotDigits.digits(of: value)
        let gap = dot / 4
        let pitch = dot + gap
        // Digits stand one empty column apart.
        let digitPitch = CGFloat(DotDigits.columns + 1) * pitch

        Canvas { context, _ in
            var lit = Path()
            var unlit = Path()
            for (index, digit) in digits.enumerated() {
                let cells = Set(DotDigits.cells(of: digit))
                for row in 0..<DotDigits.rows {
                    for column in 0..<DotDigits.columns {
                        let place = CGRect(
                            x: CGFloat(index) * digitPitch + CGFloat(column) * pitch,
                            y: CGFloat(row) * pitch,
                            width: dot,
                            height: dot
                        )
                        if cells.contains(DotDigits.Cell(column: column, row: row)) {
                            lit.addEllipse(in: place)
                        } else {
                            unlit.addEllipse(in: place)
                        }
                    }
                }
            }
            context.fill(lit, with: .foreground)
            context.opacity = 0.13
            context.fill(unlit, with: .foreground)
        }
        .frame(
            width: CGFloat(digits.count) * digitPitch - pitch - gap,
            height: CGFloat(DotDigits.rows) * pitch - gap
        )
        .accessibilityLabel(String(value))
    }
}

/// How long something has waited, as the face of a die. `Age.pips` sets the thresholds.
struct WaitDie: View {
    enum Tone {
        case ink
        case quiet
        case alert
    }

    var pips: Int
    var tone = Tone.ink
    var size: CGFloat = 36

    var body: some View {
        Canvas { context, canvas in
            let pip = canvas.width * 0.16
            var dots = Path()
            for place in Self.places(for: pips) {
                dots.addEllipse(in: CGRect(
                    x: place.x * canvas.width - pip / 2,
                    y: place.y * canvas.height - pip / 2,
                    width: pip,
                    height: pip
                ))
            }
            context.fill(dots, with: .foreground)
        }
        .foregroundStyle(pipColor)
        .frame(width: size, height: size)
        .background(tileColor, in: .rect(cornerRadius: size * 0.28))
        .accessibilityHidden(true)
    }

    private static func places(for pips: Int) -> [UnitPoint] {
        let near = 0.27, middle = 0.5, far = 0.73
        let corners = [
            UnitPoint(x: near, y: near), UnitPoint(x: far, y: near),
            UnitPoint(x: near, y: far), UnitPoint(x: far, y: far),
        ]
        let center = UnitPoint(x: middle, y: middle)
        let diagonal = [UnitPoint(x: far, y: near), UnitPoint(x: near, y: far)]

        switch min(max(pips, 1), 6) {
        case 1: return [center]
        case 2: return diagonal
        case 3: return diagonal + [center]
        case 4: return corners
        case 5: return corners + [center]
        default: return corners + [UnitPoint(x: near, y: middle), UnitPoint(x: far, y: middle)]
        }
    }

    private var pipColor: Color {
        switch tone {
        case .ink: .ink
        case .quiet: .primary.opacity(0.4)
        case .alert: .red
        }
    }

    private var tileColor: Color {
        switch tone {
        case .ink: .primary.opacity(0.07)
        case .quiet: .primary.opacity(0.045)
        case .alert: .red.opacity(0.12)
        }
    }
}

/// The dotted paper under the cards, drawn in the foreground style.
struct DotGrid: View {
    private let spacing: CGFloat = 16
    private let dotSize: CGFloat = 1.5

    var body: some View {
        Canvas { context, size in
            var dots = Path()
            var y = spacing / 2
            while y < size.height {
                var x = spacing / 2
                while x < size.width {
                    dots.addEllipse(in: CGRect(x: x - dotSize / 2, y: y - dotSize / 2, width: dotSize, height: dotSize))
                    x += spacing
                }
                y += spacing
            }
            context.fill(dots, with: .foreground)
        }
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Dots and chips") {
    VStack(alignment: .leading, spacing: 18) {
        HStack(spacing: 14) {
            DotMark(shape: .solid)
            DotMark(shape: .solid, isAlert: true)
            DotMark(shape: .half)
            DotMark(shape: .ring)
            DotMark(shape: .dashed)
            DotMark(shape: .half, size: 20)
            DotMark(shape: .dashed, size: 20)
        }
        HStack(alignment: .bottom, spacing: 14) {
            DotNumber(value: 1_234_567_890)
            DotNumber(value: 8)
                .foregroundStyle(.red)
            DotNumber(value: 3, dot: 2)
        }
        HStack(spacing: 10) {
            ForEach(1...6, id: \.self) { pips in
                WaitDie(pips: pips)
            }
            WaitDie(pips: 3, tone: .quiet)
            WaitDie(pips: 5, tone: .alert)
        }
        FlowLayout {
            Text("acme/storefront #412 · by noor").foregroundStyle(.secondary)
            Chip(text: "into release/2.8", tone: .ink)
            Chip(text: "approved")
            Chip(text: "checks failing", tone: .alert)
        }
        .font(.callout)
        Button("Review") {}
            .buttonStyle(PrimaryPillButtonStyle())
        DotGrid()
            .foregroundStyle(.tertiary)
            .frame(height: 40)
    }
    .padding(30)
    .frame(width: 520)
}
#endif
