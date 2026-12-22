import SwiftUI

/// The controls a keyboard can focus, to tell Space meant for a focused button from Space meant for
/// the video.
enum PlayerControl: Hashable {
    case playPause, back, forward, mute, volume, timeLeft, remaining, next, audio, settings, pictureInPicture, scale, fullScreen
    /// Any row of an open panel.
    case panelOption
}

// MARK: - Top

/// The title beside the window buttons, and the episode and dub under it.
struct PlayerTopBar: View {
    let controller: PlayerController
    let isFullScreen: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: controller.request.title)
                .font(.system(size: 15, weight: .semibold))
            Text(verbatim: controller.subtitleLine)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.65))
        }
        .lineLimit(1)
        .foregroundStyle(.white)
        .shadowUnlessEco(color: .black.opacity(0.4), radius: 4)
        // Past the window buttons, which full screen takes away.
        .padding(.leading, isFullScreen ? 28 : 84)
        .padding(.trailing, 28)
        .padding(.top, isFullScreen ? 22 : 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Bottom

/// The seek bar with the times at its ends, and under it the buttons: playback and sound on the left,
/// the time left in the middle, the next episode, the panels, AirPlay, picture in picture, the scale
/// and full screen on the right.
struct PlayerBottomBar: View {
    let session: PlayerSession
    let look: PlayerLook
    var focus: FocusState<PlayerControl?>.Binding
    /// The picture shows between black bars, or fills the window already.
    let showsScaleButton: Bool
    let onTogglePlay: () -> Void
    let onTogglePanel: (PlayerPanel) -> Void

    @AppStorage("playerShowsDuration") private var showsDuration = false

    private var controller: PlayerController { session.controller }
    private var chrome: PlayerChrome { session.chrome }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                Text(verbatim: shownPosition.playbackTime)
                    .frame(minWidth: 44, alignment: .trailing)
                    .accessibilityHidden(true)
                PlayerScrubber(controller: controller, chrome: chrome, look: look)
                remainingButton
            }
            .font(.system(size: 12, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white.opacity(0.85))

            HStack(spacing: 2) {
                leftButtons
                ViewThatFits(in: .horizontal) {
                    TimeLeftMenu(controller: controller, compact: false, focus: focus)
                    TimeLeftMenu(controller: controller, compact: true, focus: focus)
                    Color.clear.frame(width: 0, height: 0)
                }
                .padding(.leading, 8)
                Spacer(minLength: 8)
                rightButtons
            }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
        .environment(\.colorScheme, .dark)
    }

    private var shownPosition: Double {
        chrome.scrubFraction.map { $0 * controller.duration } ?? controller.position
    }

    /// «−31:22», or the length «44:03»; a click switches, and the choice is kept.
    private var remainingButton: some View {
        let left = max(controller.duration - shownPosition, 0)
        return Button {
            showsDuration.toggle()
        } label: {
            // Dashes until the length is known, rather than «−0:00».
            Text(verbatim: controller.duration <= 0 ? "–:––" : showsDuration ? controller.duration.playbackTime : "−" + left.playbackTime)
                .frame(minWidth: 50, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused(focus, equals: .remaining)
        .help((showsDuration ? "Длительность. Нажмите, чтобы видеть, сколько осталось" : "Осталось. Нажмите, чтобы видеть длительность") as LocalizedStringKey)
        .accessibilityLabel((showsDuration ? "Длительность" : "Осталось") as LocalizedStringKey)
        .accessibilityValue(Text(verbatim: showsDuration ? controller.duration.playbackTime : left.playbackTime))
    }

    private var leftButtons: some View {
        HStack(spacing: 2) {
            Button(action: onTogglePlay) {
                Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .contentTransition(look.isStill ? .identity : .symbolEffect(.replace))
            }
            .buttonStyle(PlayerIconButtonStyle(look: look))
            .focused(focus, equals: .playPause)
            .help((controller.isPlaying ? "Пауза (пробел)" : "Воспроизвести (пробел)") as LocalizedStringKey)
            .accessibilityLabel((controller.isPlaying ? "Пауза" : "Воспроизвести") as LocalizedStringKey)

            Button { controller.seek(by: -10) } label: {
                Image(systemName: "gobackward.10").font(.system(size: 18, weight: .semibold))
            }
            .buttonStyle(PlayerIconButtonStyle(look: look))
            .focused(focus, equals: .back)
            .help("Назад на 10 секунд (←)")
            .accessibilityLabel("Назад на 10 секунд")

            Button { controller.seek(by: 10) } label: {
                Image(systemName: "goforward.10").font(.system(size: 18, weight: .semibold))
            }
            .buttonStyle(PlayerIconButtonStyle(look: look))
            .focused(focus, equals: .forward)
            .help("Вперёд на 10 секунд (→)")
            .accessibilityLabel("Вперёд на 10 секунд")

            VolumeControl(controller: controller, look: look, focus: focus)
        }
    }

    private var rightButtons: some View {
        HStack(spacing: 2) {
            if let next = controller.nextEpisodeTitle {
                ViewThatFits(in: .horizontal) {
                    nextButton(title: next, compact: false)
                    nextButton(title: next, compact: true)
                }
                .padding(.trailing, 6)
            }
            if controller.translators.count > 1 || !controller.subtitleTracks.isEmpty {
                Button { onTogglePanel(.audio) } label: {
                    Image(systemName: controller.subtitle == nil && controller.secondSubtitle == nil ? "captions.bubble" : "captions.bubble.fill")
                        .font(.system(size: 17, weight: .semibold))
                }
                .buttonStyle(PlayerIconButtonStyle(look: look, isOn: [.audio, .subtitles, .secondSubtitles].contains(chrome.panel)))
                .focused(focus, equals: .audio)
                .help("Озвучка и субтитры")
                .accessibilityLabel("Озвучка и субтитры")
                .accessibilityValue(Text(verbatim: [controller.request.translator.name, controller.subtitle?.title, controller.secondSubtitle?.title].compactMap { $0 }.joined(separator: ", ")))
            }
            Button { onTogglePanel(.settings) } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .semibold))
                    .overlay(alignment: .topTrailing) {
                        if let badge = settingsBadge {
                            Text(verbatim: badge)
                                .font(.system(size: 8, weight: .heavy))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 3)
                                .padding(.vertical, 1)
                                .background(RoundedRectangle(cornerRadius: 3).fill(.white))
                                .fixedSize()
                                .offset(x: 9, y: -6)
                        }
                    }
            }
            .buttonStyle(PlayerIconButtonStyle(look: look, isOn: chrome.panel == .settings))
            .focused(focus, equals: .settings)
            .help("Качество и скорость")
            .accessibilityLabel("Качество и скорость")
            .accessibilityValue(Text(verbatim: [controller.quality?.label, PlayerController.speedLabel(controller.speed)].compactMap { $0 }.joined(separator: ", ")))

            AirPlayButton(player: controller.player, isActive: controller.isAirPlayActive, look: look)

            let pip = session.pictureInPicture
            Button { pip.toggle() } label: {
                Image(systemName: pip.isActive ? "pip.exit" : "pip.enter")
                    .font(.system(size: 17, weight: .semibold))
            }
            .buttonStyle(PlayerIconButtonStyle(look: look))
            .focused(focus, equals: .pictureInPicture)
            .disabled(!pip.isPossible && !pip.isActive)
            .help((pip.isActive ? "Вернуть видео в окно" : "Картинка в картинке") as LocalizedStringKey)
            .accessibilityLabel((pip.isActive ? "Вернуть видео в окно" : "Картинка в картинке") as LocalizedStringKey)

            if showsScaleButton {
                Button { session.toggleScale() } label: {
                    Image(systemName: session.fillsWindow ? "rectangle.arrowtriangle.2.inward" : "rectangle.arrowtriangle.2.outward")
                        .font(.system(size: 16, weight: .semibold))
                }
                .buttonStyle(PlayerIconButtonStyle(look: look))
                .focused(focus, equals: .scale)
                .help((session.fillsWindow ? "Изменить масштаб: показать кадр целиком (Z)" : "Изменить масштаб: убрать чёрные полосы (Z)") as LocalizedStringKey)
                .accessibilityLabel("Изменить масштаб")
                .accessibilityValue((session.fillsWindow ? "Без полос" : "Кадр целиком") as LocalizedStringKey)
            }

            Button { session.toggleFullScreen() } label: {
                Image(systemName: session.isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 15, weight: .semibold))
            }
            .buttonStyle(PlayerIconButtonStyle(look: look))
            .focused(focus, equals: .fullScreen)
            .help((session.isFullScreen ? "Выйти из полноэкранного режима (F)" : "Во весь экран (F)") as LocalizedStringKey)
            .accessibilityLabel((session.isFullScreen ? "Выйти из полноэкранного режима" : "Во весь экран") as LocalizedStringKey)
        }
    }

    private func nextButton(title: String, compact: Bool) -> some View {
        Button(action: controller.playNext) {
            if compact {
                Image(systemName: "forward.end.fill")
                    .font(.system(size: 15, weight: .semibold))
            } else {
                Label {
                    Text(verbatim: title)
                } icon: {
                    Image(systemName: "forward.end.fill")
                }
            }
        }
        .buttonStyle(compact ? AnyButtonStyle(PlayerIconButtonStyle(look: look)) : AnyButtonStyle(PlayerPillButtonStyle(look: look)))
        .focused(focus, equals: .next)
        .help("Следующая серия (⇧⌘N)")
        .accessibilityLabel(Text("Следующая серия: \(title)"))
    }

    /// The speed when it isn't the usual one, otherwise how sharp the picture is: «4K», «2K», «HD».
    private var settingsBadge: String? {
        if controller.speed != 1 { return controller.speed.formatted(.number.locale(AppLanguage.locale)) + "×" }
        guard let rank = controller.quality?.rank else { return nil }
        return rank >= 21600 ? "4K" : rank >= 14400 ? "2K" : rank >= 7200 ? "HD" : nil
    }
}

// MARK: - Sound

/// The speaker, which mutes, and a short slider for the volume.
private struct VolumeControl: View {
    let controller: PlayerController
    let look: PlayerLook
    var focus: FocusState<PlayerControl?>.Binding

    @State private var isHovered = false
    @State private var isDragging = false

    var body: some View {
        HStack(spacing: 2) {
            Button { controller.setMuted(!controller.isMuted) } label: {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 24, alignment: .leading)
            }
            .buttonStyle(PlayerIconButtonStyle(look: look))
            .focused(focus, equals: .mute)
            .help((controller.isMuted ? "Включить звук (M)" : "Выключить звук (M)") as LocalizedStringKey)
            .accessibilityLabel((controller.isMuted ? "Включить звук" : "Выключить звук") as LocalizedStringKey)

            GeometryReader { proxy in
                let width = proxy.size.width
                let level = CGFloat(controller.isMuted ? 0 : controller.volume)
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.25)).frame(height: 4)
                    Capsule().fill(.white).frame(width: max(width * level, 4), height: 4)
                    Circle()
                        .fill(.white)
                        .frame(width: 12, height: 12)
                        .offset(x: width * level - 6)
                        .opacity(isHovered || isDragging ? 1 : 0)
                }
                .frame(width: width, height: proxy.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDragging = true
                            controller.setVolume(Float(min(max(value.location.x / width, 0), 1)))
                        }
                        .onEnded { _ in isDragging = false }
                )
            }
            .frame(width: 70, height: 24)
            .onHover { isHovered = $0 }
            .accessibilityRepresentation {
                Slider(value: Binding(get: { Double(controller.volume) }, set: { controller.setVolume(Float($0)) }), in: 0...1) {
                    Text("Громкость")
                }
            }
            .focused(focus, equals: .volume)
            .help("Громкость (↑ ↓)")
        }
    }

    private var symbol: String {
        if controller.isMuted || controller.volume == 0 { return "speaker.slash.fill" }
        return controller.volume < 0.34 ? "speaker.wave.1.fill" : controller.volume < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }
}

// MARK: - Time left

/// What the time-left item shows; picked in its own menu and kept.
enum TimeLeftStyle: String, CaseIterable {
    case both, left, end
}

/// «25 мин · до 13:33 · ⤓ 43 %» beside the speed it depends on: at 2× an hour left takes half an hour.
/// The loaded share goes once all of the video is in. Its menu tells all of it in full and picks what
/// the label shows.
private struct TimeLeftMenu: View {
    let controller: PlayerController
    /// Only the minutes left, for a narrow window.
    let compact: Bool
    var focus: FocusState<PlayerControl?>.Binding

    @AppStorage("playerTimeLeftStyle") private var style = TimeLeftStyle.both
    /// The loaded share after the time, until all of the video is in.
    @AppStorage("playerShowsLoaded") private var showsLoaded = true
    /// The menu's values as they were when a menu opened; nil while none is open.
    @State private var frozen: Snapshot?

    /// What the item shows. Held still while its menu is open: the loaded share changes with every
    /// percent and the time every minute, and a menu whose items change under the pointer keeps its
    /// highlight where the old item was, off the row being pointed at.
    private struct Snapshot {
        let timeLeft: PlayerController.TimeLeft
        let speed: Float
        let loadedShare: String?
        let loadedLine: String?
    }

    private var live: Snapshot? {
        controller.timeLeft.map {
            Snapshot(timeLeft: $0, speed: controller.speed, loadedShare: controller.loadedShare, loadedLine: controller.loadedLine)
        }
    }

    var body: some View {
        // Frozen first: while a menu is open the live values are not even read, so nothing here redraws.
        if let shown = frozen ?? live {
            let timeLeft = shown.timeLeft
            Menu {
                Section {
                    Button(shown.speed == 1
                           ? String(localized: "Осталось \(timeLeft.leftText)")
                           : String(localized: "Осталось \(timeLeft.leftText) на скорости \(PlayerController.speedLabel(shown.speed))")) {}
                        .disabled(true)
                    Button(String(localized: "Закончится в \(timeLeft.endText)")) {}
                        .disabled(true)
                    if let loaded = shown.loadedLine {
                        Button(loaded) {}
                            .disabled(true)
                    }
                }
                Section("Показывать") {
                    styleButton(.both, String(localized: "Сколько осталось и время окончания"))
                    styleButton(.left, String(localized: "Только сколько осталось"))
                    styleButton(.end, String(localized: "Только время окончания"))
                }
                // A button with a checkmark, like the items above; a Toggle puts its check in another column.
                Section {
                    Button {
                        showsLoaded.toggle()
                    } label: {
                        if showsLoaded {
                            Label("Показывать процент загрузки", systemImage: "checkmark")
                        } else {
                            Text("Показывать процент загрузки")
                        }
                    }
                }
            } label: {
                Label {
                    title(shown)
                } icon: {
                    Image(systemName: "clock")
                }
                .labelStyle(PillLabelStyle())
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
                .fixedSize()
            }
            .menuStyle(.button)
            .buttonStyle(PlayerTextButtonStyle())
            .menuIndicator(.hidden)
            .fixedSize()
            .focused(focus, equals: .timeLeft)
            .help(help(shown))
            .accessibilityLabel("Сколько осталось")
            .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
                frozen = live
            }
            .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in
                frozen = nil
            }
        }
    }

    /// Typed, so both strings are looked up for translation rather than shown as written.
    private func help(_ shown: Snapshot) -> LocalizedStringKey {
        showsLoaded && shown.loadedShare != nil
            ? "Сколько осталось с учётом скорости и сколько видео загружено"
            : "Сколько осталось с учётом скорости"
    }

    /// The time as picked, then the loaded share after a download arrow while it is under 100 %.
    private func title(_ shown: Snapshot) -> Text {
        let time = Text(compact ? shown.timeLeft.leftText : Self.label(shown.timeLeft, style: style))
        guard !compact, showsLoaded, let share = shown.loadedShare else { return time }
        return Text("\(time) · \(Image(systemName: "arrow.down.circle")) \(share)")
    }

    private static func label(_ timeLeft: PlayerController.TimeLeft, style: TimeLeftStyle) -> String {
        switch style {
        case .both: String(localized: "\(timeLeft.leftText) · до \(timeLeft.endText)")
        case .left: String(localized: "осталось \(timeLeft.leftText)")
        // Not «до …»: that string is taken, as «up to …» in English.
        case .end: String(localized: "закончится в \(timeLeft.endText)")
        }
    }

    private func styleButton(_ value: TimeLeftStyle, _ title: String) -> some View {
        Button {
            style = value
        } label: {
            if value == style {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }
}

// MARK: - Button styles

/// A round button with an icon over the video: a faint disc under the pointer, a ring in the accent
/// when the keyboard is on it.
struct PlayerIconButtonStyle: ButtonStyle {
    let look: PlayerLook
    /// Its panel is open.
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        PlayerIconButtonBody(configuration: configuration, look: look, isOn: isOn)
    }
}

private struct PlayerIconButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let look: PlayerLook
    let isOn: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(width: 36, height: 36)
            .background(Circle().fill(.white.opacity(isOn ? 0.2 : isHovered && isEnabled ? 0.12 : 0)))
            .overlay(Circle().strokeBorder(look.accent, lineWidth: 2).opacity(isFocused ? 1 : 0))
            .contentShape(Circle())
            .opacity(isEnabled ? 1 : 0.35)
            .scaleEffect(configuration.isPressed ? 0.9 : isHovered && isEnabled && look.respondsToHover ? 1.06 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .animation(Motion.hover, value: isHovered)
            .onHover { isHovered = $0 }
            .focusEffectDisabled()
    }
}

/// A pill with an icon and a title, such as the next episode.
struct PlayerPillButtonStyle: ButtonStyle {
    let look: PlayerLook

    func makeBody(configuration: Configuration) -> some View {
        PlayerPillButtonBody(configuration: configuration, look: look)
    }
}

private struct PlayerPillButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let look: PlayerLook

    @Environment(\.isFocused) private var isFocused
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .labelStyle(PillLabelStyle())
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(Capsule().fill(.white.opacity(isHovered ? 0.22 : 0.14)))
            .overlay(Capsule().strokeBorder(isFocused ? look.accent : look.stroke, lineWidth: isFocused ? 2 : 1))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .animation(Motion.hover, value: isHovered)
            .onHover { isHovered = $0 }
            .focusEffectDisabled()
    }
}

/// A menu's label that reads as text: brighter under the pointer, ringed when the keyboard is on it.
private struct PlayerTextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PlayerTextButtonBody(configuration: configuration)
    }
}

private struct PlayerTextButtonBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isFocused) private var isFocused
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(Capsule().fill(.white.opacity(isHovered ? 0.12 : 0)))
            .overlay(Capsule().strokeBorder(.white.opacity(isFocused ? 0.8 : 0), lineWidth: 2))
            .contentShape(Capsule())
            .onHover { isHovered = $0 }
            .focusEffectDisabled()
    }
}

/// Either of two button styles, picked at run time.
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView

    init(_ style: some ButtonStyle) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View {
        make(configuration)
    }
}
