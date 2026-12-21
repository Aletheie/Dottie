import SwiftUI

/// The user's own notes as a list to tick off. A pasted list becomes one line per point.
struct NotesPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let open = model.openTasks
        let done = model.doneTasks

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .center) {
                        PanelHeading(title: "Notes")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !open.isEmpty {
                            Text("\(open.count) open")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 2)
                        }
                    }
                    NoteComposer()
                    ForEach(open) { task in
                        NoteRow(task: task)
                    }
                    if open.isEmpty && done.isEmpty {
                        PageNote(text: hint)
                    }
                }

                if !done.isEmpty {
                    VStack(alignment: .leading, spacing: 9) {
                        PanelHeading(title: "Done")
                        ForEach(done) { task in
                            NoteRow(task: task)
                        }
                        PageNote(text: "A ticked note stays here for a day.")
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .environment(\.openURL, OpenURLAction { url in
            LinkOpener.open(url)
            return .handled
        })
    }

    private var hint: String {
        let numbers = model.referenceRepository.map { "A number like #123 links to \($0)." }
            ?? "Write owner/name#123 to link an issue or a pull request."
        return "Paste a list and each point becomes a line to tick off. \(numbers)"
    }
}

private struct PanelHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(.headline, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct NoteComposer: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ""

    private var isEmpty: Bool {
        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Add a note or paste a list", text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...10)
                .onSubmit(add)

            Button(action: add) {
                Image(systemName: "arrow.up.circle.fill")
                    .imageScale(.large)
            }
            .buttonStyle(.plain)
            .foregroundStyle(isEmpty ? .tertiary : .primary)
            .disabled(isEmpty)
            .help("Add")
            .accessibilityLabel("Add")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .cardFace(radius: 12)
    }

    private func add() {
        guard !isEmpty else { return }
        withAnimation(.snappy) {
            model.addTasks(from: draft)
        }
        draft = ""
    }
}

private struct NoteRow: View {
    let task: NoteTask

    @Environment(AppModel.self) private var model
    @State private var isHovered = false
    @State private var draft: String?
    @FocusState private var isEditing: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Button {
                withAnimation(.snappy) {
                    model.setDone(!task.isDone, for: task)
                }
            } label: {
                TickDot(isDone: task.isDone, isHovered: isHovered)
            }
            .buttonStyle(.plain)
            .padding(.top, 1)
            .help(task.isDone ? "Not done after all" : "Done")
            .accessibilityLabel(task.isDone ? "Mark as not done" : "Mark as done")

            if let draft {
                TextField("Note", text: Binding { draft } set: { self.draft = $0 }, axis: .vertical)
                    .textFieldStyle(.plain)
                    .focused($isEditing)
                    .onSubmit(save)
                    .onExitCommand { self.draft = nil }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(shownText)
                    .foregroundStyle(task.isDone ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    withAnimation(.snappy) {
                        model.delete(task)
                    }
                } label: {
                    Image(systemName: "xmark")
                        .imageScale(.small)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .opacity(isHovered ? 1 : 0)
                .padding(.top, 2)
                .help("Delete")
                .accessibilityLabel("Delete")
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .cardFace(radius: 12, isHovered: isHovered)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .onTapGesture(count: 2, perform: edit)
        .contextMenu {
            Button("Edit", action: edit)
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(task.text, forType: .string)
            }
            Button("Delete") {
                model.delete(task)
            }
        }
        .onChange(of: isEditing) {
            if !isEditing { save() }
        }
    }

    private func edit() {
        draft = task.text
        isEditing = true
    }

    private func save() {
        guard let draft else { return }
        self.draft = nil
        model.setText(draft, for: task)
    }

    private var shownText: AttributedString {
        var whole = AttributedString()
        for piece in NotePiece.pieces(of: task.text) {
            switch piece {
            case .text(let text):
                whole += AttributedString(text)
            case .reference(let shown, let repo, let number):
                var run = AttributedString(shown)
                if let url = model.link(repo: repo, number: number) {
                    run.link = url
                    run.foregroundColor = task.isDone ? .secondary : .primary
                    run.underlineStyle = Text.LineStyle(pattern: .dot, color: .secondary)
                    run.font = .body.weight(.medium)
                }
                whole += run
            }
        }
        if task.isDone {
            whole.strikethroughStyle = Text.LineStyle(pattern: .solid, color: .secondary)
        }
        return whole
    }
}

/// A ring to tick; ticked, it fills like the dot of something that is settled.
private struct TickDot: View {
    let isDone: Bool
    let isHovered: Bool

    var body: some View {
        ZStack {
            if isDone {
                Circle().fill(.secondary)
            } else {
                Circle().strokeBorder(.secondary, lineWidth: 1.5)
            }
            Image(systemName: "checkmark")
                .font(.system(size: 8, weight: .heavy))
                .foregroundStyle(isDone ? AnyShapeStyle(Color.card) : AnyShapeStyle(.tertiary))
                .opacity(isDone || isHovered ? 1 : 0)
        }
        .frame(width: 15, height: 15)
        .contentShape(.circle)
    }
}
