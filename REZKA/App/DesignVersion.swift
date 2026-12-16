import Foundation

/// The app's look: the first design, with the teal accent of the Apple TV app and system controls,
/// or the second, «Кинозал». The accent of the sidebar and of system controls is set once, as the
/// app starts, so a change takes a relaunch, like the language.
enum DesignVersion: String, CaseIterable, Identifiable {
    case classic
    case cinema

    var id: String { rawValue }

    private static let key = "designVersion"

    /// The design chosen, maybe not yet applied.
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
