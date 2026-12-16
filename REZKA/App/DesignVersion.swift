import Foundation

/// The app's look from Settings → Оформление: the first design, with the teal accent of the Apple TV
/// app and system controls, or the second, «Кинозал». The accent of the sidebar and of system
/// controls is set once, as the app starts, so a change takes a relaunch, like the language.
enum DesignVersion: String, CaseIterable, Identifiable {
    case classic
    case cinema

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: String(localized: "Версия 1")
        case .cinema: String(localized: "Версия 2")
        }
    }

    var name: String {
        switch self {
        case .classic: String(localized: "Классика")
        case .cinema: String(localized: "Кинозал")
        }
    }

    /// What sets this design apart, point by point, shown under the choice in Settings.
    var highlights: [String] {
        switch self {
        case .classic:
            [
                String(localized: "Бирюзовый акцент и тёмно-синий фон, как в приложении для Apple TV"),
                String(localized: "Системные кнопки, переключатели и индикатор загрузки"),
                String(localized: "Постеры одного размера с меткой типа в углу, как на сайте"),
                String(localized: "Экраны и постеры появляются сразу, без анимаций"),
            ]
        case .cinema:
            [
                String(localized: "Розовый акцент из логотипа, глубокий тёмный или «бумажный» светлый фон"),
                String(localized: "Кнопки-пилюли, чипы и панели-карточки"),
                String(localized: "Постеры приподнимаются под курсором и ловят блик"),
                String(localized: "Полки и сетки появляются плавно и растягиваются на всё окно"),
                String(localized: "Заготовки вместо спиннера, карточка фильма на фоне цветов постера"),
            ]
        }
    }

    private static let key = "designVersion"

    /// The design chosen in Settings, maybe not yet applied.
    static var chosen: DesignVersion {
        get { UserDefaults.standard.string(forKey: key).flatMap(Self.init) ?? .cinema }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    /// The design this launch runs in: what was chosen when the app started.
    static let running = chosen

    static var isClassic: Bool { running == .classic }

    /// Points AppKit at the first design's accent before anything is drawn. The asset catalog's
    /// AccentColor is the second design's, and a SwiftUI tint doesn't reach the sidebar's selection.
    /// AppKit reads the name from Info.plist when it first needs the accent; should a later macOS
    /// read it sooner, the first design keeps the rose accent in the sidebar and system controls.
    static func applyAccent() {
        // Swift hands out a copy of the dictionary; the bundle's own object is reached through
        // Objective-C, where it is mutable.
        guard isClassic,
              let info = Bundle.main.perform(#selector(getter: Bundle.infoDictionary))?.takeUnretainedValue() as? NSMutableDictionary
        else { return }
        info["NSAccentColorName"] = "AccentColorClassic"
    }
}
