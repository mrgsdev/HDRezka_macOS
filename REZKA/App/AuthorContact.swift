import Foundation

/// Where to write to the author about anything: a bug, an idea, a request. Shown in Settings, the Help
/// menu and the About panel.
enum AuthorContact {
    static let telegram = URL(string: "https://t.me/rezkamovie?direct")!
    /// As the link reads, without the scheme and the query.
    static let telegramTitle = "t.me/rezkamovie"
}
