import SwiftUI

/// Things that went wrong without stopping the board, along the bottom of the page.
struct NoticeBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let notices = currentNotices

        if !notices.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(notices, id: \.self) { notice in
                    Label {
                        Text(notice)
                            .textSelection(.enabled)
                    } icon: {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .rect(cornerRadius: 14))
            .padding(12)
        }
    }

    private var currentNotices: [String] {
        // Without data the error takes the whole pane instead; see DetailView.
        guard model.hasData else { return [] }
        let stale = model.error.map { ["\($0.title). \($0.advice) Showing the last known state."] } ?? []
        return stale + model.warnings
    }
}
