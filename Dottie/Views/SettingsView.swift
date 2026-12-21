import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettings()
            }
            Tab("Lists", systemImage: "list.bullet") {
                ListSettings()
            }
        }
        .scenePadding(.bottom)
        .frame(width: 480)
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        Form {
            Section {
                Picker("Refresh automatically", selection: $model.refreshInterval) {
                    ForEach(RefreshInterval.allCases) { interval in
                        Text(interval.title).tag(interval)
                    }
                }
            }

            Section {
                Toggle("Notify about new review requests and mentions", isOn: $model.notificationsEnabled)
                if model.notificationsEnabled && model.notificationsDenied {
                    SettingsNote("Notifications for Dottie are turned off in System Settings.")
                }
                LaunchAtLoginToggle()
                if let warning = model.loginItemWarning {
                    SettingsNote(warning)
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            await model.checkNotificationPermission()
        }
    }
}

private struct ListSettings: View {
    @Environment(AppModel.self) private var model
    @State private var limitsOwners = false
    @State private var branchText = ""
    @FocusState private var isBranchFocused: Bool
    @State private var notesRepositoryText = ""
    @FocusState private var isNotesRepositoryFocused: Bool

    var body: some View {
        @Bindable var model = model

        Form {
            Section {
                TextField("High-priority branch", text: $branchText, prompt: Text(PriorityBranch.defaultPrefix))
                    .focused($isBranchFocused)
                    .autocorrectionDisabled()
                    .onSubmit { model.setPriorityBranchPrefix(branchText) }
            } footer: {
                SettingsNote("The start of the branch name; whatever follows, like a version, is ignored. Pull requests into such a branch come first, and an open release with your changes in it is listed under Your reviews. Leave it empty to turn this off.")
            }

            Section {
                Toggle("Show what might be waiting on you", isOn: $model.showsMaybe)
            } footer: {
                SettingsNote("The Maybe list: approvals that come with a note, replies after your comments, new commits after your review. Dottie guesses these, so they never count as waiting.")
            }

            Section {
                TextField(
                    "Repository for notes",
                    text: $notesRepositoryText,
                    prompt: Text(model.board.mostCommonRepository ?? "owner/name")
                )
                .focused($isNotesRepositoryFocused)
                .autocorrectionDisabled()
                .onSubmit { model.setNotesRepository(notesRepositoryText) }
            } footer: {
                SettingsNote("Where a bare number like #123 in a note leads. Leave it empty and Dottie uses the repository most of your board is about.")
            }

            Section {
                Picker("Show work from", selection: $limitsOwners) {
                    Text("All organizations").tag(false)
                    Text("Only selected").tag(true)
                }
                .pickerStyle(.radioGroup)

                if limitsOwners {
                    if let warning = model.ownersWarning {
                        SettingsNote(warning)
                    } else if model.owners.isEmpty {
                        SettingsNote(model.hasLoadedOwners ? "No organizations to choose from." : "Loading from GitHub")
                    }
                    ForEach(model.owners) { owner in
                        Toggle(isOn: selected(owner)) {
                            Text(owner.login)
                            if let detail = detail(for: owner) {
                                Text(detail)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                }
            } footer: {
                if limitsOwners && model.scope.isAll && !model.owners.isEmpty {
                    SettingsNote("Nothing is selected yet, so Dottie still shows everything.")
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            limitsOwners = !model.scope.isAll
            branchText = model.priorityBranchPrefix
            notesRepositoryText = model.notesRepository
        }
        // A text field has no single moment of being done: the branch is also saved
        // when the field loses focus and when the pane closes.
        .onChange(of: isBranchFocused) {
            if !isBranchFocused { model.setPriorityBranchPrefix(branchText) }
        }
        .onChange(of: isNotesRepositoryFocused) {
            if !isNotesRepositoryFocused { model.setNotesRepository(notesRepositoryText) }
        }
        .onDisappear {
            model.setNotesRepository(notesRepositoryText)
            model.setPriorityBranchPrefix(branchText)
        }
        .onChange(of: limitsOwners) {
            if !limitsOwners { model.scope = .all }
        }
        .task {
            await model.loadOwners()
        }
    }

    private func detail(for owner: RepositoryOwner) -> String? {
        if owner.isPersonal { return "Your account" }
        guard let name = owner.name, !name.isEmpty, name != owner.login else { return nil }
        return name
    }

    private func selected(_ owner: RepositoryOwner) -> Binding<Bool> {
        Binding {
            model.isSelected(owner)
        } set: { isOn in
            model.setSelected(isOn, for: owner)
        }
    }
}

struct LaunchAtLoginToggle: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Toggle("Launch at login", isOn: Binding {
            model.launchesAtLogin
        } set: { enabled in
            model.setLaunchesAtLogin(enabled)
        })
    }
}

private struct SettingsNote: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
#Preview("Settings") {
    SettingsView()
        .environment(PreviewData.model())
}

#Preview("Lists pane") {
    ListSettings()
        .environment(PreviewData.model())
        .frame(width: 480)
}
#endif
