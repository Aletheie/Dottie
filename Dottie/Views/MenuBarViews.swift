import AppKit
import SwiftUI

struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let count = model.board.waitingCount

        Group {
            if count > 0 {
                Label {
                    Text(String(count))
                } icon: {
                    Image(nsImage: MenuBarMark.filled)
                }
                .labelStyle(.titleAndIcon)
            } else {
                Image(nsImage: MenuBarMark.hollow)
            }
        }
        .accessibilityLabel(count > 0 ? "Dottie, \(count) waiting on you" : "Dottie, nothing waiting on you")
        // This label lives as long as the app does, so it's the one place that can open
        // the main window for code outside any window: launch, the Dock, a notification.
        .task(id: model.windowRequests) {
            guard model.takeWindowRequest() else { return }
            openWindow(id: MainWindow.windowID)
            NSApp.activate()
        }
    }
}

struct MenuBarMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.board.picks.isEmpty {
            Text(placeholder)
        } else {
            ForEach(model.board.picks) { pick in
                Button {
                    model.open(pick.item)
                } label: {
                    Text("\(pick.verb): \(pick.item.titleParts.subject.shortened(to: Self.titleLimit))")
                    Text(pick.item.reference)
                }
            }
        }

        Divider()

        Button("Refresh") {
            Task { await model.refresh() }
        }
        .keyboardShortcut("r")

        Button("Open Dottie") {
            model.showMainWindow()
        }

        Divider()

        LaunchAtLoginToggle()

        Divider()

        Button("Quit Dottie") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    private var placeholder: String {
        if model.hasData { return SectionKind.start.emptyText }
        return model.error?.title ?? "Loading from GitHub"
    }

    /// Keeps the menu from growing as wide as the longest title.
    private static let titleLimit = 56
}
