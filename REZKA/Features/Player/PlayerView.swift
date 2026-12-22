import AVKit
import SwiftUI

/// The player window: the video in its own layer, and over it the player's own controls, drawn in the
/// app's design: the title at the top, the seek bar and the buttons at the bottom, panels for the dub,
/// subtitles, quality and speed. Subtitles are drawn over the video too.
struct PlayerView: View {
    @State private var session: PlayerSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focusedControl: PlayerControl?
    /// The big symbol that flashes in the middle as the video pauses or plays on.
    @State private var pulse: Pulse?
    /// The last click on the video paused or played it: a double click puts that back before going
    /// full screen.
    @State private var clickToggledPlayback = false
    /// «Плеер обновился», with the first video after the update for those who knew the old player.
    @State private var showsIntro = false
    @Environment(\.openSettings) private var openSettings

    private let look = PlayerLook.current

    private struct Pulse: Equatable {
        let id = UUID()
        let symbol: String
    }

    init(request: PlaybackRequest) {
        _session = State(initialValue: PlayerSession(request: request))
    }

    private var controller: PlayerController { session.controller }
    private var chrome: PlayerChrome { session.chrome }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                PlayerSurface(
                    session: session,
                    controlsVisible: chrome.isVisible,
                    fillsWindow: session.fillsWindow,
                    onKey: handle,
                    onClick: clickVideo,
                    onDoubleClick: doubleClickVideo
                )

                // While a frozen picture loads again: the still the viewer saw, over the reload's jumps.
                if let still = controller.recoveryStill {
                    Image(decorative: still, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: session.fillsWindow ? .fill : .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                        .background(.black)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }

                if session.pictureInPicture.isActive {
                    PlayingElsewhereNote(symbol: "pip", title: "Видео в режиме «Картинка в картинке»", look: look) {
                        Button { session.pictureInPicture.toggle() } label: {
                            Label("Вернуть в окно", systemImage: "pip.exit")
                        }
                        .buttonStyle(PlayerPillButtonStyle(look: look))
                    }
                    .transition(.opacity)
                } else if controller.isAirPlayActive {
                    // The picture goes to the TV and the window has none of it.
                    PlayingElsewhereNote(symbol: "airplayvideo", title: "Видео показывается через AirPlay", look: look) {
                        EmptyView()
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }

                // Under the subtitles, which would lose their white to them.
                if chrome.isVisible {
                    shades.transition(.opacity)
                }

                subtitles(in: proxy.size)

                if controller.isLoading || controller.isBuffering || controller.isRecovering {
                    LoadingBadge(kind: controller.isLoading ? .starting : controller.isRecovering ? .recovering : .buffering)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }

                if let pulse {
                    PulseSymbol(symbol: pulse.symbol, animates: !look.isStill && !reduceMotion)
                        .id(pulse.id)
                        .allowsHitTesting(false)
                }

                if let jump = controller.seekHint {
                    SeekHint(seconds: jump, look: look)
                        .frame(maxWidth: .infinity, alignment: jump < 0 ? .leading : .trailing)
                        .padding(.horizontal, proxy.size.width * 0.1)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }

                controls(in: proxy.size)

                if showsIntro {
                    PlayerIntroNote(look: look) {
                        showsIntro = false
                        controller.setPlaying(false)
                        SettingsTab.select(.player)
                        openSettings()
                    } onClose: {
                        showsIntro = false
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    // Below the title over the picture.
                    .padding(.top, 60)
                    .padding(.horizontal, 24)
                    .transition(.opacity)
                }

                if controller.showsRecoveryNote {
                    RecoveryNote { controller.dismissRecoveryNote() }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        // Below the title over the picture.
                        .padding(.top, 64)
                        .transition(.opacity)
                }

                if let notice = controller.notice {
                    Text(verbatim: notice)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .playerPanelBackground(look, cornerRadius: 18)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, 64)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                        .accessibilityAddTraits(.isStaticText)
                }
            }
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.2), value: controller.seekHint == nil)
        .animation(.easeOut(duration: 0.2), value: controller.isLoading || controller.isBuffering || controller.isRecovering)
        .animation(.easeOut(duration: 0.2), value: controller.showsRecoveryNote)
        .animation(.easeOut(duration: 0.2), value: controller.notice)
        .animation(.easeOut(duration: 0.2), value: session.pictureInPicture.isActive)
        .animation(.easeOut(duration: 0.2), value: controller.isAirPlayActive)
        .animation(.easeOut(duration: 0.2), value: showsIntro)
        .animation(chrome.isVisible ? .easeOut(duration: 0.18) : .easeInOut(duration: 0.45), value: chrome.isVisible)
        .background(.black)
        .frame(minWidth: 640, minHeight: 360)
        .navigationTitle(controller.request.title)
        .focusedSceneValue(\.playerSession, session)
        .onChange(of: controller.isPlaying) { _, _ in chrome.poke() }
        .onChange(of: SubtitleList(tracks: controller.subtitleTracks, isLooking: controller.isLookingForSubtitles), initial: true) { _, list in
            chrome.show(list)
        }
        .onChange(of: focusedControl) { _, control in chrome.hasKeyboardFocus = control != nil }
        .onAppear {
            controller.onClose = { dismiss() }
            // A window brought back with the app, for a title kid mode now hides.
            guard ParentalControl.shared.allows(controller.request) else { return dismiss() }
            controller.start()
            chrome.poke()
            if PlayerIntro.isPending {
                PlayerIntro.markDone()
                showsIntro = true
                AccessibilityNotification.Announcement(String(localized: "Плеер обновился")).post()
            }
        }
        .onDisappear {
            chrome.stop()
            session.pictureInPicture.stop()
            controller.finish()
        }
        .alert("Не удалось воспроизвести", isPresented: Binding(
            get: { controller.errorMessage != nil },
            set: { if !$0 { controller.errorMessage = nil } }
        )) {
            Button("Закрыть", role: .cancel) { dismiss() }
        } message: {
            Text(controller.errorMessage ?? "")
        }
    }

    // MARK: Controls

    /// The dark shades at the top and bottom that keep the controls readable over a bright picture.
    private var shades: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 120)
            Spacer(minLength: 0)
            LinearGradient(colors: [.clear, .black.opacity(0.5), .black.opacity(0.82)], startPoint: .top, endPoint: .bottom)
                .frame(height: 210)
        }
        .allowsHitTesting(false)
    }

    /// The title, the bottom bar and the open panel. All of it goes together with the shades after
    /// three seconds without the mouse moving.
    @ViewBuilder
    private func controls(in size: CGSize) -> some View {
        if chrome.isVisible {
            ZStack {
                PlayerTopBar(controller: controller, isFullScreen: session.isFullScreen)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)

                PlayerBottomBar(
                    session: session,
                    look: look,
                    focus: $focusedControl,
                    showsScaleButton: session.fillsWindow || hasBars(in: size),
                    onTogglePlay: { togglePlay(pulsing: false) },
                    onTogglePanel: togglePanel
                )
                // Clicks between the buttons stay with the bar instead of pausing the video.
                .background(Color.black.opacity(0.001).onTapGesture {})
                .onHover { chrome.isPointerOverBar = $0 }
                .frame(maxHeight: .infinity, alignment: .bottom)

                if let panel = chrome.panel {
                    PlayerPanelView(panel: panel, controller: controller, chrome: chrome, look: look, focus: $focusedControl)
                        .onHover { chrome.isPointerOverPanel = $0 }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(.trailing, 18)
                        .padding(.top, 64)
                        .padding(.bottom, 92)
                        .transition(panelTransition)
                }
            }
            .transition(.opacity)
        }
    }

    private var panelTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .opacity.combined(with: .scale(scale: 0.96, anchor: .bottomTrailing)).combined(with: .offset(y: 8))
    }

    /// Over the bottom bar while it shows, lower while it is hidden.
    private func subtitles(in size: CGSize) -> some View {
        Group {
            // While their look is being picked, a sample stands in where no line is coming: paused between
            // two, or with subtitles off. Playing, it would hide when a line starts from whoever is
            // moving them in time.
            let isPickingLook = chrome.panel == .subtitles
            let needsSample = isPickingLook && (controller.subtitle == nil || !controller.isPlaying)
            if let text = controller.subtitleText ?? (needsSample ? String(localized: "Так выглядят субтитры") : nil) {
                SubtitleText(text: text, fontSize: SubtitleText.fontSize(inWidth: size.width))
                    .padding(.horizontal, 80)
                    // Over the panel, which would cover half of the line.
                    .padding(.bottom, isPickingLook ? min(272, size.height * 0.75) : chrome.isVisible ? 120 : 44)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .allowsHitTesting(false)
            }
            if let text = controller.secondSubtitleText {
                SubtitleText(text: text, fontSize: SubtitleText.fontSize(inWidth: size.width))
                    .padding(.horizontal, 80)
                    // Under the title while it shows, and under a notice that comes below it.
                    .padding(.top, controller.notice != nil ? 112 : chrome.isVisible ? 60 : 28)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
            }
        }
    }

    /// The picture's shape differs from the window's, so it shows between black bars: at the top and
    /// bottom for a wide film in a taller window, at the sides for a narrow one.
    private func hasBars(in size: CGSize) -> Bool {
        let video = controller.videoSize
        guard video.width > 0, video.height > 0, size.width > 0, size.height > 0 else { return false }
        return abs((size.width / size.height) / (video.width / video.height) - 1) > 0.02
    }

    // MARK: Actions

    private func togglePlay(pulsing: Bool) {
        let willPlay = !controller.isPlaying
        controller.togglePlayPause()
        if pulsing { pulse = Pulse(symbol: willPlay ? "play.fill" : "pause.fill") }
    }

    private func togglePanel(_ panel: PlayerPanel) {
        if chrome.panel == panel {
            chrome.panel = nil
        } else {
            chrome.open(panel, for: controller, fromKeyboard: NSApp.currentEvent?.type == .keyDown)
        }
    }

    /// A click on the picture closes an open panel, or else pauses or plays, as web players do.
    private func clickVideo() {
        clickToggledPlayback = false
        if chrome.panel != nil {
            chrome.panel = nil
            return
        }
        guard controller.duration > 0 else { return }
        togglePlay(pulsing: true)
        clickToggledPlayback = true
    }

    /// A double click fills the screen, or leaves it; the first click of the two is taken back.
    private func doubleClickVideo() {
        if clickToggledPlayback {
            controller.togglePlayPause()
            pulse = nil
            clickToggledPlayback = false
        }
        session.toggleFullScreen()
    }

    /// The window's keys. An open panel takes the arrows, Return, Space and Esc; a control focused
    /// from the keyboard keeps Space and Return for itself. Returns whether the key was used.
    private func handle(_ key: PlayerKey) -> Bool {
        if focusedControl != nil, key == .space || key == .enter { return false }
        if let panel = chrome.panel, chrome.handlePanelKey(key, columns: panel.columns(for: controller, chrome: chrome)) {
            return true
        }
        switch key {
        case .space:
            guard focusedControl == nil else { return false }
            togglePlay(pulsing: true)
        case .playPause:
            togglePlay(pulsing: true)
        case .enter:
            return false
        case .left, .back:
            controller.seek(by: -10)
        case .right, .forward:
            controller.seek(by: 10)
        case .up:
            controller.changeVolume(by: 0.1)
        case .down:
            controller.changeVolume(by: -0.1)
        case .mute:
            controller.setMuted(!controller.isMuted)
        case .fullScreen:
            session.toggleFullScreen()
        case .scale:
            session.toggleScale()
        case .escape:
            guard session.isFullScreen else { return false }
            session.toggleFullScreen()
        }
        return true
    }
}

/// The symbol that flashes in the middle as the video pauses or plays on: it swells and fades. Still in
/// «Эко» and «Минимум» and with less motion: it shows for a moment and goes.
private struct PulseSymbol: View {
    let symbol: String
    let animates: Bool

    @State private var isDone = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 80, height: 80)
            .background(Circle().fill(.black.opacity(0.45)))
            .scaleEffect(animates && isDone ? 1.25 : 1)
            .opacity(isDone ? 0 : 1)
            .accessibilityHidden(true)
            .task {
                if animates {
                    withAnimation(.easeOut(duration: 0.55)) { isDone = true }
                } else {
                    try? await Task.sleep(for: .milliseconds(500))
                    isDone = true
                }
            }
    }
}

/// «−30 с» at the left edge for a run of ← presses, «+30 с» at the right for →.
struct SeekHint: View {
    let seconds: Double
    let look: PlayerLook

    var body: some View {
        Label(Self.text(seconds), systemImage: seconds < 0 ? "gobackward" : "goforward")
            .font(.title2.weight(.semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.black.opacity(0.55), in: Capsule())
            .overlay(Capsule().strokeBorder(look.stroke))
    }

    /// "+30 с", "−10 с", "+1:10" for a run of arrow presses.
    static func text(_ seconds: Double) -> String {
        let sign = seconds < 0 ? "−" : "+"
        let size = abs(seconds)
        return sign + (size < 60 ? String(localized: "\(Int(size)) с") : size.playbackTime)
    }
}

/// In the window while the video plays somewhere else: floating in picture in picture, or on a TV
/// through AirPlay.
private struct PlayingElsewhereNote<Action: View>: View {
    let symbol: String
    let title: LocalizedStringKey
    let look: PlayerLook
    @ViewBuilder let action: Action

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.white.opacity(0.6))
                .accessibilityHidden(true)
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
            action
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
    }
}

/// Shown while the video waits for data: before it starts, after a jump to a part not loaded yet,
/// and while a frozen picture loads again.
struct LoadingBadge: View {
    enum Kind {
        case starting, buffering, recovering
    }

    let kind: Kind

    var body: some View {
        VStack(spacing: 12) {
            Group {
                if DesignVersion.isStill {
                    // Still: a spinning ring redraws every frame over the video.
                    Image(systemName: "hourglass")
                        .font(.system(size: 30))
                        .frame(width: 40, height: 40)
                } else if DesignVersion.isClassicLayout {
                    ClassicSpinningRing()
                } else {
                    // The app's rose arc, on a white track that reads over any picture.
                    SpinnerRing(size: 40, lineWidth: 4, track: .white.opacity(0.15))
                }
            }
            .padding(.bottom, 4)
            switch kind {
            case .starting: Text("Загружаем видео…").font(.title3.weight(.semibold))
            case .buffering: Text("Загружается…").font(.title3.weight(.semibold))
            case .recovering: Text("Восстанавливаем видео…").font(.title3.weight(.semibold))
            }
            Text(kind == .recovering ? "Картинка застыла, загружаем это место заново" : "Подождите, видео скоро загрузится")
                .font(.callout)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: DesignVersion.isClassicLayout ? 16 : Radius.hero, style: DesignVersion.isClassicLayout ? .circular : .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous).strokeBorder(.white.opacity(DesignVersion.isClassicLayout ? 0 : 0.1)))
        .environment(\.colorScheme, .dark)
    }
}

/// Over the video once reloads stopped helping: why, and what to try. Stays until closed.
struct RecoveryNote: View {
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("Видео несколько раз застывало")
                    .font(.headline)
                Text("Сервер отвечает медленно. Выберите качество пониже или откройте видео заново.")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if DesignVersion.isClassicLayout {
                Button("Понятно", action: onClose)
                    .controlSize(.small)
            } else {
                Button("Понятно", action: onClose)
                    .buttonStyle(GlassButtonStyle(height: 28))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: 520)
        .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: DesignVersion.isClassicLayout ? 14 : Radius.panel, style: DesignVersion.isClassicLayout ? .circular : .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(.white.opacity(DesignVersion.isClassicLayout ? 0 : 0.1)))
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Версия 1

/// The first design's loading mark: a white arc running round a faint ring, as web players show.
private struct ClassicSpinningRing: View {
    /// Seconds per turn.
    private let period = 0.9

    var body: some View {
        TimelineView(.animation) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.15), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: 0.3)
                    .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(turn * 360))
            }
            .frame(width: 40, height: 40)
        }
        .accessibilityHidden(true)
    }
}

