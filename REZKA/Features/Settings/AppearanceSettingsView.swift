import Combine
import SwiftUI

/// Settings → Оформление: the theme, the interface language and the app's design.
struct AppearanceSettingsView: View {
    @State private var appearance = AppearancePreference.current
    @State private var language = AppLanguage.current
    @State private var design = DesignVersion.chosen
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// The language the app runs in; another choice takes a relaunch.
    private static let launchLanguage = AppLanguage.current

    var body: some View {
        Form {
            Section {
                if DesignVersion.isClassicLayout {
                    Picker("Тема", selection: $appearance) {
                        ForEach(AppearancePreference.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } else {
                    LabeledContent("Тема") {
                        HStack(spacing: 14) {
                            ForEach(AppearancePreference.allCases) { option in
                                ThemeOption(option: option, isSelected: appearance == option) {
                                    appearance = option
                                }
                            }
                        }
                    }
                }
                Picker("Язык", selection: $language) {
                    ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
                }
                .onChange(of: language) { _, value in AppLanguage.current = value }
                if language != Self.launchLanguage {
                    HStack {
                        Text("Язык сменится после перезапуска.")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Перезапустить") { try? AppRelaunch.relaunch() }
                    }
                }
            }
            .onChange(of: appearance) { _, value in AppearancePreference.current = value }

            Section("Дизайн") {
                HStack(spacing: 8) {
                    ForEach(DesignVersion.allCases) { version in
                        DesignOption(version: version, isSelected: design == version, isRunning: version == DesignVersion.running) {
                            design = version
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)

                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "\(design.title) · \(design.name)")
                        .font(.headline)
                    ForEach(design.highlights, id: \.self) { point in
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Text(verbatim: "•")
                            Text(point)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.easeOut(duration: 0.2), value: design)

                if isLowPower, !DesignVersion.isStill {
                    Label("Включён режим энергосбережения macOS. Версии 3 и 4 тратят меньше заряда.", systemImage: "leaf")
                        .foregroundStyle(.secondary)
                }

                HStack {
                    Text(design == DesignVersion.running ? "Этот дизайн сейчас используется." : "REZKA перезапустится в выбранном дизайне.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Применить") {
                        DesignVersion.chosen = design
                        try? AppRelaunch.relaunch()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(design == DesignVersion.running)
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        // Room for the language's relaunch row too, so the window keeps its size when it shows.
        .frame(width: 560, height: DesignVersion.isClassicLayout ? 620 : 660)
    }
}

/// A design as a sketch of the library window in it, with its number and name under it; the chosen
/// one ringed in the accent, the one running marked.
private struct DesignOption: View {
    let version: DesignVersion
    let isSelected: Bool
    let isRunning: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                MiniWindow(isDark: colorScheme == .dark, design: version)
                    .frame(width: 108, height: 61)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.black.opacity(0.12)))
                    .padding(3)
                    .overlay {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(isSelected ? Color.accentColor : isHovered ? Brand.stroke : .clear, lineWidth: 2.5)
                    }
                VStack(spacing: 1) {
                    HStack(spacing: 4) {
                        Text(version.title)
                            .fontWeight(.semibold)
                        if isRunning {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.accentColor)
                                .help("Сейчас используется")
                        }
                    }
                    Text(version.name)
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isSelected)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .accessibilityLabel(Text(verbatim: "\(version.title), \(version.name)"))
        .accessibilityValue(isRunning ? Text("Сейчас используется") : Text(verbatim: ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A theme as a little window in its colors, with its name under it; the chosen one ringed in rose.
private struct ThemeOption: View {
    let option: AppearancePreference
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                preview
                    .frame(width: 92, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.black.opacity(0.12)))
                    .padding(3)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isSelected ? Brand.rose : isHovered ? Brand.stroke : .clear, lineWidth: 2.5)
                    }
                Text(option.title)
                    .font(.callout.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(Motion.hover, value: isSelected)
        .animation(Motion.fade, value: isHovered)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Light, dark, or the two split corner to corner for following the system.
    @ViewBuilder
    private var preview: some View {
        switch option {
        case .light: MiniWindow(isDark: false)
        case .dark: MiniWindow(isDark: true)
        case .system:
            ZStack {
                MiniWindow(isDark: false)
                MiniWindow(isDark: true)
                    .mask {
                        GeometryReader { proxy in
                            Path { path in
                                path.move(to: CGPoint(x: proxy.size.width, y: 0))
                                path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height))
                                path.addLine(to: CGPoint(x: 0, y: proxy.size.height))
                                path.closeSubpath()
                            }
                        }
                    }
            }
        }
    }
}

/// A sketch of the library window in a design: a sidebar with the accent's row and a shelf of posters,
/// drawn in fixed colors so each design shows as it is, whichever runs now. It scales with its frame.
private struct MiniWindow: View {
    let isDark: Bool
    var design: DesignVersion = .cinema

    /// The first design's flat posters with a tab in the corner, which «Эко» keeps.
    private var isClassic: Bool { design != .cinema }
    /// «Минимум»'s lines of text in place of posters.
    private var isText: Bool { design == .text }

    private var accent: Color {
        switch design {
        case .classic: Color(red: 0.227, green: 0.573, blue: 0.651)
        case .eco, .text: isDark ? Color(red: 0.48, green: 0.48, blue: 0.51) : Color(red: 0.3, green: 0.3, blue: 0.33)
        case .cinema: isDark ? Color(red: 0.949, green: 0.271, blue: 0.416) : Color(red: 0.878, green: 0.208, blue: 0.353)
        }
    }

    private var canvas: Color {
        switch (design, isDark) {
        case (.classic, true): Color(red: 0.01, green: 0.07, blue: 0.1)
        case (.classic, false): Color(red: 0.93, green: 0.95, blue: 0.96)
        case (.eco, true), (.text, true): .black
        case (.eco, false), (.text, false): Color(red: 0.91, green: 0.91, blue: 0.92)
        case (.cinema, true): Color(red: 0.07, green: 0.09, blue: 0.13)
        case (.cinema, false): Color(red: 0.95, green: 0.96, blue: 0.97)
        }
    }

    private var sidebar: Color {
        switch (design, isDark) {
        case (.classic, true): Color(red: 0.08, green: 0.14, blue: 0.17)
        case (.classic, false): Color(red: 0.87, green: 0.9, blue: 0.92)
        case (.eco, true), (.text, true): Color(red: 0.1, green: 0.1, blue: 0.11)
        case (.eco, false), (.text, false): Color(red: 0.86, green: 0.86, blue: 0.87)
        case (.cinema, true): Color(red: 0.13, green: 0.15, blue: 0.19)
        case (.cinema, false): Color(red: 0.89, green: 0.9, blue: 0.92)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            // Drawn for 92 points wide, then scaled to the frame.
            let scale = proxy.size.width / 92
            sketch
                .frame(width: 92, height: proxy.size.height / scale)
                .scaleEffect(scale, anchor: .topLeading)
        }
    }

    private var sketch: some View {
        let line = isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.12)
        let posters: [Color] = design == .eco
            // Posters keep their colors in «Эко», only quieter here so the sketch reads as dim.
            ? (isDark
                ? [Color(red: 0.25, green: 0.22, blue: 0.32), Color(red: 0.33, green: 0.24, blue: 0.22), Color(red: 0.2, green: 0.28, blue: 0.3)]
                : [Color(red: 0.6, green: 0.64, blue: 0.72), Color(red: 0.78, green: 0.66, blue: 0.6), Color(red: 0.62, green: 0.72, blue: 0.66)])
            : isDark
            ? [Color(red: 0.36, green: 0.3, blue: 0.5), Color(red: 0.5, green: 0.32, blue: 0.3), Color(red: 0.26, green: 0.4, blue: 0.44)]
            : [Color(red: 0.62, green: 0.7, blue: 0.86), Color(red: 0.94, green: 0.72, blue: 0.62), Color(red: 0.66, green: 0.84, blue: 0.74)]
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(accent).frame(width: 18, height: 4)
                Capsule().fill(line).frame(width: 14, height: 3)
                Capsule().fill(line).frame(width: 16, height: 3)
                Capsule().fill(line).frame(width: 12, height: 3)
            }
            .padding(.top, 12)
            .padding(.horizontal, 5)
            .frame(width: 28, alignment: .topLeading)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(sidebar)
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(isClassic ? line : accent.opacity(0.85)).frame(width: 26, height: 3)
                if isText {
                    // Titles as lines, one to a row, with a hairline between them.
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach([34, 28, 38, 24, 30], id: \.self) { width in
                            HStack(spacing: 3) {
                                Capsule().fill(line.opacity(2.2)).frame(width: CGFloat(width), height: 2.5)
                                Capsule().fill(line).frame(width: 12, height: 2.5)
                            }
                            Rectangle().fill(line.opacity(0.5)).frame(width: 52, height: 0.5)
                        }
                    }
                } else {
                    HStack(spacing: 4) {
                        ForEach(posters.indices, id: \.self) { index in
                            RoundedRectangle(cornerRadius: isClassic ? 1.5 : 2.5, style: .continuous)
                                .fill(posters[index])
                                .frame(width: 14, height: 21)
                                .overlay(alignment: .topTrailing) {
                                    if isClassic {
                                        // The site's tab in the corner.
                                        UnevenRoundedRectangle(bottomLeadingRadius: 1)
                                            .fill(accent)
                                            .frame(width: 6, height: 2.5)
                                    } else {
                                        // The dark chip with its dot.
                                        Capsule()
                                            .fill(.black.opacity(0.55))
                                            .frame(width: 6, height: 2.5)
                                            .padding(1)
                                    }
                                }
                                .shadow(color: .black.opacity(isClassic ? 0 : 0.25), radius: 1, y: 0.5)
                        }
                    }
                }
            }
            .padding(.top, 12)
            .padding(.leading, 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(canvas)
        }
    }
}
