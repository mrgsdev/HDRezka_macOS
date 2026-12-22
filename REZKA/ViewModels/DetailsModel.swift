import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class DetailsModel {
    enum State {
        case loading
        case loaded(MediaDetails)
        case failed(Error)
    }

    let item: MediaItem
    private(set) var state: State = .loading
    private(set) var translator: Translator?
    private(set) var seasons: [Season] = []
    var selectedSeasonId: String?
    /// Every dub's seasons by translator id, filled in the background for the dub menu.
    private(set) var seasonsByTranslator: [String: [Season]] = [:]
    private(set) var isLoadingEpisodes = false
    private(set) var episodesError: Error?
    /// The account's bookmark folders, the same as in the posters' menu, so one made there is here too;
    /// nil hides the bookmark button (logged out).
    var bookmarkFolders: [BookmarkFolder]? {
        details?.bookmarkFolders.map { PosterMenuModel.shared.folders ?? $0 }
    }
    private(set) var bookmarkedIn: Set<String> = []
    /// Folders a title was put in from a poster's menu while this page loads, by post id: the page may
    /// have been made before that.
    @ObservationIgnored private var addedWhileLoading: [String: Set<String>] = [:]
    /// Shown in a "Не получилось" alert: a failed bookmark, watched-mark change, vote or like.
    var actionError: String?
    /// Schedule ids of the episodes marked "просмотрено" in the account.
    private(set) var watchedEpisodes: Set<String> = []
    private(set) var comments: [Comment] = []
    private(set) var hasMoreComments = false
    private(set) var isLoadingComments = false
    private(set) var commentsError: Error?
    private var commentsPage = 0
    /// Bumped when the reviews load again from the first page: a page still on its way from before
    /// belongs to the old list and is dropped.
    private var commentsGeneration = 0
    /// Comments whose like is on its way to the site.
    private(set) var likingComments: Set<String> = []
    /// The account's own comments being deleted.
    private(set) var deletingComments: Set<String> = []
    /// What the site said to the last review sent, or why it failed; nil hides it.
    var commentNotice: CommentNotice?

    struct CommentNotice: Equatable {
        let text: String
        let isError: Bool
        /// The field it belongs under: nil for the one at the top, or a reply's or an edit's.
        let place: CommentComposer.Mode?
    }
    /// The site's rating of the title; changes once the account votes.
    private(set) var siteRating: SiteRating?
    /// The vote sent from this Mac, if any: after voting the site no longer says which one it was.
    private(set) var myRating: Int?
    private(set) var isRating = false
    private(set) var isOpeningTrailer = false

    init(item: MediaItem) {
        self.item = item
    }

    var details: MediaDetails? {
        if case let .loaded(details) = state { details } else { nil }
    }

    var selectedSeason: Season? {
        seasons.first { $0.id == selectedSeasonId } ?? seasons.first
    }

    func loadIfNeeded() async {
        if details == nil { await load() }
    }

    func load() async {
        state = .loading
        addedWhileLoading = [:]
        let asked = PosterMenuModel.shared.stamp
        do {
            // Never a page kept from before: a folder it doesn't know the title is in would take it out.
            let details = try await RezkaClient.shared.details(path: item.path, fresh: true)
            AgeBook.remember(details, path: item.path)
            // Playing now, perhaps in a dub picked there a moment ago, else watched last.
            let lastDub = PlayerPresenter.shared.dub(of: details.postId) ?? WatchProgressStore.shared.last(postId: details.postId)?.translatorId
            // Without Premium, premium dubs play only a teaser, so default to a free one.
            let playable = AuthSession.shared.isPremium ? details.translators : details.translators.filter { !$0.isPremium }
            let pool = playable.isEmpty ? details.translators : playable
            let chosen = pool.first { $0.id == lastDub }
                ?? pool.first { $0.id == details.activeTranslatorId }
                ?? pool.first
            translator = chosen
            bookmarkedIn = details.bookmarkedIn.union(addedWhileLoading[details.postId] ?? [])
            if let folders = details.bookmarkFolders { PosterMenuModel.shared.take(folders, asked: asked) }
            watchedEpisodes = Set(details.schedule.flatMap(\.episodes).filter(\.isWatched).map(\.id))
            siteRating = details.siteRating
            myRating = Self.myRatings[details.postId]
            state = .loaded(details)
            AchievementTracker.shared.noteDetails(details)
            // A fresh look at a title waiting in "Скоро выйдет": maybe it has a date now, or came out.
            if ReleaseReminders.shared.contains(item.path) {
                ReleaseReminders.shared.update(details, path: item.path)
                UpcomingTracker.shared.remindersChanged()
            }

            if details.isSeries, let chosen {
                if let active = details.activeTranslatorId, !details.seasons.isEmpty {
                    seasonsByTranslator[active] = details.seasons
                }
                if chosen.id == details.activeTranslatorId, !details.seasons.isEmpty {
                    apply(details.seasons, postId: details.postId)
                } else {
                    await loadSeasons(details, chosen)
                }
            }
            // After the episodes, so the play button is not kept waiting on the site.
            if details.commentsCount > 0 { await loadMoreComments() }
            if details.isSeries, details.translators.count > 1 { await loadAllSeasons(details) }
        } catch where !error.isCancellation {
            state = .failed(error)
            AuthSession.shared.handle(error)
        } catch {}
    }

    func select(_ translator: Translator) async {
        guard let details, translator != self.translator else { return }
        self.translator = translator
        guard details.isSeries else { return }
        if let seasons = seasonsByTranslator[translator.id] {
            // Another dub's episodes may still be on their way; this one's are here.
            isLoadingEpisodes = false
            episodesError = nil
            apply(seasons, postId: details.postId)
        } else {
            await loadSeasons(details, translator)
        }
    }

    /// Another dub was picked in the player: «Продолжить» here goes on in it, as it would on the page
    /// opened anew.
    func dubChanged(_ note: Notification) async {
        guard let details, note.userInfo?["postId"] as? String == details.postId,
              let translator = details.translators.first(where: { $0.id == note.userInfo?["translatorId"] as? String }) else { return }
        await select(translator)
    }

    private func loadSeasons(_ details: MediaDetails, _ translator: Translator) async {
        isLoadingEpisodes = true
        episodesError = nil
        do {
            let seasons = try await RezkaClient.shared.seasons(postId: details.postId, translatorId: translator.id, favs: details.favs)
            seasonsByTranslator[translator.id] = seasons
            // Another dub was picked meanwhile: its own episodes, loading or shown, are what counts.
            guard translator == self.translator else { return }
            apply(seasons, postId: details.postId)
        } catch where !error.isCancellation {
            guard translator == self.translator else { return }
            episodesError = error
            AuthSession.shared.handle(error)
        } catch {}
        isLoadingEpisodes = false
    }

    private func apply(_ seasons: [Season], postId: String) {
        self.seasons = seasons
        // Another dub with the season on screen keeps it: the dub menu groups them by that season.
        if let selectedSeasonId, seasons.contains(where: { $0.id == selectedSeasonId }) { return }
        let lastSeason = WatchProgressStore.shared.last(postId: postId)?.seasonId
        selectedSeasonId = seasons.first { $0.id == lastSeason }?.id ?? seasons.first?.id
    }

    /// One dub at a time, so the menu hint never holds up the player's requests.
    /// A dub that fails stays unknown: it only loses its hint.
    private func loadAllSeasons(_ details: MediaDetails) async {
        for translator in details.translators where seasonsByTranslator[translator.id] == nil {
            guard !Task.isCancelled else { return }
            guard let seasons = try? await RezkaClient.shared.seasons(postId: details.postId, translatorId: translator.id, favs: details.favs)
            else { continue }
            seasonsByTranslator[translator.id] = seasons
        }
    }

    // MARK: Dub menu

    /// "сезоны 1–12, 15" once the dubs are known to differ; nil while they all look the same.
    func seasonsHint(for translator: Translator) -> String? {
        guard let seasons = seasonsByTranslator[translator.id],
              Set(seasonsByTranslator.values.map { $0.map(\.id) }).count > 1
        else { return nil }
        return Self.seasonsLabel(seasons)
    }

    /// The dubs with and without the season on screen, once every dub's seasons are in
    /// and some lack it; nil otherwise, for one flat list.
    var translatorsBySelectedSeason: (season: Season, with: [Translator], without: [Translator])? {
        guard let details, let season = selectedSeason,
              details.translators.allSatisfy({ seasonsByTranslator[$0.id] != nil })
        else { return nil }
        let has = { (translator: Translator) in
            self.seasonsByTranslator[translator.id]?.contains { $0.id == season.id } == true
        }
        let without = details.translators.filter { !has($0) }
        return without.isEmpty ? nil : (season, details.translators.filter(has), without)
    }

    /// Runs of numbers collapsed: "сезоны 1–12, 15", or "сезон 5" for one.
    private static func seasonsLabel(_ seasons: [Season]) -> String {
        let numbers = seasons.compactMap { Int($0.id) }.sorted()
        guard let first = numbers.first, numbers.count == seasons.count else { return String(localized: "сезонов: \(seasons.count)") }
        if numbers.count == 1 { return String(localized: "сезон \(first)") }
        var runs: [String] = []
        var (start, end) = (first, first)
        for number in numbers.dropFirst() {
            if number == end + 1 {
                end = number
                continue
            }
            runs.append(start == end ? "\(start)" : "\(start)–\(end)")
            (start, end) = (number, number)
        }
        runs.append(start == end ? "\(start)" : "\(start)–\(end)")
        return String(localized: "сезоны \(runs.joined(separator: ", "))")
    }

    // MARK: Comments

    func loadMoreComments() async {
        guard let details, !isLoadingComments, commentsPage == 0 || hasMoreComments else { return }
        isLoadingComments = true
        commentsError = nil
        let generation = commentsGeneration
        do {
            let page = try await RezkaClient.shared.comments(postId: details.postId, page: commentsPage + 1)
            guard generation == commentsGeneration else { return }
            // A thread can straddle pages; keep the first copy of a comment.
            let known = Set(comments.map(\.id))
            comments += page.items.filter { !known.contains($0.id) }
            hasMoreComments = page.hasMore
            commentsPage += 1
        } catch where !error.isCancellation {
            guard generation == commentsGeneration else { return }
            commentsError = error
            AuthSession.shared.handle(error)
        } catch {}
        if generation == commentsGeneration { isLoadingComments = false }
    }

    /// Sends a review of the title, or a reply. Returns whether the site took it, so the field can be
    /// cleared. Most reviews wait for the site's moderators; one published at once shows straight away.
    func sendComment(_ text: String, replyTo: Comment?) async -> Bool {
        guard let details else { return false }
        commentNotice = nil
        do {
            let result = try await RezkaClient.shared.sendComment(
                postId: details.postId,
                text: text,
                replyTo: replyTo?.id,
                form: details.commentForm
            )
            if result.isOnModeration {
                commentNotice = CommentNotice(
                    text: String(localized: "Отзыв отправлен. Он появится, когда его проверят модераторы сайта."),
                    isError: false,
                    place: nil
                )
            } else {
                commentNotice = CommentNotice(text: String(localized: "Отзыв опубликован."), isError: false, place: nil)
                await reloadComments()
            }
            return true
        } catch {
            failComment(error, place: replyTo.map { .reply($0.id) } ?? .new)
            return false
        }
    }

    /// The text of one of the account's own reviews, to change it; nil, with the reason under the
    /// field, when the site won't give it.
    func textForEditing(_ comment: Comment) async -> String? {
        guard comment.isOwn, let area = comment.editArea else { return nil }
        commentNotice = nil
        do {
            return try await RezkaClient.shared.commentTextForEditing(id: comment.id, area: area)
        } catch {
            failComment(error, place: .edit(comment.id))
            return nil
        }
    }

    /// Saves the new text of one of the account's own reviews, then loads the reviews again to show it.
    func saveComment(_ comment: Comment, text: String) async -> Bool {
        guard comment.isOwn, let area = comment.editArea else { return false }
        commentNotice = nil
        do {
            try await RezkaClient.shared.saveEditedComment(id: comment.id, text: text, area: area, hash: comment.deleteHash)
            commentNotice = CommentNotice(text: String(localized: "Изменения сохранены."), isError: false, place: nil)
            await reloadComments()
            return true
        } catch {
            failComment(error, place: .edit(comment.id))
            return false
        }
    }

    private func failComment(_ error: Error, place: CommentComposer.Mode) {
        guard !error.isCancellation else { return }
        AuthSession.shared.handle(error)
        commentNotice = CommentNotice(text: error.localizedDescription, isError: true, place: place == .new ? nil : place)
    }

    /// Deletes one of the account's own reviews, then loads the reviews again as the site has them now:
    /// whether its replies go with it is the site's to say.
    func deleteComment(_ comment: Comment) async {
        guard comment.isOwn, let hash = comment.deleteHash, !deletingComments.contains(comment.id) else { return }
        deletingComments.insert(comment.id)
        defer { deletingComments.remove(comment.id) }
        do {
            try await RezkaClient.shared.deleteComment(id: comment.id, hash: hash)
            await reloadComments()
        } catch {
            report(error)
        }
    }

    private func reloadComments() async {
        commentsGeneration += 1
        comments = []
        commentsPage = 0
        hasMoreComments = false
        commentsError = nil
        // A page of the old list may still be loading: this load doesn't wait for it.
        isLoadingComments = false
        await loadMoreComments()
    }

    /// Likes a comment or takes the like back, then shows the count the site returns.
    func toggleLike(_ comment: Comment) async {
        guard comment.canLike, !likingComments.contains(comment.id) else { return }
        likingComments.insert(comment.id)
        defer { likingComments.remove(comment.id) }
        do {
            let result = try await RezkaClient.shared.toggleCommentLike(id: comment.id)
            guard let index = comments.firstIndex(where: { $0.id == comment.id }) else { return }
            comments[index].likes = result.likes
            comments[index].isLiked = result.isLiked
        } catch {
            report(error)
        }
    }

    // MARK: Watched marks

    /// The schedule row for a player episode, matched by season and episode number.
    func scheduleEpisode(for episode: Episode) -> ScheduleEpisode? {
        details?.schedule.lazy.flatMap(\.episodes).first {
            $0.seasonNumber == episode.seasonId && $0.episodeNumber == episode.id
        }
    }

    func toggleWatched(_ episode: ScheduleEpisode) async {
        do {
            try await RezkaClient.shared.toggleEpisodeWatched(id: episode.id)
            if watchedEpisodes.contains(episode.id) {
                watchedEpisodes.remove(episode.id)
            } else {
                watchedEpisodes.insert(episode.id)
            }
        } catch {
            report(error)
        }
    }

    // MARK: Bookmarks

    func toggleBookmark(in folder: BookmarkFolder) async {
        guard let details else { return }
        do {
            if bookmarkedIn.contains(folder.id) {
                try await RezkaClient.shared.removeBookmark(postId: details.postId, folder: folder.id)
                bookmarkedIn.remove(folder.id)
            } else {
                try await RezkaClient.shared.addBookmark(postId: details.postId, folder: folder.id)
                bookmarkedIn.insert(folder.id)
            }
            NotificationCenter.default.post(name: .bookmarksChanged, object: nil)
        } catch {
            report(error)
        }
    }

    /// The title was bookmarked from a poster's menu on another page, over this one: without knowing it,
    /// a click on that folder here would take the title out instead.
    func bookmarkAdded(_ note: Notification) {
        guard let postId = note.userInfo?["postId"] as? String,
              let folder = note.userInfo?["folderId"] as? String else { return }
        if let details {
            if postId == details.postId { bookmarkedIn.insert(folder) }
        } else {
            addedWhileLoading[postId, default: []].insert(folder)
        }
    }

    /// Creates a folder and puts the title in it, like the site's "new folder" on a details page.
    func createBookmarkFolder(named name: String) async {
        guard let details, let name = name.nonEmpty else { return }
        let asked = PosterMenuModel.shared.stamp
        do {
            let folder = try await RezkaClient.shared.createBookmarkFolder(name: name)
            PosterMenuModel.shared.change(asked: asked) { $0 = [folder] + $0.filter { $0.id != folder.id } }
            NotificationCenter.default.post(name: .bookmarksChanged, object: nil)
            try await RezkaClient.shared.addBookmark(postId: details.postId, folder: folder.id)
            bookmarkedIn.insert(folder.id)
        } catch {
            report(error)
        }
    }

    // MARK: Trailer

    /// Opens the trailer in the browser. YouTube's embed, which the site uses, asks an app's own web
    /// view to sign in to prove it isn't a bot; the browser is where that sign-in already is.
    func openTrailer() async {
        guard let details, !isOpeningTrailer else { return }
        isOpeningTrailer = true
        defer { isOpeningTrailer = false }
        do {
            guard let player = try await RezkaClient.shared.trailerURL(postId: details.postId) else {
                actionError = String(localized: "У этого тайтла не нашлось трейлера.")
                return
            }
            NSWorkspace.shared.open(RezkaParser.watchPage(forPlayer: player))
        } catch {
            report(error)
        }
    }

    // MARK: Rating

    /// Votes for the title from 1 to 10. The site takes one vote per account and never changes it.
    func rate(_ value: Int) async {
        guard let details, !isRating else { return }
        isRating = true
        defer { isRating = false }
        do {
            siteRating = try await RezkaClient.shared.rate(postId: details.postId, value: value)
            myRating = value
            Self.myRatings[details.postId] = value
            AchievementTracker.shared.noteRated()
        } catch {
            report(error)
        }
    }

    /// Votes sent from this Mac by post id.
    private static var myRatings: [String: Int] {
        get { UserDefaults.standard.dictionary(forKey: "myRatings") as? [String: Int] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "myRatings") }
    }

    private func report(_ error: Error) {
        guard !error.isCancellation else { return }
        actionError = error.localizedDescription
        AuthSession.shared.handle(error)
    }

    // MARK: Playback

    /// The episode the main button should play: the next unfinished one after the last watched.
    func resumeEpisode(progress: WatchProgressStore) -> (episode: Episode, entry: WatchProgressStore.Entry?)? {
        guard let details else { return nil }
        let all = seasons.flatMap(\.episodes)
        guard let first = all.first else { return nil }
        guard let last = progress.last(postId: details.postId),
              let index = all.firstIndex(where: { $0.seasonId == last.seasonId && $0.id == last.episodeId })
        else { return (first, nil) }
        if last.isFinished, index + 1 < all.count {
            return (all[index + 1], nil)
        }
        return (all[index], last)
    }

    /// What the title is, for kid mode when the card did not say.
    var kind: MediaKind {
        item.kind == .unknown ? (details?.isSeries == true ? .series : .film) : item.kind
    }

    var isAllowed: Bool {
        details.map { ParentalControl.shared.allows($0, kind: kind) } ?? true
    }

    func play(episode: Episode? = nil, from position: Double? = nil, startingOver: Bool = false) {
        guard let details, let translator else { return }
        guard isAllowed else {
            actionError = String(localized: "Этот тайтл недоступен в детском режиме.")
            return
        }
        // The site gives no video for it here; the player would only say there is none for the dub.
        guard details.restriction == nil else {
            actionError = String(localized: "Это видео недоступно в вашем регионе.")
            return
        }
        PlayerPresenter.shared.present(PlaybackRequest(
            postId: details.postId,
            title: details.title,
            posterURL: details.posterURL ?? item.posterURL,
            favs: details.favs,
            translator: translator,
            seasons: seasons,
            seasonId: episode?.seasonId,
            episodeId: episode?.id,
            startPosition: position,
            startsOver: startingOver,
            genres: details.info("Жанр")?.components(separatedBy: ", "),
            kind: item.kind == .unknown ? (details.isSeries ? .series : .film) : item.kind,
            path: details.path,
            countries: details.countries,
            year: details.year,
            translators: details.translators
        ))
    }
}
