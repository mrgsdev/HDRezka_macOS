import AppKit

/// Where to write to the author about anything: a bug, an idea, a request. A button in Settings, an
/// item in the Help menu and a line in the About panel, all to the author's Telegram.
enum AuthorContact {
    static let telegram = URL(string: "https://t.me/rezkamovie?direct")!

    @MainActor
    static func open() {
        NSWorkspace.shared.open(telegram)
    }
}
