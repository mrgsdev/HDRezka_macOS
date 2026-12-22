import Foundation

/// Which player a title opens in, from Settings → Плеер: the app's own controls drawn in its design,
/// or the system's, as QuickTime has them. Both play through the same controller, so progress, the
/// dub, the Playback menu and Now Playing work alike. A change applies to the next video; a window
/// already open stays as it is.
enum PlayerStyle: String, Codable, CaseIterable, Identifiable {
    case custom
    case system

    var id: String { rawValue }

    private static let key = "playerStyle"

    static var current: PlayerStyle {
        get { UserDefaults.standard.string(forKey: key).flatMap(Self.init) ?? .custom }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    /// The scene the player window belongs to: the system player keeps the title bar and toolbar that
    /// the app's own controls draw without.
    var windowID: String {
        switch self {
        case .custom: "player"
        case .system: "player-system"
        }
    }

    var title: String {
        switch self {
        // The app's own player goes by its name in every language.
        case .custom: "REZKA Player"
        case .system: String(localized: "Системный")
        }
    }

    /// What sets this player apart, point by point, shown under the choice in Settings.
    var highlights: [String] {
        switch self {
        case .custom:
            [
                String(localized: "Кнопки, полоса перемотки и панели в стиле выбранного дизайна"),
                String(localized: "Озвучка, субтитры, качество и скорость в панелях над кнопками"),
                String(localized: "Подсказка со временем над полосой и все загруженные куски видео"),
                String(localized: "Кнопка «Изменить масштаб», а щелчок по видео ставит его на паузу"),
            ]
        case .system:
            [
                String(localized: "Плеер macOS, как в QuickTime: системная панель внизу окна"),
                String(localized: "Качество, скорость, озвучка, субтитры и время до конца в панели окна"),
                String(localized: "Картинка в картинке, AirPlay и громкость системными кнопками"),
            ]
        }
    }
}
