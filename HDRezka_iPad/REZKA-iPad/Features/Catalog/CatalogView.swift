import SwiftUI

struct CatalogView: View {
    enum Sort: Hashable {
        case filter(CatalogFilter)
        /// The site's best-rated list, optionally for one year.
        case best

        var title: String {
            switch self {
            case let .filter(filter): filter.title
            case .best: String(localized: "Лучшие")
            }
        }
    }

    let section: CatalogSection

    /// A genre or studio from the site's menu; nil shows the whole section.
    @State private var genre: Listing?
    @State private var sort: Sort = .filter(.last)
    /// nil is "за всё время".
    @State private var bestYear: Int?
    @State private var loader = PagedLoader()

    private static let years = Array((1896...Calendar.current.component(.year, from: Date()) + 1).reversed())

    private var menu: SectionMenu? { SiteMenu.shared.menus[section] }

    /// Studios are collections on the site, so they have no best-of list.
    private var isStudio: Bool {
        genre.map { menu?.studios.contains($0) == true } ?? false
    }

    private var sorts: [Sort] {
        CatalogFilter.allCases.map(Sort.filter) + (isStudio ? [] : [.best])
    }

    private var key: String {
        "\(genre?.path ?? section.rawValue)|\(sort)|\(bestYear ?? 0)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                filters
                MediaGrid(items: loader.items) { await loader.loadMore() }
                PagedFooter(loader: loader, emptyText: "Здесь пока ничего нет. Попробуйте другую сортировку")
            }
            .padding(Metrics.margin)
        }
        .screenBackground()
        .navigationTitle(genre?.title ?? section.title)
        .task { await SiteMenu.shared.loadIfNeeded() }
        .onChange(of: genre) {
            if isStudio, sort == .best { sort = .filter(.last) }
        }
        .task(id: key) {
            guard loader.key != key || (loader.items.isEmpty && loader.error == nil) else { return }
            let section = section, genre = genre, sort = sort, year = bestYear
            loader.reset(key: key) { page in
                switch sort {
                case let .filter(filter):
                    try await RezkaClient.shared.listing(genre?.path ?? "\(section.rawValue)/", filter: filter, page: page)
                case .best:
                    try await RezkaClient.shared.listing(section.bestPath(genre: genre, year: year), page: page)
                }
            }
            await loader.loadMore()
        }
    }

    /// Genre or studio, sort and, for "Лучшие", the year: the site's own choices above its lists.
    private var filters: some View {
        FlowLayout(spacing: 10, lineSpacing: 10) {
            if let menu {
                genreMenu(menu)
            }
            FilterMenu(title: sort.title, systemImage: "arrow.up.arrow.down") {
                ForEach(sorts, id: \.self) { option in
                    Button {
                        sort = option
                    } label: {
                        ChoiceLabel(title: option.title, isOn: option == sort)
                    }
                }
            }
            if sort == .best {
                FilterMenu(title: bestYear.map { String($0) } ?? String(localized: "За всё время"), systemImage: "calendar") {
                    Button {
                        bestYear = nil
                    } label: {
                        ChoiceLabel(title: String(localized: "За всё время"), isOn: bestYear == nil)
                    }
                    ForEach(Self.years, id: \.self) { year in
                        Button {
                            bestYear = year
                        } label: {
                            ChoiceLabel(title: String(year), isOn: bestYear == year)
                        }
                    }
                }
            }
        }
    }

    private func genreMenu(_ menu: SectionMenu) -> some View {
        FilterMenu(title: genre?.title ?? String(localized: "Все жанры"), systemImage: "line.3.horizontal.decrease.circle") {
            Button {
                genre = nil
            } label: {
                ChoiceLabel(title: String(localized: "Все жанры"), isOn: genre == nil)
            }
            Section("Жанры") {
                ForEach(menu.genres) { item in
                    Button {
                        genre = item
                    } label: {
                        ChoiceLabel(title: item.title, isOn: genre == item)
                    }
                }
            }
            if !menu.studios.isEmpty {
                Section("Студии") {
                    ForEach(menu.studios) { item in
                        Button {
                            genre = item
                        } label: {
                            ChoiceLabel(title: item.title, isOn: genre == item)
                        }
                    }
                }
            }
        }
    }
}

/// Any list from the site by path: a collection from the collections tab or a details page, or announcements.
struct ListingView: View {
    let listing: Listing

    @State private var filter: CatalogFilter = .last
    @State private var loader = PagedLoader()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if listing.isSortable {
                    FilterMenu(title: filter.title, systemImage: "arrow.up.arrow.down") {
                        ForEach(CatalogFilter.allCases) { option in
                            Button {
                                filter = option
                            } label: {
                                ChoiceLabel(title: option.title, isOn: option == filter)
                            }
                        }
                    }
                }
                MediaGrid(items: loader.items) { await loader.loadMore() }
                PagedFooter(loader: loader, emptyText: listing.isSortable ? "Здесь пока ничего нет. Попробуйте другую сортировку" : "Здесь пока ничего нет")
            }
            .padding(Metrics.margin)
        }
        .screenBackground()
        .navigationTitle(listing.title)
        .task(id: filter) {
            let key = filter.rawValue
            guard loader.key != key || (loader.items.isEmpty && loader.error == nil) else { return }
            let listing = listing, filter = filter
            loader.reset(key: key) { page in
                try await RezkaClient.shared.listing(listing.path, filter: listing.isSortable ? filter : nil, page: page)
            }
            await loader.loadMore()
        }
    }
}
