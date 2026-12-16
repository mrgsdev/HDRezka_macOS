import AppKit
import SwiftUI

/// The REZKA look: posters on a deep ink canvas in the dark theme and on soft paper in the light one,
/// one rose accent taken from the pink wordmark, and quiet glass for everything that is not a poster.
/// In the first design (`DesignVersion.classic`) the canvas is the Apple TV app's navy, or its cool
/// light gray, and the accent is teal. In «Эко» and «Минимум» the canvas is black, or a dimmed light
/// gray, every fill is flat and the accent is graphite: dark pixels cost the display less, and flat
/// colors spare the GPU. Every color here follows the window's appearance.
enum Brand {
    private static let isClassic = DesignVersion.running == .classic
    private static let isStill = DesignVersion.isStill

    static let navy = Color(red: 2 / 255, green: 18 / 255, blue: 25 / 255)
    static let pink = Color(red: 1, green: 221 / 255, blue: 221 / 255)

    // MARK: Accent

    /// The wordmark's pink, deepened until white text reads on it; the asset catalog's AccentColor
    /// carries the same two values for system controls.
    /// In the first design, its teal accent, which the asset catalog's AccentColorClassic holds.
    /// In «Эко» and «Минимум», its graphite, from AccentColorEco.
    static let rose = isClassic || isStill ? Color.accentColor : adaptive(light: rgb(224, 53, 90), dark: rgb(242, 69, 106))
    /// The play button's fill: the rose warming toward coral at the top, as if lit from above.
    static let roseGradient = LinearGradient(
        colors: [isClassic || isStill ? rose : adaptive(light: rgb(240, 84, 102), dark: rgb(255, 102, 118)), rose],
        startPoint: .top,
        endPoint: .bottom
    )

    // MARK: Surfaces

    /// Chips, table rows and small fills: a tint of the canvas, never a color of its own.
    static let panel = isClassic || isStill
        ? adaptive(light: NSColor(white: 0, alpha: 0.05), dark: NSColor(white: 1, alpha: 0.06))
        : adaptive(light: NSColor(white: 0, alpha: 0.045), dark: NSColor(white: 1, alpha: 0.07))
    /// Cards and grouped sections: white paper in the light theme, a lifted layer of glass in the dark.
    static let surface = isClassic || isStill ? panel : adaptive(light: NSColor(white: 1, alpha: 0.92), dark: NSColor(white: 1, alpha: 0.055))
    /// A row or chip under the mouse pointer.
    static let hover = isClassic || isStill
        ? adaptive(light: NSColor(white: 0, alpha: 0.04), dark: NSColor(white: 1, alpha: 0.06))
        : adaptive(light: NSColor(white: 0, alpha: 0.06), dark: NSColor(white: 1, alpha: 0.1))
    /// Hairlines round posters, cards and chips.
    static let stroke = isClassic || isStill
        ? adaptive(light: NSColor(white: 0, alpha: 0.08), dark: NSColor(white: 1, alpha: 0.08))
        : adaptive(light: NSColor(white: 0, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.09))
    /// Ratings and stars: the system yellow on dark, a deeper gold that stays readable on light.
    static let gold = adaptive(light: rgb(196, 134, 0), dark: .systemYellow)

    // MARK: Canvas

    /// The window's plain background, under a details page's blurred poster.
    static let canvas = isStill ? adaptive(light: rgb(232, 232, 234), dark: .black)
        : isClassic ? adaptive(light: rgb(236, 241, 244), dark: rgb(2, 18, 25))
        : adaptive(light: rgb(239, 242, 246), dark: rgb(8, 11, 16))

    /// Behind every page: a little lighter at the top, like a screen in a dark hall.
    /// In «Эко» and «Минимум», the canvas alone, flat.
    static let background = LinearGradient(
        colors: [isStill ? canvas : isClassic ? adaptive(light: rgb(245, 248, 250), dark: rgb(10, 32, 42)) : adaptive(light: rgb(249, 250, 252), dark: rgb(19, 26, 36)), canvas],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Where a poster or a cover is still loading or missing; flat in «Эко» and «Минимум».
    static let placeholder = isStill
        ? LinearGradient(colors: [adaptive(light: NSColor(white: 0.85, alpha: 1), dark: NSColor(white: 0.11, alpha: 1))], startPoint: .top, endPoint: .bottom)
        : LinearGradient(
            colors: [adaptive(light: NSColor(white: 0.9, alpha: 1), dark: NSColor(white: isClassic ? 0.2 : 0.16, alpha: 1)),
                     adaptive(light: NSColor(white: isClassic ? 0.82 : 0.84, alpha: 1), dark: NSColor(white: isClassic ? 0.11 : 0.1, alpha: 1))],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

    static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    static func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> NSColor {
        NSColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: 1)
    }
}

/// The page grid: one margin for every screen, one gap between posters, one rhythm between sections.
enum Metrics {
    /// Left and right of every page's content.
    static let margin: CGFloat = 32
    /// Between shelves, and between the sections of a page.
    static let sectionSpacing: CGFloat = 40
    static let posterWidth: CGFloat = 172
    static let posterGap: CGFloat = 22
    /// Between rows of a poster grid: the gap plus room for the titles' second line.
    static let gridRowSpacing: CGFloat = 32
    /// The longest line of running text, such as a description or a review.
    static let readableWidth: CGFloat = 780
}

enum Radius {
    /// Chips inside cards, progress tracks.
    static let small: CGFloat = 8
    /// Posters and covers.
    static let card: CGFloat = 12
    /// Panels, tables, tiles.
    static let panel: CGFloat = 16
    /// The big poster on a details page.
    static let hero: CGFloat = 18
}

/// One family of springs for the whole app, so things move alike wherever they are.
enum Motion {
    /// A card or a button answering the pointer.
    static let hover = Animation.spring(response: 0.32, dampingFraction: 0.72)
    /// A button pressed down and let go.
    static let press = Animation.spring(response: 0.2, dampingFraction: 0.7)
    /// Things arriving on screen: shelves, a page's header, a result.
    static let reveal = Animation.spring(response: 0.6, dampingFraction: 0.86)
    /// Plain crossfades.
    static let fade = Animation.easeOut(duration: 0.25)

    /// The delay before the `index`th of several things arriving, so they come in one after another
    /// but the last of a long list doesn't wait long.
    static func stagger(_ index: Int, step: Double = 0.04, cap: Int = 10) -> Double {
        Double(min(index, cap)) * step
    }
}

extension MediaKind {
    /// A hue per kind for the dot in a poster's label, so a shelf of mixed kinds reads at a glance.
    var tint: Color {
        switch self {
        case .film: Color(red: 1, green: 0.42, blue: 0.45)
        case .series: Color(red: 0.36, green: 0.64, blue: 1)
        case .cartoon: Color(red: 1, green: 0.72, blue: 0.2)
        case .anime: Color(red: 0.72, green: 0.52, blue: 1)
        case .show: Color(red: 0.26, green: 0.8, blue: 0.56)
        case .unknown: .gray
        }
    }
}
