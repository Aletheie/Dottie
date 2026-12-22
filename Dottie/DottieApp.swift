import SwiftUI

@main
struct DottieApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let model = AppModel.shared

    var body: some Scene {
        Window("Dottie", id: MainWindow.windowID) {
            MainWindow()
                .environment(model)
        }
        .defaultSize(width: 940, height: 620)
        // AppDelegate opens the window, so that a start at login stays quiet.
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commands {
            DottieCommands(model: model)
        }

        Window("About Dottie", id: AboutView.windowID) {
            AboutView()
                .windowMinimizeBehavior(.disabled)
                .windowResizeBehavior(.disabled)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .windowBackgroundDragBehavior(.enabled)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        MenuBarExtra(isInserted: .constant(!AppEnvironment.isInert)) {
            MenuBarMenu()
                .environment(model)
        } label: {
            MenuBarLabel()
                .environment(model)
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

private struct DottieCommands: Commands {
    let model: AppModel

    var body: some Commands {
        SidebarCommands()

        CommandGroup(replacing: .appInfo) {
            AboutCommand()
        }

        CommandGroup(replacing: .textEditing) {
            Button("Filter") {
                model.focusFilter()
            }
            .keyboardShortcut("f")
        }
        CommandGroup(before: .toolbar) {
            Button("Refresh") {
                Task { await model.refresh() }
            }
            .keyboardShortcut("r")
            Button(model.showsNotes ? "Hide Notes" : "Show Notes") {
                model.showMainWindow()
                model.showsNotes.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            Divider()
        }
        CommandGroup(before: .windowList) {
            Button("Dottie") {
                model.showMainWindow()
            }
            .keyboardShortcut("0")
        }
        // There is no help book, so no menu item that would only say so.
        CommandGroup(replacing: .help) {}
    }
}
