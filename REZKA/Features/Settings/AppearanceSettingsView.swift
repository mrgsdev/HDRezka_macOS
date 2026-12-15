import SwiftUI

/// Settings → Оформление: the theme and the interface language.
struct AppearanceSettingsView: View {
    @State private var appearance = AppearancePreference.current
    @State private var language = AppLanguage.current

    /// The language the app runs in; another choice takes a relaunch.
    private static let launchLanguage = AppLanguage.current

    var body: some View {
        Form {
            Section {
                LabeledContent("Тема") {
                    HStack(spacing: 14) {
                        ForEach(AppearancePreference.allCases) { option in
                            ThemeOption(option: option, isSelected: appearance == option) {
                                appearance = option
                            }
                        }
                    }
                }
                .onChange(of: appearance) { _, value in AppearancePreference.current = value }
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
        }
        .formStyle(.grouped)
        // Room for the relaunch row too, so the window keeps its size when it shows.
        .frame(width: 560, height: 236)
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

/// A sketch of the library window: a sidebar with a rose row, and a shelf of posters.
private struct MiniWindow: View {
    let isDark: Bool

    var body: some View {
        let canvas = isDark ? Color(red: 0.07, green: 0.09, blue: 0.13) : Color(red: 0.95, green: 0.96, blue: 0.97)
        let sidebar = isDark ? Color(red: 0.13, green: 0.15, blue: 0.19) : Color(red: 0.89, green: 0.9, blue: 0.92)
        let line = isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.12)
        let posters: [Color] = isDark
            ? [Color(red: 0.36, green: 0.3, blue: 0.5), Color(red: 0.5, green: 0.32, blue: 0.3), Color(red: 0.26, green: 0.4, blue: 0.44)]
            : [Color(red: 0.62, green: 0.7, blue: 0.86), Color(red: 0.94, green: 0.72, blue: 0.62), Color(red: 0.66, green: 0.84, blue: 0.74)]
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(Brand.rose).frame(width: 18, height: 4)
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
                Capsule().fill(line).frame(width: 26, height: 3)
                HStack(spacing: 4) {
                    ForEach(posters.indices, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(posters[index])
                            .frame(width: 14, height: 21)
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
