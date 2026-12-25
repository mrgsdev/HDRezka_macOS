import Foundation
import Observation

enum SidebarItem: Hashable {
    case home, search, roulette, collections, bookmarks, stats
    case section(CatalogSection)
}

/// The selected sidebar section, shared with the menu bar commands.
@MainActor
@Observable
final class Router {
    static let shared = Router()

    var selection: SidebarItem?
    /// The tour of the app: once after signing in, then from Help.
    var showsOnboarding = false
    /// «Что нового»: once after an update, then from Help.
    var news: WhatsNew?
    /// The sheet for ordering and hiding the sidebar's items.
    var showsSidebarEditor = false
    /// Bumped by ⌘F so the search field takes focus even when search is already open.
    private(set) var searchRequests = 0
    /// A title to open from outside, e.g. the widget; the library window pushes it onto Home and clears it.
    var pendingTitle: MediaItem?

    /// Home, unless it was hidden from the sidebar: then what the sidebar shows first.
    private init() {
        selection = SidebarLayout.shared.isHidden(.home) ? SidebarLayout.shared.visibleItems.first : .home
    }

    func focusSearch() {
        selection = .search
        searchRequests += 1
    }

    /// The library window shows Home with the title on top of it.
    func open(_ item: MediaItem) {
        pendingTitle = item
    }
}
