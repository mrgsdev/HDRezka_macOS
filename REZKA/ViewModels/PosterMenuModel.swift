import AppKit
import Observation
import SwiftUI

/// What the right-click menu on every poster does: "В закладки", "Напомнить о выходе" and
/// "Скопировать ссылку". Shared by all the lists, and outlives the menu: the site answers after it closed.
@MainActor
@Observable
final class PosterMenuModel {
    static let shared = PosterMenuModel()

    /// A line at the bottom of the window saying what was done.
    struct Notice: Identifiable, Equatable {
        let id = UUID()
        let text: String
        let systemImage: String
    }

    /// Where the folders stood when a list of them was asked for. A list asked for before a folder was
    /// changed here, or by the account before, comes too late and is dropped.
    struct Stamp: Equatable {
        fileprivate(set) var account = 0
        fileprivate var changes = 0
    }

    /// The account's bookmark folders; nil until they are known. Bookmarks and the titles' pages bring
    /// them too, so the menu follows what is changed there.
    private(set) var folders: [BookmarkFolder]?
    @ObservationIgnored private(set) var stamp = Stamp()
    private(set) var notice: Notice?
    /// Shown in a "Не получилось" alert.
    var error: String?
    /// The title that goes into the folder being named; nil closes the "Новая папка закладок" alert.
    var itemForNewFolder: MediaItem?

    @ObservationIgnored private var isLoadingFolders = false
    /// Titles on their way to a folder.
    @ObservationIgnored private var adding: Set<String> = []
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    private init() {}

    // MARK: Folders

    func loadFoldersIfNeeded() async {
        guard folders == nil, !isLoadingFolders, AuthSession.shared.isLoggedIn else { return }
        isLoadingFolders = true
        let asked = stamp
        // Signing out let go of this request; the next account may have one of its own by now.
        defer { if asked.account == stamp.account { isLoadingFolders = false } }
        do {
            let loaded = try await RezkaClient.shared.bookmarkFolders()
            // Another screen may have brought them meanwhile.
            if folders == nil { take(loaded, asked: asked) }
        } catch {
            // The menu asks again the next time it opens.
            if !error.isCancellation, asked.account == stamp.account { AuthSession.shared.handle(error) }
        }
    }

    /// Folders just loaded from the site; `asked` is the `stamp` from before the request.
    func take(_ folders: [BookmarkFolder], asked: Stamp) {
        guard asked == stamp, folders != self.folders else { return }
        self.folders = folders
    }

    /// A folder was made, renamed or deleted here. Unknown folders stay unknown: a list of only the new
    /// one would pass for all of them.
    func change(asked: Stamp, _ change: (inout [BookmarkFolder]) -> Void) {
        guard asked.account == stamp.account else { return }
        stamp.changes += 1
        guard var folders else { return }
        change(&folders)
        self.folders = folders
    }

    /// The next account has folders of its own, and nothing asked for by this one concerns it.
    func signedOut() {
        stamp.account += 1
        folders = nil
        isLoadingFolders = false
        adding = []
        itemForNewFolder = nil
        error = nil
        hideNotice()
    }

    // MARK: Bookmarks

    /// Puts the title in the folder. Lists don't say where a title already is, and the site's "add" takes
    /// it out of a folder it is in, so its page is looked at first.
    func add(_ item: MediaItem, to folder: BookmarkFolder) async {
        let asked = stamp
        let key = "\(asked.account)|\(item.path)|\(folder.id)"
        // A second click before the site answered would undo the first.
        guard adding.insert(key).inserted else { return }
        defer { adding.remove(key) }
        do {
            let details = try await details(of: item)
            guard let folders = details.bookmarkFolders else {
                throw RezkaError.site(String(localized: "Не удалось добавить в закладки."))
            }
            // Signed out meanwhile: the folder isn't the next account's.
            guard asked.account == stamp.account else { return }
            take(folders, asked: asked)
            // Deleted on the site or another device since the menu got its folders.
            guard folders.contains(where: { $0.id == folder.id }) else {
                throw RezkaError.site(String(localized: "Папки «\(folder.name)» больше нет."))
            }
            if details.bookmarkedIn.contains(folder.id) {
                show(String(localized: "Уже в «\(folder.name)»"), systemImage: "bookmark.fill")
                return
            }
            try await RezkaClient.shared.addBookmark(postId: details.postId, folder: folder.id)
            guard asked.account == stamp.account else { return }
            added(details.postId, to: folder)
        } catch {
            report(error, asked: asked)
        }
    }

    /// Creates a folder and puts the title in it. Nothing is in a new folder yet, so there is nothing to check.
    func add(_ item: MediaItem, toNewFolder name: String) async {
        guard let name = name.nonEmpty, let postId = RezkaParser.idFromPath(item.path) else { return }
        let asked = stamp
        do {
            let folder = try await RezkaClient.shared.createBookmarkFolder(name: name)
            guard asked.account == stamp.account else { return }
            change(asked: asked) { $0 = [folder] + $0.filter { $0.id != folder.id } }
            // It is there from now on, even if the title doesn't get in.
            NotificationCenter.default.post(name: .bookmarksChanged, object: nil)
            try await RezkaClient.shared.addBookmark(postId: postId, folder: folder.id)
            guard asked.account == stamp.account else { return }
            added(postId, to: folder)
        } catch {
            report(error, asked: asked)
        }
    }

    private func added(_ postId: String, to folder: BookmarkFolder) {
        NotificationCenter.default.post(name: .bookmarksChanged, object: nil, userInfo: ["postId": postId, "folderId": folder.id])
        show(String(localized: "Добавлено в «\(folder.name)»"), systemImage: "bookmark.fill")
    }

    // MARK: Reminders

    /// The same as the button on the title's page, which knows the release date and whether it is out already.
    func remind(_ item: MediaItem) async {
        let asked = stamp
        do {
            let details = try await details(of: item)
            guard asked.account == stamp.account else { return }
            let kind = item.kind == .unknown ? (details.isSeries ? .series : .film) : item.kind
            // Its page may be the first to tell the age: the widget wouldn't show it either.
            if !ParentalControl.shared.allows(details, kind: kind) {
                show(String(localized: "Недоступно в детском режиме"), systemImage: "lock.fill")
            } else if details.restriction != nil {
                show(String(localized: "Недоступно в вашем регионе"), systemImage: "globe")
            } else if details.upcomingStatus == nil {
                show(String(localized: "Уже вышло, можно смотреть"), systemImage: "play.fill")
            } else {
                ReleaseReminders.shared.add(details, item: item)
                show(String(localized: "Появится в виджете «Скоро выйдет»"), systemImage: "bell.fill")
            }
        } catch {
            report(error, asked: asked)
        }
    }

    func stopReminding(_ item: MediaItem) {
        ReleaseReminders.shared.remove(item.path)
        show(String(localized: "Больше не напоминаем"), systemImage: "bell.slash")
    }

    // MARK: Link

    /// The title's address on the mirror in use.
    func copyLink(_ item: MediaItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(RezkaClient.shared.url(item.path).absoluteString, forType: .string)
        show(String(localized: "Ссылка скопирована"), systemImage: "link")
    }

    // MARK: Results

    func hideNotice() {
        noticeTask?.cancel()
        notice = nil
    }

    private func show(_ text: String, systemImage: String) {
        noticeTask?.cancel()
        notice = Notice(text: text, systemImage: systemImage)
        AccessibilityNotification.Announcement(text).post()
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            notice = nil
        }
    }

    /// Nothing to tell, nor to sign out of, once the account that asked is gone.
    private func report(_ error: Error, asked: Stamp) {
        guard !error.isCancellation, asked.account == stamp.account else { return }
        // Still up from the title before, it would say this one went in.
        hideNotice()
        self.error = error.localizedDescription
        AuthSession.shared.handle(error)
    }

    private func details(of item: MediaItem) async throws -> MediaDetails {
        let details = try await RezkaClient.shared.details(path: item.path, fresh: true)
        AgeBook.remember(details, path: item.path)
        return details
    }
}
