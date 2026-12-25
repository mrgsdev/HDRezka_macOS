import SwiftUI

/// Sidebar with the site's sections and a navigation stack per section, like the tvOS tab sidebar.
struct MainView: View {
    @State private var router = Router.shared
    @State private var layout = SidebarLayout.shared
    // Kept here so switching sections does not reload these screens.
    @State private var home = HomeModel()
    @State private var collections = CollectionsModel()
    @State private var bookmarks = BookmarksModel()
    @State private var roulette = RouletteModel()
    @State private var paths: [SidebarItem: NavigationPath] = [:]
    @AppStorage("onboardingSeen") private var onboardingSeen = false

    var body: some View {
        @Bindable var router = router
        NavigationSplitView {
            List(selection: $router.selection) {
                ForEach(SidebarGroup.allCases) { group in
                    // A group with everything hidden goes, header and all.
                    if !layout.items(in: group).isEmpty {
                        if let title = group.title {
                            Section(title) { rows(in: group) }
                        } else {
                            Section { rows(in: group) }
                        }
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                Image("Logo")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
            }
            .safeAreaInset(edge: .bottom) {
                if DesignVersion.isClassicLayout {
                    SettingsLink {
                        Label("Настройки", systemImage: "gearshape")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                } else {
                    SettingsLink {
                        Label("Настройки", systemImage: "gearshape")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(SidebarFooterButtonStyle())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            let item = router.selection ?? .home
            ZStack {
                NavigationStack(path: path(for: item)) {
                    content(for: item)
                        .mediaDestinations()
                }
                // The whole detail column, even when a page's content is narrower, such as a list
                // kept to a readable width; otherwise the window shows through at the sides.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(item)
                // One section gives way to the next with a quick crossfade instead of a cut.
                .transition(.opacity)
            }
            // The first design cut straight to the next section.
            .animation(DesignVersion.isClassicLayout ? nil : .easeOut(duration: 0.18), value: item)
            .background(Brand.background)
            .posterMenuResults()
        }
        .task {
            // For the posters' menu, which can't change while it is open. In line behind the requests of
            // the page on screen, so it doesn't hold them up.
            try? await Task.sleep(for: .seconds(1))
            await PosterMenuModel.shared.loadFoldersIfNeeded()
        }
        // Heard here and not in Bookmarks, which isn't there to hear it while another section is shown.
        .onReceive(NotificationCenter.default.publisher(for: .bookmarksChanged)) { _ in
            bookmarks.changedElsewhere()
        }
        .sheet(isPresented: $router.showsOnboarding) { OnboardingView().ecoStill() }
        .sheet(item: $router.news) { OnboardingView(news: $0).ecoStill() }
        .sheet(isPresented: $router.showsSidebarEditor) { SidebarEditor().ecoStill() }
        .onAppear {
            if !onboardingSeen {
                router.news = nil
                router.showsOnboarding = true
            } else if router.news == nil, !router.showsOnboarding, !router.showsSidebarEditor {
                // One of those asked for from the menu bar opened this window: the news waits for the next time.
                router.news = WhatsNew.unseen
            }
            // Hidden in Settings while this window was closed; a title from the widget still opens on Home.
            if router.pendingTitle == nil, let item = router.selection, layout.isHidden(item) {
                router.selection = layout.visibleItems.first
            }
            openPendingTitle()
        }
        .onChange(of: router.pendingTitle) { openPendingTitle() }
        // The tour and the news, asked for from Help one over the other: the last one stays.
        .onChange(of: router.showsOnboarding) { if router.showsOnboarding { router.news = nil } }
        .onChange(of: router.news?.id) { if router.news != nil { router.showsOnboarding = false } }
        // The open section was just hidden: the sidebar's first item takes its place.
        .onChange(of: layout.hidden) { old, new in
            guard let item = router.selection, new.contains(item), !old.contains(item) else { return }
            router.selection = layout.visibleItems.first
        }
    }

    /// Shows a title asked for from outside (the widget) on top of Home. From another section, Home
    /// comes forward first and the title goes on after: the split view returns the stack of a section
    /// just picked to its root, and a title pushed in the same moment went with that.
    private func openPendingTitle() {
        guard let item = router.pendingTitle else { return }
        router.pendingTitle = nil
        guard router.selection == .home else {
            router.selection = .home
            DispatchQueue.main.async { push(item) }
            return
        }
        push(item)
    }

    private func push(_ item: MediaItem) {
        var path = paths[.home] ?? NavigationPath()
        path.append(item)
        paths[.home] = path
    }

    /// Dragging a row reorders its group; the hidden items keep their places between the others.
    private func rows(in group: SidebarGroup) -> some View {
        ForEach(layout.items(in: group), id: \.self) { row($0) }
            .onMove { layout.move(in: group, from: $0, to: $1, includingHidden: false) }
    }

    private func row(_ item: SidebarItem) -> some View {
        Label(item.title, systemImage: item.systemImage)
            .tag(item)
            .contextMenu {
                Button("Скрыть из бокового меню") { layout.setHidden(item, true) }
                    .disabled(!layout.canHide(item))
                Divider()
                Button("Настроить боковое меню…") { router.showsSidebarEditor = true }
            }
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
        case .roulette:
            RouletteView(model: roulette)
        case .collections:
            CollectionsView(model: collections)
        case .bookmarks:
            BookmarksView(model: bookmarks, isCovered: paths[.bookmarks]?.isEmpty == false)
        case .stats:
            StatsView()
        }
    }
}

/// «Настройки» at the foot of the sidebar: quiet until the pointer comes, then a row like the others.
private struct SidebarFooterButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SidebarFooterButton(configuration: configuration)
    }
}

private struct SidebarFooterButton: View {
    let configuration: ButtonStyleConfiguration
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .foregroundStyle(isHovered ? .primary : .secondary)
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(isHovered ? Brand.hover : .clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(Motion.fade, value: isHovered)
            .onHover { isHovered = $0 }
    }
}
