import AppKit
import SwiftUI

@main
struct RezkaApp: App {
    init() {
        DesignVersion.applyAccent()
        URLCache.shared = URLCache(memoryCapacity: 80 * 1024 * 1024, diskCapacity: 400 * 1024 * 1024)
        AppearancePreference.current.apply()
        PlayerIntro.prepare()
    }

    var body: some Scene {
        WindowGroup("REZKA", id: "main") {
            RootView()
                .environment(AuthSession.shared)
                .environment(WatchProgressStore.shared)
                .ecoStill()
                .frame(minWidth: 960, minHeight: 620)
        }
        .defaultSize(width: 1320, height: 860)
        .commands {
            AppCommands()
            PlayerCommands()
        }
        // The widget's links open a title here; with the window closed, they bring it back.
        .handlesExternalEvents(matching: [AppLink.scheme])

        WindowGroup("Плеер", id: PlayerStyle.custom.windowID, for: PlaybackRequest.self) { $request in
            if let request {
                PlayerView(request: request)
                    .environment(AuthSession.shared)
                    .ecoStill()
                    // Video looks best framed in dark, whatever the app's theme.
                    .preferredColorScheme(.dark)
            }
        }
        .defaultSize(width: 1280, height: 760)
        // The player draws its own title over the video; the window buttons float over it and fade
        // with the controls.
        .windowStyle(.hiddenTitleBar)
        // Otherwise macOS reopens the last player window at launch and it starts playing by itself.
        .restorationBehavior(.disabled)
        // A widget link must not open an empty player window.
        .handlesExternalEvents(matching: [])

        // The system player, for Settings → Плеер → «Системный»: with the title bar and toolbar that
        // the app's own controls draw without.
        WindowGroup("Плеер", id: PlayerStyle.system.windowID, for: PlaybackRequest.self) { $request in
            if let request {
                SystemPlayerView(request: request)
                    .environment(AuthSession.shared)
                    .ecoStill()
                    .preferredColorScheme(.dark)
            }
        }
        .defaultSize(width: 1280, height: 760)
        .restorationBehavior(.disabled)
        .handlesExternalEvents(matching: [])

        Window("Обновление REZKA", id: "update") {
            UpdateView()
                .ecoStill()
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .restorationBehavior(.disabled)
        // Keeps it out of the Window menu; it opens by itself or from "Проверить обновления…".
        .commandsRemoved()

        Window("Версии REZKA", id: "versions") {
            VersionsView()
                .ecoStill()
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .restorationBehavior(.disabled)
        // It opens from Settings.
        .commandsRemoved()

        Window("Горячие клавиши", id: "shortcuts") {
            ShortcutsView()
                .ecoStill()
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .restorationBehavior(.disabled)
        // It opens from the Help menu.
        .commandsRemoved()

        Window("Отказ от ответственности и лицензии", id: "legal") {
            LegalView()
                .ecoStill()
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .restorationBehavior(.disabled)
        // It opens from the Help menu.
        .commandsRemoved()

        Settings {
            SettingsView()
                .environment(AuthSession.shared)
                .ecoStill()
        }
    }
}

struct RootView: View {
    @Environment(AuthSession.self) private var auth
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if auth.isLoggedIn {
                MainView()
            } else {
                LoginView()
            }
        }
        .onAppear {
            // The player picked in Settings, read for every video: a change needs no relaunch.
            PlayerPresenter.open = { openWindow(id: PlayerStyle.current.windowID, value: $0) }
        }
        .task {
            AchievementTracker.shared.start()
            UpcomingTracker.shared.start()
            await offerUpdate()
        }
        .onChange(of: auth.isLoggedIn) { _, isLoggedIn in
            if isLoggedIn {
                UpcomingTracker.shared.refresh()
            } else {
                UpcomingTracker.shared.signedOut()
            }
        }
        .onOpenURL { url in
            guard let link = AppLink.parseTitle(url) else { return }
            Router.shared.open(MediaItem(path: link.path, title: link.title, subtitle: "", posterURL: nil, kind: .unknown, badge: nil))
            NSApp.activate()
        }
        // An open library window takes the widget's links instead of a new one opening.
        .handlesExternalEvents(preferring: [AppLink.scheme], allowing: [AppLink.scheme])
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            UpcomingTracker.shared.refreshIfDue()
            Task { await offerUpdate() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
            persist()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            persist()
        }
    }

    private func persist() {
        CookieVault.save()
        WatchProgressStore.shared.persist()
        WatchStats.shared.persist()
    }

    /// Looks for a new release at launch and then at most twice a day; the window opens only when there is one.
    private func offerUpdate() async {
        if await Updater.shared.checkInBackground() {
            openWindow(id: "update")
        }
    }
}

/// Opens the player window. Details screens call it through `DetailsModel.play`.
@MainActor
enum PlayerPresenter {
    static var open: ((PlaybackRequest) -> Void)?

    static func present(_ request: PlaybackRequest) {
        open?(request)
    }
}

struct AppCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("О программе REZKA") { AboutPanel.show() }
            Button("Проверить обновления…") { checkForUpdates() }
        }
        // No "New Window": a second library window would load everything twice and share the first
        // one's sidebar, and the player's would open empty. The group can't be left empty either:
        // SwiftUI then drops the whole File menu, and Close (⌘W) with it.
        CommandGroup(replacing: .newItem) {
            Button("Главное окно") { showMainWindow() }
                .keyboardShortcut("0")
        }
        // Instead of the system "REZKA Help", which only says there is none.
        CommandGroup(replacing: .help) {
            Button("Знакомство с REZKA") {
                showMainWindow()
                Router.shared.showsOnboarding = true
            }
            Button("Горячие клавиши") { openWindow(id: "shortcuts") }
                .keyboardShortcut("/")
            Button("Написать в Telegram…") { AuthorContact.open() }
            Divider()
            Button("Отказ от ответственности и лицензии") { openWindow(id: "legal") }
        }
        CommandMenu("Разделы") {
            Button("Главная") { Router.shared.selection = .home }
                .keyboardShortcut("1")
            Button("Поиск") { Router.shared.focusSearch() }
                .keyboardShortcut("f")
            Divider()
            ForEach(Array(CatalogSection.allCases.enumerated()), id: \.element) { index, section in
                let button = Button(section.title) { Router.shared.selection = .section(section) }
                // ⌘6–⌘9 are taken by the sections below, so the fifth goes without.
                if index < 4 {
                    button.keyboardShortcut(KeyEquivalent(Character(String(index + 2))))
                } else {
                    button
                }
            }
            Divider()
            Button("Подборки") { Router.shared.selection = .collections }
                .keyboardShortcut("6")
            Button("Закладки") { Router.shared.selection = .bookmarks }
                .keyboardShortcut("7")
            Button("Что посмотреть?") { Router.shared.selection = .roulette }
                .keyboardShortcut("8")
            Button("Итоги") { Router.shared.selection = .stats }
                .keyboardShortcut("9")
            Divider()
            Button("Настроить боковое меню…") {
                showMainWindow()
                Router.shared.showsSidebarEditor = true
            }
        }
    }
}

extension AppCommands {
    @MainActor
    private func checkForUpdates() {
        openWindow(id: "update")
        Task { await Updater.shared.checkNow() }
    }

    /// Brings the library window forward, or opens it again after it was closed.
    @MainActor
    private func showMainWindow() {
        let window = NSApp.windows.first {
            $0.identifier?.rawValue.hasPrefix("main") == true && ($0.isVisible || $0.isMiniaturized)
        }
        guard let window else {
            openWindow(id: "main")
            return
        }
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }
}

enum AboutPanel {
    @MainActor
    static func show() {
        let mirror = Mirror.current.host() ?? Mirror.current.absoluteString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: {
                let style = NSMutableParagraphStyle()
                style.alignment = .center
                return style
            }(),
        ]
        let credits = NSMutableAttributedString(
            string: String(localized: "Неофициальный клиент HDrezka для Mac\nЗеркало: \(mirror)\nРазработчик: github.com/mrgsdev") + "\n",
            attributes: attributes
        )
        // A line to click, to the author's Telegram.
        var link = attributes
        link[.link] = AuthorContact.telegram
        credits.append(NSAttributedString(string: String(localized: "Написать в Telegram"), attributes: link))
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "REZKA", .credits: credits])
        NSApp.activate()
    }
}
