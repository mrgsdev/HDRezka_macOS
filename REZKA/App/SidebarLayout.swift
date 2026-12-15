import Observation
import SwiftUI

/// The sidebar's groups, in the order they are shown. Items move only within their own group.
enum SidebarGroup: CaseIterable, Identifiable {
    case main, catalog, mine

    var id: Self { self }

    /// The first group goes without a header, like in the sidebar itself.
    var title: String? {
        switch self {
        case .main: nil
        case .catalog: String(localized: "Каталог")
        case .mine: String(localized: "Моё")
        }
    }
}

extension SidebarItem {
    /// Every item in the order the app ships with.
    static let defaultOrder: [SidebarItem] =
        [.home, .search, .roulette] + CatalogSection.allCases.map { .section($0) } + [.collections, .bookmarks, .stats]

    var group: SidebarGroup {
        switch self {
        case .home, .search, .roulette: .main
        case .section: .catalog
        case .collections, .bookmarks, .stats: .mine
        }
    }

    var title: String {
        switch self {
        case .home: String(localized: "Главная")
        case .search: String(localized: "Поиск")
        case .roulette: String(localized: "Что посмотреть?")
        case let .section(section): section.title
        case .collections: String(localized: "Подборки")
        case .bookmarks: String(localized: "Закладки")
        case .stats: String(localized: "Итоги")
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .search: "magnifyingglass"
        case .roulette: "dice"
        case let .section(section): section.systemImage
        case .collections: "square.stack"
        case .bookmarks: "bookmark"
        case .stats: "chart.bar.xaxis"
        }
    }

    /// How the item is saved in the defaults: stable across versions, unlike the enum's own encoding.
    fileprivate var storageID: String {
        switch self {
        case .home: "home"
        case .search: "search"
        case .roulette: "roulette"
        case let .section(section): "section.\(section.rawValue)"
        case .collections: "collections"
        case .bookmarks: "bookmarks"
        case .stats: "stats"
        }
    }

    fileprivate init?(storageID: String) {
        guard let item = Self.defaultOrder.first(where: { $0.storageID == storageID }) else { return nil }
        self = item
    }
}

/// The order of the sidebar's items and which of them are hidden, as the user arranged them.
/// A hidden item leaves only the sidebar: the "Разделы" menu and its shortcuts still open it.
@MainActor
@Observable
final class SidebarLayout {
    static let shared = SidebarLayout()

    /// Every item, hidden ones included; each group's items keep their relative order here.
    private(set) var order: [SidebarItem]
    private(set) var hidden: Set<SidebarItem>

    private static let orderKey = "sidebarOrder"
    private static let hiddenKey = "sidebarHidden"

    private init() {
        let saved = (UserDefaults.standard.stringArray(forKey: Self.orderKey) ?? []).compactMap(SidebarItem.init(storageID:))
        var order: [SidebarItem] = []
        for item in saved where !order.contains(item) { order.append(item) }
        // An item from a newer version goes to the end of its group; the group is taken from the item.
        order += SidebarItem.defaultOrder.filter { !order.contains($0) }
        self.order = order
        let hidden = Set((UserDefaults.standard.stringArray(forKey: Self.hiddenKey) ?? []).compactMap(SidebarItem.init(storageID:)))
        // Saved by hand or broken: an empty sidebar would leave nothing to click, so all show again.
        self.hidden = order.allSatisfy(hidden.contains) ? [] : hidden
    }

    /// What the sidebar shows, top to bottom.
    var visibleItems: [SidebarItem] {
        SidebarGroup.allCases.flatMap { items(in: $0) }
    }

    func items(in group: SidebarGroup, includingHidden: Bool = false) -> [SidebarItem] {
        order.filter { $0.group == group && (includingHidden || !hidden.contains($0)) }
    }

    func isHidden(_ item: SidebarItem) -> Bool {
        hidden.contains(item)
    }

    /// The last item showing stays: an empty sidebar would leave nothing to click.
    func canHide(_ item: SidebarItem) -> Bool {
        hidden.contains(item) || visibleItems.count > 1
    }

    var isCustomized: Bool {
        !hidden.isEmpty || order != SidebarItem.defaultOrder
    }

    func setHidden(_ item: SidebarItem, _ isHidden: Bool) {
        if isHidden {
            guard canHide(item) else { return }
            hidden.insert(item)
        } else {
            hidden.remove(item)
        }
        save()
    }

    /// Moves items as `onMove` reports it. Without `includingHidden`, the offsets count only the
    /// items showing, and the hidden ones keep their places between them.
    func move(in group: SidebarGroup, from source: IndexSet, to destination: Int, includingHidden: Bool) {
        let all = items(in: group, includingHidden: true)
        var moved = items(in: group, includingHidden: includingHidden)
        moved.move(fromOffsets: source, toOffset: destination)

        var queue = moved[...]
        let arranged = all.map { item in
            includingHidden || !hidden.contains(item) ? queue.removeFirst() : item
        }
        var remaining = arranged[...]
        order = order.map { $0.group == group ? remaining.removeFirst() : $0 }
        save()
    }

    func reset() {
        order = SidebarItem.defaultOrder
        hidden = []
        UserDefaults.standard.removeObject(forKey: Self.orderKey)
        UserDefaults.standard.removeObject(forKey: Self.hiddenKey)
    }

    private func save() {
        UserDefaults.standard.set(order.map(\.storageID), forKey: Self.orderKey)
        UserDefaults.standard.set(hidden.map(\.storageID).sorted(), forKey: Self.hiddenKey)
    }
}
