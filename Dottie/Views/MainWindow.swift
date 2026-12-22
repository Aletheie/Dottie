import SwiftUI

struct MainWindow: View {
    static let windowID = "main"

    @Environment(AppModel.self) private var model
    @FocusState private var isFilterFocused: Bool

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
        } detail: {
            DetailView()
        }
        .navigationTitle(model.selectedSection.heading)
        .navigationSubtitle(model.statusLine)
        .searchable(text: $model.filter, prompt: "Filter by title, repo or author")
        .searchFocused($isFilterFocused)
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
            isFilterFocused = true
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
    window(PreviewData.makeModel())
}

#Preview("Notes") {
    window(PreviewData.makeModel(showsNotes: true), width: 1100)
}

#Preview("A pinned leftover") {
    window(PreviewData.makeModel(selectedSection: .reviewDirect, pinsLeftover: true))
}

#Preview("A list") {
    window(PreviewData.makeModel(selectedSection: .needsAuthor))
}

#Preview("Ready, with a stacked one") {
    window(PreviewData.makeModel(selectedSection: .ready))
}

#Preview("Maybe") {
    window(PreviewData.makeModel(selectedSection: .maybe))
}

#Preview("Mentions, with a warning") {
    window(PreviewData.makeModel(
        warnings: ["GitHub left some parts out: Resource not accessible by personal access token"],
        selectedSection: .mentions
    ))
}

#Preview("All clear") {
    window(PreviewData.makeEmptyModel())
}

#Preview("Not signed in") {
    window(PreviewData.makeFailedModel())
}

#Preview("Your reviews") {
    window(PreviewData.makeModel(selectedSection: .reviewDirect))
}

#Preview("A narrow window") {
    window(PreviewData.makeModel(), width: 680, height: 520)
}

#Preview("The top pick, selected") {
    window(PreviewData.makeModel(selectsFirstItem: true))
}

#Preview("With reviewers") {
    window(PreviewData.makeModel(selectedSection: .withReviewers))
}

#Preview("Assigned to you") {
    window(PreviewData.makeModel(selectedSection: .assigned))
}

#Preview("A review, selected") {
    window(PreviewData.makeModel(selectedSection: .reviewDirect, selectsFirstItem: true))
}
#endif
