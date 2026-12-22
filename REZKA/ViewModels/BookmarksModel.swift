import Foundation
import Observation

@MainActor
@Observable
final class BookmarksModel {
    private(set) var folders: [BookmarkFolder] = []
    var selectedFolderId: String?
    private(set) var isLoadingFolders = false
    private(set) var foldersError: Error?
    var actionError: String?
    /// Set when bookmarks changed elsewhere (a details page); the screen reloads when shown again.
    var isStale = false
    let loader = PagedLoader()
    /// Bumped with every look at the folders: one still on its way from before is dropped.
    private var foldersGeneration = 0
    /// The posters' menu offers the same folders, so it is told of what is loaded and changed here.
    private let menu = PosterMenuModel.shared

    var selectedFolder: BookmarkFolder? {
        folders.first { $0.id == selectedFolderId }
    }

    func loadFolders() async {
        foldersGeneration += 1
        let generation = foldersGeneration, asked = menu.stamp
        isLoadingFolders = true
        foldersError = nil
        do {
            let loaded = try await RezkaClient.shared.bookmarkFolders()
            guard generation == foldersGeneration else { return }
            folders = loaded
            menu.take(loaded, asked: asked)
            AchievementTracker.shared.noteBookmarks(total: folders.compactMap(\.count).reduce(0, +))
            if selectedFolder == nil { selectedFolderId = folders.first?.id }
        } catch where !error.isCancellation {
            guard generation == foldersGeneration else { return }
            foldersError = error
            AuthSession.shared.handle(error)
        } catch {}
        if generation == foldersGeneration { isLoadingFolders = false }
    }

    func showSelectedFolder(force: Bool = false) async {
        guard let folder = selectedFolderId else {
            loader.clear()
            return
        }
        guard force || loader.key != folder || loader.needsFirstPage else { return }
        loader.reset(key: folder) { page in
            try await RezkaClient.shared.bookmarks(folder: folder, page: page)
        }
        await loader.loadMore()
    }

    func reload() async {
        await loadFolders()
        await showSelectedFolder(force: true)
    }

    /// Bookmarks changed on another page.
    func changedElsewhere() {
        // Folders not asked for yet have nothing to reload; those on their way may come without the change.
        if !folders.isEmpty || isLoadingFolders { isStale = true }
    }

    /// Called while the screen is shown.
    func reloadIfStale() {
        guard isStale else { return }
        isStale = false
        Task { await reload() }
    }

    // MARK: Folders

    func createFolder(named name: String) async {
        guard let name = name.nonEmpty else { return }
        let asked = menu.stamp
        do {
            let folder = try await RezkaClient.shared.createBookmarkFolder(name: name)
            menu.change(asked: asked) { $0 = [folder] + $0.filter { $0.id != folder.id } }
            // Reload so the folder lands where the site sorts it.
            await loadFolders()
            if !folders.contains(where: { $0.id == folder.id }) { folders.insert(folder, at: 0) }
            selectedFolderId = folder.id
        } catch {
            report(error)
        }
    }

    func renameSelectedFolder(to name: String) async {
        guard let folder = selectedFolder, let name = name.nonEmpty, name != folder.name else { return }
        let asked = menu.stamp
        do {
            try await RezkaClient.shared.renameBookmarkFolder(id: folder.id, name: name)
            menu.change(asked: asked) { $0 = $0.map { $0.id == folder.id ? BookmarkFolder(id: $0.id, name: name, count: $0.count) : $0 } }
            update(folder.id) { BookmarkFolder(id: $0.id, name: name, count: $0.count) }
        } catch {
            report(error)
        }
    }

    func deleteSelectedFolder() async {
        guard let folder = selectedFolder else { return }
        let asked = menu.stamp
        do {
            try await RezkaClient.shared.deleteBookmarkFolder(id: folder.id)
            menu.change(asked: asked) { $0.removeAll { $0.id == folder.id } }
            folders.removeAll { $0.id == folder.id }
            selectedFolderId = folders.first?.id
        } catch {
            report(error)
        }
    }

    // MARK: Titles

    func remove(_ item: MediaItem) async {
        guard let folder = selectedFolder, let postId = RezkaParser.idFromPath(item.path) else { return }
        do {
            try await RezkaClient.shared.removeBookmark(postId: postId, folder: folder.id)
            loader.remove(id: item.id)
            update(folder.id) { BookmarkFolder(id: $0.id, name: $0.name, count: $0.count.map { max($0 - 1, 0) }) }
        } catch {
            report(error)
        }
    }

    func move(_ item: MediaItem, to target: BookmarkFolder) async {
        guard let folder = selectedFolder, let postId = RezkaParser.idFromPath(item.path) else { return }
        do {
            try await RezkaClient.shared.moveBookmark(postId: postId, from: folder.id, to: target.id)
            loader.remove(id: item.id)
            // Counts change on both sides; a title already in the target is not duplicated, so ask the site.
            await refreshCounts()
        } catch {
            report(error)
        }
    }

    /// Quietly: without an answer the old counts stay.
    private func refreshCounts() async {
        foldersGeneration += 1
        let generation = foldersGeneration, asked = menu.stamp
        let loaded = try? await RezkaClient.shared.bookmarkFolders()
        guard generation == foldersGeneration else { return }
        // A look at the folders this one took the place of.
        isLoadingFolders = false
        guard let loaded else { return }
        folders = loaded
        menu.take(loaded, asked: asked)
    }

    private func update(_ id: String, _ change: (BookmarkFolder) -> BookmarkFolder) {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { return }
        folders[index] = change(folders[index])
    }

    private func report(_ error: Error) {
        guard !error.isCancellation else { return }
        actionError = error.localizedDescription
        AuthSession.shared.handle(error)
    }
}
