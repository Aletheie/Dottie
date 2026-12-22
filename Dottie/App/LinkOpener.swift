import AppKit
import Foundation

/// Links come from API data, so only the ones that lead to github.com over https are ever opened.
nonisolated enum LinkOpener {
    static func isAllowed(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host()?.lowercased() == "github.com"
    }

    @MainActor
    static func open(_ url: URL?) {
        guard let url, isAllowed(url) else { return }
        NSWorkspace.shared.open(url)
    }
}
