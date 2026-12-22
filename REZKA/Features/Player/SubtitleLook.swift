import Foundation
import Observation
import SwiftUI

/// How the subtitles look over the video and how far they are moved in time: the same in both players
/// and in Settings → Плеер, and a change shows at once in the windows already open.
@MainActor
@Observable
final class SubtitleLook {
    static let shared = SubtitleLook()

    enum Size: String, CaseIterable, Identifiable {
        case small, normal, large, huge

        var id: String { rawValue }

        /// Against the size that goes with the window.
        var scale: CGFloat {
            switch self {
            case .small: 0.8
            case .normal: 1
            case .large: 1.3
            case .huge: 1.6
            }
        }

        var title: String {
            switch self {
            case .small: String(localized: "Мелкие")
            case .normal: String(localized: "Обычные")
            case .large: String(localized: "Крупные")
            case .huge: String(localized: "Очень крупные")
            }
        }
    }

    /// What is behind the letters, to read them over a bright picture.
    enum Backdrop: String, CaseIterable, Identifiable {
        case shadow, translucent, black

        var id: String { rawValue }

        var title: String {
            switch self {
            case .shadow: String(localized: "Без фона")
            case .translucent: String(localized: "Полупрозрачный")
            case .black: String(localized: "Чёрный")
            }
        }
    }

    /// Seconds one press moves the subtitles by.
    static let shiftStep = 0.25
    private static let maxShift = 300.0

    private static let sizeKey = "subtitleSize"
    private static let backdropKey = "subtitleBackdrop"
    private static let shiftsKey = "subtitleShifts"

    var size: Size {
        didSet { UserDefaults.standard.set(size.rawValue, forKey: Self.sizeKey) }
    }
    var backdrop: Backdrop {
        didSet { UserDefaults.standard.set(backdrop.rawValue, forKey: Self.backdropKey) }
    }
    /// Seconds later than the file says, below zero earlier; only those moved, by `PlayerController`'s key.
    private var shifts: [String: Double] {
        didSet { UserDefaults.standard.set(shifts, forKey: Self.shiftsKey) }
    }

    private init() {
        let defaults = UserDefaults.standard
        size = defaults.string(forKey: Self.sizeKey).flatMap(Size.init) ?? .normal
        backdrop = defaults.string(forKey: Self.backdropKey).flatMap(Backdrop.init) ?? .shadow
        shifts = defaults.dictionary(forKey: Self.shiftsKey) as? [String: Double] ?? [:]
    }

    func shift(for key: String) -> Double {
        shifts[key] ?? 0
    }

    func setShift(_ seconds: Double, for key: String) {
        let seconds = min(max(seconds, -Self.maxShift), Self.maxShift)
        shifts[key] = seconds == 0 ? nil : seconds
    }

    /// "0,25", without a sign.
    static func number(_ seconds: Double) -> String {
        abs(seconds).formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.locale))
    }

    /// «позже на 0,5 с», for the end of a line; nil when not moved.
    static func shiftText(_ seconds: Double) -> String? {
        if seconds == 0 { return nil }
        return seconds > 0 ? String(localized: "позже на \(number(seconds)) с") : String(localized: "раньше на \(number(seconds)) с")
    }

    /// The heading of the choices: «Сдвиг», or «Сдвиг: позже на 0,5 с».
    static func shiftTitle(_ seconds: Double) -> LocalizedStringKey {
        shiftText(seconds).map { "Сдвиг: \($0)" } ?? "Сдвиг"
    }
}

/// A line of subtitles as set in `SubtitleLook`.
struct SubtitleText: View {
    let text: String
    /// Of the usual size, in points.
    let fontSize: CGFloat

    /// Sized to the window: a line at 30 points in a window 1280 wide grows to 45 on a 1920 screen.
    static func fontSize(inWidth width: CGFloat) -> CGFloat {
        min(max(width / 42, 22), 52)
    }

    private let look = SubtitleLook.shared

    var body: some View {
        let line = Text(verbatim: text)
            .font(.system(size: fontSize * look.size.scale, weight: .semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
        switch look.backdrop {
        case .shadow:
            line
                .shadow(color: .black, radius: 2)
                .shadow(color: .black, radius: 6)
        case .translucent, .black:
            line
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(.black.opacity(look.backdrop == .black ? 1 : 0.6), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

/// The second language and «Размер», «Фон» and «Сдвиг» at the end of a menu of subtitles: in the menu
/// bar and in the system player's toolbar.
struct SubtitleLookMenus: View {
    let controller: PlayerController?
    /// Only the menu bar's items answer the keys, or each press would count twice.
    var hasShortcuts = false

    private let look = SubtitleLook.shared

    var body: some View {
        let second = controller.map { $0.secondSubtitleTracks(in: $0.menuSubtitleTracks) } ?? []
        Menu("Вторые субтитры, сверху") {
            Toggle("Выключены", isOn: Binding(
                get: { controller?.secondSubtitle == nil },
                set: { _ in controller?.selectSecondSubtitle(nil) }
            ))
            ForEach(second) { track in
                Toggle(track.title, isOn: Binding(
                    get: { controller?.secondSubtitle == track },
                    set: { _ in controller?.selectSecondSubtitle(track) }
                ))
            }
        }
        .disabled(second.isEmpty)
        Menu("Размер") {
            ForEach(SubtitleLook.Size.allCases) { size in
                Toggle(size.title, isOn: Binding(get: { look.size == size }, set: { _ in look.size = size }))
            }
        }
        Menu("Фон") {
            ForEach(SubtitleLook.Backdrop.allCases) { backdrop in
                Toggle(backdrop.title, isOn: Binding(get: { look.backdrop == backdrop }, set: { _ in look.backdrop = backdrop }))
            }
        }
        let shift = controller?.subtitleShift ?? 0
        let step = SubtitleLook.number(SubtitleLook.shiftStep)
        Menu(SubtitleLook.shiftTitle(shift)) {
            Toggle("Без сдвига", isOn: Binding(get: { shift == 0 }, set: { _ in controller?.resetSubtitleShift() }))
            Button("Раньше на \(step) с") { controller?.shiftSubtitles(by: -SubtitleLook.shiftStep) }
                .keyboardShortcut(hasShortcuts ? KeyboardShortcut(.leftArrow, modifiers: [.option, .command]) : nil)
            Button("Позже на \(step) с") { controller?.shiftSubtitles(by: SubtitleLook.shiftStep) }
                .keyboardShortcut(hasShortcuts ? KeyboardShortcut(.rightArrow, modifiers: [.option, .command]) : nil)
        }
        .disabled(controller?.canShiftSubtitles != true)
    }
}
