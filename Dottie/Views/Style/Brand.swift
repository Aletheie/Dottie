import AppKit
import SwiftUI

// The mark is a dot with a smaller one beside it: what is yours, and the one to jump on next.
// Its two colours, BrandInk and BrandSpot, live in the asset catalog; Xcode generates
// Color.brandInk and Color.brandSpot from them.

extension Color {
    static let brandBackgroundTop = Color(red: 0.29, green: 0.25, blue: 0.72)
    static let brandBackgroundGlow = Color(red: 0.42, green: 0.36, blue: 0.88)
    static let brandBackgroundBottom = Color(red: 0.10, green: 0.09, blue: 0.30)
    static let brandBackgroundSpot = Color(red: 0.725, green: 0.702, blue: 1)
}

// MARK: - The mark

/// The two dots of the mark in a square. The proportions match the artwork in AppIcon.icon.
nonisolated struct MarkGeometry {
    /// The large dot, with a round bite where the small one sits.
    let dot: Path
    let spot: Path

    /// - Parameters:
    ///   - inset: Room left around the mark, for a stroke.
    ///   - gap: The space between the two dots, as a share of the large one's radius.
    ///     Small renderings need a wider one to keep the dots apart.
    init(side: CGFloat, inset: CGFloat = 0, gap: CGFloat = 0.115) {
        let radius = side / 2 - inset
        let center = CGPoint(x: side / 2, y: side / 2)
        let spotRadius = radius * 0.30
        let reach = radius * 0.98 * 0.5.squareRoot()
        let spotCenter = CGPoint(x: center.x + reach, y: center.y - reach)

        func circle(at point: CGPoint, radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        }

        spot = circle(at: spotCenter, radius: spotRadius)
        dot = circle(at: center, radius: radius)
            .subtracting(circle(at: spotCenter, radius: spotRadius + radius * gap))
    }
}

struct DottieMark: View {
    struct Palette {
        var dot: AnyShapeStyle
        var spot: AnyShapeStyle

        init(dot: some ShapeStyle, spot: some ShapeStyle) {
            self.dot = AnyShapeStyle(dot)
            self.spot = AnyShapeStyle(spot)
        }

        static let brand = Palette(dot: Color.brandInk, spot: Color.brandSpot)
        static let onBrandBackground = Palette(dot: Color.white, spot: Color.brandBackgroundSpot)
        static let quiet = Palette(dot: .quaternary, spot: .tertiary)
    }

    var size: CGFloat
    var palette = Palette.brand
    /// The large dot as a ring: nothing is waiting.
    var isHollow = false
    /// The small dot circles the large one: Dottie is fetching.
    var isOrbiting = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasTurned = false

    var body: some View {
        let line = max(1.5, size * 0.075)
        let geometry = MarkGeometry(side: size, inset: isHollow ? line / 2 : 0, gap: isHollow ? 0.19 : 0.115)

        ZStack {
            if isHollow {
                geometry.dot.stroke(palette.dot, style: StrokeStyle(lineWidth: line, lineJoin: .round))
            } else {
                geometry.dot.fill(palette.dot)
            }
            geometry.spot.fill(palette.spot)
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(hasTurned ? 360 : 0))
        .onAppear {
            guard isOrbiting, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: false)) {
                hasTurned = true
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - The name

struct Wordmark: View {
    var size: CGFloat = 28

    var body: some View {
        HStack(spacing: 0) {
            Text(verbatim: "Dott")
            // A dotless i, with the brand's dot drawn where the font would put its own:
            // the offset is measured from the top of the line.
            Text(verbatim: "\u{131}")
                .overlay(alignment: .top) {
                    Circle()
                        .fill(Color.brandSpot)
                        .frame(width: size * 0.225, height: size * 0.225)
                        .offset(y: size * 0.286)
                }
            Text(verbatim: "e")
        }
        .font(.system(size: size, weight: .bold, design: .rounded))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dottie")
    }
}

// MARK: - The background

struct BrandBackground: View {
    var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5], [0.62, 0.38], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1],
            ],
            colors: [
                .brandBackgroundTop, .brandBackgroundGlow, .brandBackgroundTop,
                .brandBackgroundTop, .brandBackgroundGlow,
                Color.brandBackgroundTop.mix(with: .brandBackgroundBottom, by: 0.45),
                .brandBackgroundBottom, .brandBackgroundBottom, .brandBackgroundBottom,
            ]
        )
    }
}

// MARK: - The menu bar

/// The mark as a template image, so the system colours it to suit the menu bar.
enum MenuBarMark {
    static let filled = makeImage(isHollow: false)
    static let hollow = makeImage(isHollow: true)

    private static func makeImage(isHollow: Bool) -> NSImage {
        let side: CGFloat = 16
        let line: CGFloat = 1.5
        // Flipped, so "up and to the right" means the same here as in SwiftUI.
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let geometry = MarkGeometry(side: side, inset: isHollow ? 0.5 + line / 2 : 0.5, gap: isHollow ? 0.24 : 0.17)
            context.setFillColor(NSColor.black.cgColor)
            context.setStrokeColor(NSColor.black.cgColor)
            context.setLineWidth(line)
            context.addPath(geometry.dot.cgPath)
            if isHollow {
                context.strokePath()
            } else {
                context.fillPath()
            }
            context.addPath(geometry.spot.cgPath)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }
}

#if DEBUG
#Preview("Brand") {
    VStack(alignment: .leading, spacing: 24) {
        HStack(spacing: 20) {
            DottieMark(size: 72)
            DottieMark(size: 72, isHollow: true)
            DottieMark(size: 72, palette: .quiet)
            DottieMark(size: 72, palette: .quiet, isHollow: true)
            DottieMark(size: 72, palette: .onBrandBackground)
                .padding(24)
                .background { BrandBackground() }
                .clipShape(.rect(cornerRadius: 28))
        }
        HStack(alignment: .firstTextBaseline, spacing: 24) {
            Wordmark(size: 64)
            Text(verbatim: "Dottie")
                .font(.system(size: 64, weight: .bold, design: .rounded))
                .foregroundStyle(.tertiary)
        }
        HStack(alignment: .center, spacing: 16) {
            DottieMark(size: 22)
            Wordmark(size: 22)
            DottieMark(size: 14)
            Wordmark(size: 14)
            Image(nsImage: MenuBarMark.filled)
            Image(nsImage: MenuBarMark.hollow)
            Image(nsImage: MenuBarMark.filled)
                .resizable()
                .frame(width: 64, height: 64)
            Image(nsImage: MenuBarMark.hollow)
                .resizable()
                .frame(width: 64, height: 64)
        }
    }
    .padding(30)
}
#endif
