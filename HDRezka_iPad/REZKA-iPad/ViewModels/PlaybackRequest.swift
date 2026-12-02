import Foundation

/// What the player plays.
struct PlaybackRequest: Hashable {
    let postId: String
    let title: String
    let posterURL: URL?
    let favs: String
    let translator: Translator
    /// All seasons for this translator; used for "next episode".
    let seasons: [Season]
    var seasonId: String?
    var episodeId: String?
    /// nil resumes from the saved position, 0 starts over.
    var startPosition: Double?
    var kind: MediaKind?
}
