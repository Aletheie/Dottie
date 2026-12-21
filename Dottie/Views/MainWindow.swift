import SwiftUI

struct MainWindow: View {
    static let id = "main"

    @Environment(AppModel.self) private var model
    @FocusState private var filterFocused: Bool

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
        } detail: {
            DetailView()
        }
        .navigationTitle(model.selection.heading)
        .navigationSubtitle(model.statusLine)
        .searchable(text: $model.filter, prompt: "Filter by title, repo or author")
        .searchFocused($filterFocused)
        .toolbar {
            // The mark isn't a control, so it gets no glass of its own.
            ToolbarItem(placement: .navigation) {
                DottieMark(size: 20)
            }
            .sharedBackgroundVisibility(.hidden)

            ToolbarItem {
                Button {
                    model.hideSelectedItem()
                } label: {
                    Label("Hide", systemImage: "eye.slash")
                }
                .help("Hide until something changes")
                .disabled(model.selectedItem == nil)
            }
            ToolbarItem {
                let isPinned = model.selectedItem.map(model.isPinned) ?? false
                Button {
                    model.togglePinOfSelectedItem()
                } label: {
                    Label(isPinned ? "Unpin" : "Pin", systemImage: isPinned ? "pin.slash" : "pin")
                }
                .help(isPinned ? "Unpin" : "Keep on this list until unpinned")
                .disabled(model.selectedItem == nil)
            }
            ToolbarSpacer(.fixed)
            ToolbarItem {
                Button {
                    Task { await model.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .symbolEffect(.rotate, options: .repeat(.continuous), isActive: model.isLoading)
                }
                .help("Refresh")
            }
            ToolbarSpacer(.fixed)
            ToolbarItem {
                Button {
                    model.showsNotes.toggle()
                } label: {
                    Label("Notes", systemImage: "checklist")
                }
                .help(model.showsNotes ? "Hide notes" : "Show notes")
            }
        }
        .inspector(isPresented: $model.showsNotes) {
            NotesPanel()
                .inspectorColumnWidth(min: 250, ideal: 310, max: 440)
        }
        .onChange(of: model.filterFocusRequests) {
            filterFocused = true
        }
        .frame(minWidth: 680, minHeight: 420)
    }
}

#if DEBUG
private func window(_ model: AppModel, width: CGFloat = 940, height: CGFloat = 620) -> some View {
    MainWindow()
        .environment(model)
        .frame(width: width, height: height)
}

#Preview("Start here") {
    window(PreviewData.model())
}

#Preview("Notes") {
    window(PreviewData.model(showsNotes: true), width: 1100)
}

#Preview("A pinned leftover") {
    window(PreviewData.model(selection: .reviewDirect, pinsLeftover: true))
}

#Preview("A list") {
    window(PreviewData.model(selection: .needsAuthor))
}

#Preview("Ready, with a stacked one") {
    window(PreviewData.model(selection: .ready))
}

#Preview("Maybe") {
    window(PreviewData.model(selection: .maybe))
}

#Preview("Mentions, with a warning") {
    window(PreviewData.model(
        warnings: ["GitHub left some parts out: Resource not accessible by personal access token"],
        selection: .mentions
    ))
}

#Preview("All clear") {
    window(PreviewData.emptyModel())
}

#Preview("Not signed in") {
    window(PreviewData.failedModel())
}

#Preview("Your reviews") {
    window(PreviewData.model(selection: .reviewDirect))
}

#Preview("A narrow window") {
    window(PreviewData.model(), width: 680, height: 520)
}

#Preview("The top pick, selected") {
    window(PreviewData.model(selectsFirstItem: true))
}

#Preview("With reviewers") {
    window(PreviewData.model(selection: .withReviewers))
}

#Preview("Assigned to you") {
    window(PreviewData.model(selection: .assigned))
}

#Preview("A review, selected") {
    window(PreviewData.model(selection: .reviewDirect, selectsFirstItem: true))
}
#endif
