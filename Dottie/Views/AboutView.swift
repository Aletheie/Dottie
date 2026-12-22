import Foundation
import SwiftUI

struct AboutView: View {
    static let windowID = "about"

    var body: some View {
        VStack(spacing: 0) {
            DottieMark(size: 84, palette: .onBrandBackground)
                .shadow(color: Color.brandBackgroundBottom.opacity(0.35), radius: 14, y: 8)
                .frame(maxWidth: .infinity)
                .frame(height: 150)
                .background {
                    BrandBackground()
                        .ignoresSafeArea(edges: .top)
                }

            VStack(spacing: 22) {
                VStack(spacing: 4) {
                    Wordmark(size: 34)
                    Text("What to jump on right now.")
                        .font(.system(.title3, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                DotLegend()

                VStack(spacing: 3) {
                    Text(Self.version)
                    Text("Reads GitHub through the GitHub CLI.\nNever writes to it.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 28)
            .padding(.top, 22)
            .padding(.bottom, 26)
        }
        .frame(width: 340)
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        guard let build = info?["CFBundleVersion"] as? String, !build.isEmpty else { return "Version \(version)" }
        return "Version \(version) (\(build))"
    }
}

private struct DotLegend: View {
    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
            row(DotMark(shape: .solid), "Yours to act on")
            row(DotMark(shape: .half), "With others, or shared with a team")
            row(DotMark(shape: .ring), "Parked, nobody is waiting")
            row(DotMark(shape: .dashed), "Not yet, or a guess")
            row(DotMark(shape: .solid, isAlert: true), "Late or broken")
            row(WaitDie(pips: 5, size: 18), "More dots, longer wait")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HierarchicalShapeStyle.quaternary.opacity(0.5), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How to read the dots")
    }

    private func row(_ mark: some View, _ meaning: String) -> some View {
        GridRow {
            mark
                .gridColumnAlignment(.center)
            Text(meaning)
        }
        .accessibilityElement(children: .combine)
    }
}

struct AboutCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("About Dottie") {
            openWindow(id: AboutView.windowID)
        }
    }
}

#if DEBUG
#Preview("About") {
    AboutView()
}
#endif
