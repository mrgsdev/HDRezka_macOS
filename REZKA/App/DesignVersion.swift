import Foundation

/// The app's look from Settings → Оформление: the first design, with the teal accent of the Apple TV
/// app and system controls; the second, «Кинозал»; the third, «Эко», the first design's layout with
/// nothing moving, no blur or shadow and a graphite accent; or the fourth, «Минимум», text alone, with
/// no picture loaded at all, to spend the least battery of them.
/// The accent of the sidebar and of system controls is set once, as the app starts, so a change takes
/// a relaunch, like the language.
enum DesignVersion: String, CaseIterable, Identifiable {
    case classic
    case cinema
    case eco
    case text

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: String(localized: "Версия 1")
        case .cinema: String(localized: "Версия 2")
        case .eco: String(localized: "Версия 3")
        case .text: String(localized: "Версия 4")
        }
    }

    var name: String {
        switch self {
        case .classic: String(localized: "Классика")
        case .cinema: String(localized: "Кинозал")
        case .eco: String(localized: "Эко")
        case .text: String(localized: "Минимум")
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
        case .eco:
            [
                String(localized: "Ничего не движется: без анимаций, переходов, бликов и крутящихся индикаторов"),
                String(localized: "Без размытия, полупрозрачности и теней, которые нагружают видеокарту"),
                String(localized: "Постеры уменьшаются до размера на экране: меньше памяти и работы процессора"),
                String(localized: "Графитовый акцент и чёрный фон: в тёмной теме экран тратит меньше энергии"),
                String(localized: "Рулетка выбирает сразу, без барабана, а вход обходится без заставки"),
            ]
        case .text:
            [
                String(localized: "Только текст: ни одного постера, обложки или фото, ни одна картинка не загружается"),
                String(localized: "Списки вместо полок и сеток: название, год, страна и тип в одну строку"),
                String(localized: "Без подсказок при наведении на постер: меньше запросов к сайту"),
                String(localized: "Всё неподвижно, как в «Эко»: без анимаций, размытия и теней"),
                String(localized: "Монохромная палитра и чёрный фон в тёмной теме"),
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

    /// The first design's layout and system controls, which «Эко» and «Минимум» keep too.
    static var isClassicLayout: Bool { running != .cinema }

    /// «Эко» and «Минимум»: nothing that keeps the CPU or GPU busy for looks.
    static var isStill: Bool { running == .eco || running == .text }

    /// «Минимум»: text in place of every picture.
    static var isText: Bool { running == .text }

    /// Points AppKit at the first or third design's accent before anything is drawn. The asset
    /// catalog's AccentColor is the second design's, and a SwiftUI tint doesn't reach the sidebar's
    /// selection. AppKit reads the name from Info.plist when it first needs the accent; should a later
    /// macOS read it sooner, those designs keep the rose accent in the sidebar and system controls.
    static func applyAccent() {
        let name = switch running {
        case .classic: "AccentColorClassic"
        case .eco, .text: "AccentColorEco"
        case .cinema: nil as String?
        }
        // Swift hands out a copy of the dictionary; the bundle's own object is reached through
        // Objective-C, where it is mutable.
        guard let name,
              let info = Bundle.main.perform(#selector(getter: Bundle.infoDictionary))?.takeUnretainedValue() as? NSMutableDictionary
        else { return }
        info["NSAccentColorName"] = name
    }
}
