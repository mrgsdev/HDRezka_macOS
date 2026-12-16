import SwiftUI

// MARK: Buttons

/// The one main action of a screen, such as «Смотреть»: a rose pill lit from above that glows
/// a little brighter under the pointer and sinks when pressed.
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 38

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, height: height)
    }
}

private struct PrimaryButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let height: CGFloat

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .labelStyle(PillLabelStyle())
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 20)
            .frame(height: height)
            .background {
                Capsule()
                    .fill(Brand.roseGradient)
                    // A thin light along the top edge, like glass catching the room's light.
                    .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0)], startPoint: .top, endPoint: .center)))
                    .shadow(color: Brand.rose.opacity(isEnabled ? (isHovered ? 0.5 : 0.28) : 0), radius: isHovered ? 16 : 9, y: 5)
            }
            .contentShape(Capsule())
            .saturation(isEnabled ? 1 : 0.2)
            .opacity(isEnabled ? 1 : 0.55)
            .brightness(configuration.isPressed ? -0.06 : isHovered ? 0.04 : 0)
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .animation(Motion.hover, value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// Everything beside the main action: a pill of quiet glass that brightens under the pointer.
/// Menus take it too, with `.menuStyle(.button)`.
struct GlassButtonStyle: ButtonStyle {
    var height: CGFloat = 38
    var isProminent = false
    /// A small chevron after the title, for a button that opens a menu.
    var isMenu = false

    func makeBody(configuration: Configuration) -> some View {
        GlassButtonBody(configuration: configuration, height: height, isProminent: isProminent, isMenu: isMenu)
    }
}

private struct GlassButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let height: CGFloat
    let isProminent: Bool
    let isMenu: Bool

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            configuration.label
            if isMenu {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    // The menu button already says it opens a menu.
                    .accessibilityHidden(true)
            }
        }
            .font(.system(size: 13, weight: .medium))
            .labelStyle(PillLabelStyle())
            .foregroundStyle(isProminent ? AnyShapeStyle(Brand.rose) : AnyShapeStyle(.primary))
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(height: height)
            .background(isHovered && isEnabled ? Brand.hover : Brand.panel, in: Capsule())
            .overlay(Capsule().strokeBorder(Brand.stroke))
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed ? 0.965 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .animation(Motion.hover, value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// A round glass button with only an icon, such as a shelf's arrows.
struct CircleButtonStyle: ButtonStyle {
    var size: CGFloat = 40

    func makeBody(configuration: Configuration) -> some View {
        CircleButtonBody(configuration: configuration, size: size)
    }
}

private struct CircleButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let size: CGFloat

    @State private var isHovered = false

    var body: some View {
        configuration.label
            .font(.system(size: size * 0.38, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: size, height: size)
            .background(.regularMaterial, in: Circle())
            .overlay(Circle().strokeBorder(Brand.stroke))
            .shadow(color: .black.opacity(isHovered ? 0.3 : 0.18), radius: isHovered ? 12 : 8, y: 4)
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.92 : isHovered ? 1.06 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .animation(Motion.hover, value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// A choice among several, such as a bookmark folder: rose when chosen, glass otherwise.
struct ChipButtonStyle: ButtonStyle {
    let isSelected: Bool
    /// Less when the label starts with a round picture, such as a person's photo.
    var leadingPadding: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        ChipButtonBody(configuration: configuration, isSelected: isSelected, leadingPadding: leadingPadding)
    }
}

private struct ChipButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    let leadingPadding: CGFloat

    @State private var isHovered = false

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .lineLimit(1)
            .padding(.leading, leadingPadding)
            .padding(.trailing, 14)
            .frame(height: 32)
            .background {
                if isSelected {
                    Capsule().fill(Brand.roseGradient)
                } else {
                    Capsule().fill(isHovered ? Brand.hover : Brand.panel)
                }
            }
            .overlay(Capsule().strokeBorder(isSelected ? .clear : Brand.stroke))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .animation(Motion.hover, value: isHovered)
            .animation(Motion.hover, value: isSelected)
            .onHover { isHovered = $0 }
    }
}

/// Something said in place of a button, such as «В ожидании»: shaped like the buttons beside it,
/// but flat and quiet.
struct StatusPill: View {
    let title: Text
    let systemImage: String
    /// Secondary text, for a state that keeps the main action away.
    var isMuted = true

    init(_ title: LocalizedStringKey, systemImage: String, isMuted: Bool = true) {
        self.title = Text(title)
        self.systemImage = systemImage
        self.isMuted = isMuted
    }

    /// For words from the site, such as a dub's name.
    init(verbatim title: String, systemImage: String) {
        self.title = Text(verbatim: title)
        self.systemImage = systemImage
    }

    var body: some View {
        Label { title } icon: { Image(systemName: systemImage) }
            .labelStyle(PillLabelStyle())
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isMuted ? .secondary : .primary)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(height: 38)
            .background(Brand.panel, in: Capsule())
            .overlay(Capsule().strokeBorder(Brand.stroke, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
    }
}

/// One of a few choices, as chips: every option in view, the chosen one in rose. Wraps onto more
/// lines rather than scrolling out of reach, as a season list or the roulette's sections might.
struct ChoiceChips<ID: Hashable>: View {
    let options: [(id: ID, title: String)]
    @Binding var selection: ID

    var body: some View {
        FlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(options, id: \.id) { option in
                let isSelected = option.id == selection
                Button {
                    selection = option.id
                } label: {
                    Text(option.title)
                }
                .buttonStyle(ChipButtonStyle(isSelected: isSelected))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .animation(Motion.hover, value: selection)
    }
}

/// Icon and title of a pill, set a little closer than a plain label.
struct PillLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon
                .imageScale(.medium)
            configuration.title
        }
    }
}

// MARK: Surfaces

extension View {
    /// A card or grouped section: white paper with a soft shadow in the light theme, a layer of glass
    /// with a hairline in the dark one.
    func surface(cornerRadius: CGFloat = Radius.panel) -> some View {
        modifier(Surface(cornerRadius: cornerRadius))
    }
}

private struct Surface: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        if DesignVersion.isClassicLayout {
            // The first design's flat panel: 14 points round where a panel now has 16.
            content.background(Brand.panel, in: RoundedRectangle(cornerRadius: cornerRadius == Radius.panel ? 14 : cornerRadius))
        } else {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            content
                .background(Brand.surface, in: shape)
                .overlay(shape.strokeBorder(Brand.stroke))
                .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.06), radius: 10, y: 3)
        }
    }
}

extension View {
    /// A page's margins round a grid or a list: the page margin at the sides, a little less above
    /// and below; the first design had 28 all round.
    @ViewBuilder
    func pagePadding() -> some View {
        if DesignVersion.isClassicLayout {
            padding(28)
        } else {
            padding(.horizontal, Metrics.margin)
                .padding(.vertical, 24)
        }
    }
}

/// A section's title on a page: bold, a touch tighter than the system's, with room for things on its right.
struct SectionHeader<Accessory: View>: View {
    let title: Text
    let accessory: Accessory

    init(_ title: Text, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.accessory = accessory()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            title
                .font(.sectionTitle)
            accessory
        }
    }
}

extension SectionHeader where Accessory == EmptyView {
    init(_ title: LocalizedStringKey) {
        self.init(Text(title)) { EmptyView() }
    }

    init(verbatim title: String) {
        self.init(Text(verbatim: title)) { EmptyView() }
    }
}

extension Font {
    /// A page's own big title, such as a film's name.
    static let heroTitle = Font.system(size: 38, weight: .bold)
    /// Shelves and sections.
    static let sectionTitle = Font.system(size: 22, weight: .bold)
    /// Small caps over a title, such as «ФИЛЬМ · 2024».
    static let eyebrow = Font.system(size: 11, weight: .semibold)
}

/// A small rounded tag such as «18+» or «4K»: outlined, in the text's own color.
struct OutlineTag: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.secondary.opacity(0.6), lineWidth: 1))
    }
}
