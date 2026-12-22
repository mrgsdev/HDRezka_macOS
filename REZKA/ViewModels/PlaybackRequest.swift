import Foundation

/// What the player plays.
struct PlaybackRequest {
    let postId: String
    let title: String
    let posterURL: URL?
    let favs: String
    /// Changes when another dub is picked in the player.
    var translator: Translator
    /// All seasons for this translator; used for "next episode".
    var seasons: [Season]
    var seasonId: String?
    var episodeId: String?
    /// nil resumes from the saved position.
    var startPosition: Double?
    /// «Сначала»: from `startPosition` even when it plays already. Otherwise the player only comes
    /// forward then, wherever it is by now.
    var startsOver = false
    /// For «Итоги».
    var genres: [String]?
    var kind: MediaKind?
    var path: String?
    /// For the achievements: where the title is from and when it came out.
    var countries: [String]?
    var year: Int?
    /// Every dub of the title, for the player's dub panel; nil shows only the one playing.
    var translators: [Translator]?
}
