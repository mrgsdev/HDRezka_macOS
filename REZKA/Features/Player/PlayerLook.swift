import SwiftUI

/// How the player's controls look in each design. The player is always dark, so these are the dark
/// values: «Кинозал» has its rose glowing on glass and springs; «Классика» the Apple TV app's teal on
/// flat navy; «Эко» and «Минимум» white on flat black, with no blur, shadow or motion.
struct PlayerLook {
    /// The played part of the seek bar and the checkmarks in the panels.
    let accent: Color
    /// The played part's fill: lit toward its head in «Кинозал», flat elsewhere.
    let fill: LinearGradient
    /// The played part and the knob glow over the picture.
    let glows: Bool
    /// The panels are frosted glass over the video rather than a flat fill.
    let usesMaterial: Bool
    let panelFill: Color
    let stroke: Color
    let radius: CGFloat
    let cornerStyle: RoundedCornerStyle
    /// Buttons and the seek bar grow a little under the pointer.
    let respondsToHover: Bool
    /// Nothing moves: no transitions, springs or pulses. The window root's `ecoStill()` stops the
    /// animations too; this also leaves out effects drawn frame by frame.
    let isStill: Bool

    static let current = PlayerLook(DesignVersion.running)

    init(_ design: DesignVersion) {
        switch design {
        case .cinema:
            accent = Brand.rose
            fill = LinearGradient(colors: [Brand.rose, Color(red: 1, green: 102 / 255, blue: 118 / 255)], startPoint: .leading, endPoint: .trailing)
            glows = true
            usesMaterial = true
            panelFill = .black.opacity(0.45)
            stroke = .white.opacity(0.1)
            radius = Radius.panel
            cornerStyle = .continuous
            respondsToHover = true
            isStill = false
        case .classic:
            accent = .accentColor
            fill = LinearGradient(colors: [.accentColor], startPoint: .leading, endPoint: .trailing)
            glows = false
            usesMaterial = false
            panelFill = Color(red: 8 / 255, green: 26 / 255, blue: 34 / 255).opacity(0.95)
            stroke = .clear
            radius = 14
            cornerStyle = .circular
            respondsToHover = true
            isStill = false
        case .eco, .text:
            accent = .white
            fill = LinearGradient(colors: [.white], startPoint: .leading, endPoint: .trailing)
            glows = false
            usesMaterial = false
            panelFill = Color(white: 0.06).opacity(0.95)
            stroke = .white.opacity(0.12)
            radius = 12
            cornerStyle = .circular
            respondsToHover = false
            isStill = true
        }
    }

    var panelShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: cornerStyle)
    }
}

extension View {
    /// A panel or bubble over the video: frosted and lifted in «Кинозал», flat elsewhere.
    @ViewBuilder
    func playerPanelBackground(_ look: PlayerLook, cornerRadius: CGFloat? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius ?? look.radius, style: look.cornerStyle)
        let panel = background {
            if look.usesMaterial {
                shape.fill(.ultraThinMaterial).overlay(shape.fill(look.panelFill))
            } else {
                shape.fill(look.panelFill)
            }
        }
        .overlay(shape.strokeBorder(look.stroke))
        if look.glows {
            panel.shadow(color: .black.opacity(0.45), radius: 24, y: 10)
        } else {
            panel
        }
    }
}
