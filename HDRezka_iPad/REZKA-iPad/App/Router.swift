import Foundation

/// The site's sections in the sidebar.
enum SidebarItem: Hashable {
    case home, search, collections, bookmarks, settings
    case section(CatalogSection)
}
