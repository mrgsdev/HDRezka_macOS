import Foundation

/// «Что нового»: what changed in a version, in the tour's own look. Opens by itself once after an update
/// and again from Help. A version that needs no word has no page, and nothing opens after it.
@MainActor
struct WhatsNew: Identifiable {
    let id = UUID()
    let pages: [OnboardingView.Page]

    /// Every page there is, for Help.
    static var all: WhatsNew { WhatsNew(pages: allPages) }

    /// The versions that came since the one last told about: several when some were passed over.
    /// Nil when there is nothing to tell.
    static var unseen: WhatsNew? {
        let pages = allPages.filter { Updater.isVersion($0.version ?? "0", newerThan: seenVersion) }
        return pages.isEmpty ? nil : WhatsNew(pages: pages)
    }

    /// Also at the end of the tour: to someone new to the app nothing in it is news.
    static func markSeen() {
        // The way 2.1 noted its page about subtitles; it is read there after going back to it.
        UserDefaults.standard.set(true, forKey: subtitlesKey)
        // After going back to an older version, what the newer one has told stays told.
        guard Updater.isVersion(Updater.currentVersion, newerThan: seenVersion) else { return }
        UserDefaults.standard.set(Updater.currentVersion, forKey: seenKey)
    }

    private static let seenKey = "whatsNewSeenVersion"
    private static let subtitlesKey = "subtitlesPageSeen"

    private static var seenVersion: String {
        UserDefaults.standard.string(forKey: seenKey)
            ?? (UserDefaults.standard.bool(forKey: subtitlesKey) ? "2.1" : "0")
    }

    /// Newest first.
    private static let allPages: [OnboardingView.Page] = [
        OnboardingView.Page(id: 102, version: "2.2", art: .symbol("play.rectangle.on.rectangle.fill"),
            title: String(localized: "Формат видео на выбор"),
            subtitle: String(localized: "MP4 или HLS, если видео плохо грузится."),
            features: [
                OnboardingView.Feature(symbol: "square.split.2x1", title: String(localized: "HLS загружается частями"),
                    text: String(localized: "Не одним большим файлом, как MP4. Картинка та же. Включается в Настройках, на вкладке «Плеер».")),
                OnboardingView.Feature(symbol: "arrow.uturn.backward", title: String(localized: "Сам вернётся к MP4"),
                    text: String(localized: "Если HLS не откроется или зависнет, видео продолжится в MP4 с того же места.")),
            ],
            fixes: [
                String(localized: "Если видео не запустилось, «Закрыть» закрывает и окно плеера. Раньше оно оставалось пустым."),
                String(localized: "Если сменить качество, пока видео загружается, оно продолжится с вашего места, а не начнётся сначала."),
            ],
            chips: ["MP4", "HLS", "1080p", String(localized: "Плеер")]),
        OnboardingView.subtitles,
    ]
}
