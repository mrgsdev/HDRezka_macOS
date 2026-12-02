import SwiftUI

/// Sidebar with the site's sections and a navigation stack per section. In portrait the sidebar
/// slides in from the edge, in landscape it stays beside the content.
struct MainView: View {
    @State private var selection: SidebarItem? = .home
    // Kept here so switching sections does not reload these screens.
    @State private var home = HomeModel()
    @State private var collections = CollectionsModel()
    @State private var bookmarks = BookmarksModel()
    @State private var paths: [SidebarItem: NavigationPath] = [:]

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    row(.home, "Главная", "house")
                    row(.search, "Поиск", "magnifyingglass")
                }
                Section("Каталог") {
                    ForEach(CatalogSection.allCases) { section in
                        row(.section(section), section.title, section.systemImage)
                    }
                }
                Section("Моё") {
                    row(.collections, "Подборки", "square.stack")
                    row(.bookmarks, "Закладки", "bookmark")
                }
                Section {
                    row(.settings, "Настройки", "gearshape")
                }
            }
            .listStyle(.sidebar)
            .navigationTitle("REZKA")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // The wordmark in place of the title.
                ToolbarItem(placement: .principal) {
                    Image("Logo")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 22)
                        .accessibilityLabel("REZKA")
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 300)
        } detail: {
            let item = selection ?? .home
            NavigationStack(path: path(for: item)) {
                content(for: item)
                    .mediaDestinations()
            }
            .id(item)
        }
        .tint(Color.accentColor)
    }

    private func row(_ item: SidebarItem, _ title: String, _ icon: String) -> some View {
        Label(title, systemImage: icon).tag(item)
    }

    private func path(for item: SidebarItem) -> Binding<NavigationPath> {
        Binding(
            get: { paths[item] ?? NavigationPath() },
            set: { paths[item] = $0 }
        )
    }

    @ViewBuilder
    private func content(for item: SidebarItem) -> some View {
        switch item {
        case .home:
            HomeView(model: home)
        case .search:
            SearchView()
        case let .section(section):
            CatalogView(section: section)
        case .collections:
            CollectionsView(model: collections)
        case .bookmarks:
            BookmarksView(model: bookmarks)
        case .settings:
            SettingsView()
        }
    }
}
