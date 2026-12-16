import AVKit
import SwiftUI

/// The player window: system playback controls, subtitles drawn over the video,
/// and quality, speed, subtitle and next-episode controls in the toolbar.
struct PlayerView: View {
    /// What the time-left item in the toolbar shows; picked in its own menu and kept.
    enum TimeLeftStyle: String, CaseIterable {
        case both, left, end
    }

    @State private var controller: PlayerController
    @Environment(\.dismiss) private var dismiss
    @AppStorage("playerTimeLeftStyle") private var timeLeftStyle = TimeLeftStyle.both
    /// The loaded share after the time, until all of the video is in.
    @AppStorage("playerShowsLoaded") private var showsLoaded = true
    /// The time-left menu's values as they were when a menu opened; nil while none is open.
    @State private var frozenTimeLeft: TimeLeftSnapshot?

    /// What the time-left item shows. Held still while its menu is open: the loaded share changes with
    /// every percent and the time every minute, and a menu whose items change under the pointer keeps
    /// its highlight where the old item was, off the row being pointed at.
    private struct TimeLeftSnapshot {
        let timeLeft: PlayerController.TimeLeft
        let speed: Float
        let loadedShare: String?
        let loadedLine: String?
    }

    private var liveTimeLeft: TimeLeftSnapshot? {
        controller.timeLeft.map {
            TimeLeftSnapshot(timeLeft: $0, speed: controller.speed, loadedShare: controller.loadedShare, loadedLine: controller.loadedLine)
        }
    }

    init(request: PlaybackRequest) {
        _controller = State(initialValue: PlayerController(request: request))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Under the title bar too: the toolbar floats over the picture with no background of its own.
            PlayerSurface(player: controller.player,
                          onSeek: { controller.seek(by: $0) },
                          onVisibilityChange: { controller.setVideoVisible($0) })
                .ignoresSafeArea()

            // While a frozen picture loads again: the still the viewer saw, over the reload's jumps.
            if let still = controller.recoveryStill {
                Image(decorative: still, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.black)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if let text = controller.subtitleText {
                Text(text)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .shadow(color: .black, radius: 2)
                    .shadow(color: .black, radius: 6)
                    .padding(.horizontal, 80)
                    // Above the floating playback controls.
                    .padding(.bottom, 96)
                    .allowsHitTesting(false)
            }

            if controller.isLoading || controller.isBuffering || controller.isRecovering {
                LoadingBadge(kind: controller.isLoading ? .starting : controller.isRecovering ? .recovering : .buffering)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if controller.showsRecoveryNote {
                RecoveryNote { controller.dismissRecoveryNote() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    // Below the toolbar floating over the picture.
                    .padding(.top, 64)
                    .transition(.opacity)
            }

            if let jump = controller.seekHint {
                Label(Self.jumpText(jump), systemImage: jump < 0 ? "gobackward" : "goforward")
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(.black.opacity(0.55), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(DesignVersion.isClassicLayout ? 0 : 0.1)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: controller.seekHint == nil)
        .animation(.easeOut(duration: 0.2), value: controller.isLoading || controller.isBuffering || controller.isRecovering)
        .animation(.easeOut(duration: 0.2), value: controller.showsRecoveryNote)
        .background(.black)
        .frame(minWidth: 640, minHeight: 360)
        .navigationTitle(controller.request.title)
        .navigationSubtitle(controller.subtitleLine)
        .toolbar {
            ToolbarItemGroup {
                qualityMenu
                speedMenu
                timeLeftMenu
                subtitlesMenu
                if controller.nextEpisode != nil {
                    Button {
                        controller.playNext()
                    } label: {
                        Label("Следующая серия", systemImage: "forward.end.fill")
                    }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .help("Следующая серия (⇧⌘N)")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
            frozenTimeLeft = liveTimeLeft
        }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in
            frozenTimeLeft = nil
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        // In full screen the video takes the whole screen; the toolbar slides in with the menu bar.
        .windowToolbarFullScreenVisibility(.onHover)
        .onAppear {
            controller.onClose = { dismiss() }
            // A window brought back with the app, for a title kid mode now hides.
            guard ParentalControl.shared.allows(postId: controller.request.postId) else { return dismiss() }
            controller.start()
        }
        .onDisappear {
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

    /// "+30 с", "−10 с", "+1:10" for a run of arrow presses.
    private static func jumpText(_ seconds: Double) -> String {
        let sign = seconds < 0 ? "−" : "+"
        let size = abs(seconds)
        return sign + (size < 60 ? String(localized: "\(Int(size)) с") : size.playbackTime)
    }

    private var qualityMenu: some View {
        Menu {
            ForEach(controller.sortedQualities) { option in
                Button {
                    controller.switchQuality(option)
                } label: {
                    let title = option.isPremium ? "\(option.label) ★ Premium" : option.label
                    if option == controller.quality {
                        Label(title, systemImage: "checkmark")
                    } else {
                        Text(title)
                    }
                }
            }
        } label: {
            Label(controller.quality?.label ?? String(localized: "Качество"), systemImage: "slider.horizontal.3")
                .labelStyle(.titleAndIcon)
        }
        // A toolbar shows only icons by default; the current quality has to be readable.
        .fixedSize()
        .disabled(controller.stream == nil)
        .help("Качество")
        .accessibilityLabel("Качество")
    }

    private var speedMenu: some View {
        Menu {
            ForEach(PlayerController.speedOptions, id: \.self) { rate in
                Button {
                    controller.setSpeed(rate)
                } label: {
                    if rate == controller.speed {
                        Label(PlayerController.speedLabel(rate), systemImage: "checkmark")
                    } else {
                        Text(PlayerController.speedLabel(rate))
                    }
                }
            }
        } label: {
            Label(controller.speed == 1 ? String(localized: "Скорость") : PlayerController.speedLabel(controller.speed), systemImage: "gauge.with.dots.needle.67percent")
                .labelStyle(.titleAndIcon)
        }
        .fixedSize()
        .help("Скорость")
        .accessibilityLabel("Скорость")
    }

    /// "12 мин · до 23:40 · ⤓45 %" beside the speed it depends on: at 2× an hour left takes half an hour.
    /// The loaded share goes once all of the video is in. Its menu tells all of it in full and picks
    /// what the label shows.
    @ViewBuilder
    private var timeLeftMenu: some View {
        // Frozen first: while a menu is open the live values are not even read, so nothing here redraws.
        if let shown = frozenTimeLeft ?? liveTimeLeft {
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
                    timeLeftTitle(shown)
                } icon: {
                    Image(systemName: "clock")
                }
                .labelStyle(.titleAndIcon)
                .monospacedDigit()
            }
            .fixedSize()
            .help(timeLeftHelp(shown))
            .accessibilityLabel("Сколько осталось")
        }
    }

    /// Typed, so both strings are looked up for translation rather than shown as written.
    private func timeLeftHelp(_ shown: TimeLeftSnapshot) -> LocalizedStringKey {
        showsLoaded && shown.loadedShare != nil
            ? "Сколько осталось с учётом скорости и сколько видео загружено"
            : "Сколько осталось с учётом скорости"
    }

    /// The time as picked, then the loaded share after a download arrow while it is under 100 %.
    private func timeLeftTitle(_ shown: TimeLeftSnapshot) -> Text {
        let time = Text(Self.timeLeftLabel(shown.timeLeft, style: timeLeftStyle))
        guard showsLoaded, let share = shown.loadedShare else { return time }
        return Text("\(time) · \(Image(systemName: "arrow.down.circle")) \(share)")
    }

    private static func timeLeftLabel(_ timeLeft: PlayerController.TimeLeft, style: TimeLeftStyle) -> String {
        switch style {
        case .both: String(localized: "\(timeLeft.leftText) · до \(timeLeft.endText)")
        case .left: String(localized: "осталось \(timeLeft.leftText)")
        // Not «до …»: that string is taken, as «up to …» in English.
        case .end: String(localized: "закончится в \(timeLeft.endText)")
        }
    }

    private func styleButton(_ style: TimeLeftStyle, _ title: String) -> some View {
        Button {
            timeLeftStyle = style
        } label: {
            if style == timeLeftStyle {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    @ViewBuilder
    private var subtitlesMenu: some View {
        if let subtitles = controller.stream?.subtitles, !subtitles.isEmpty {
            Menu {
                Button {
                    controller.selectSubtitle(nil)
                } label: {
                    if controller.subtitle == nil {
                        Label("Выключены", systemImage: "checkmark")
                    } else {
                        Text("Выключены")
                    }
                }
                ForEach(subtitles) { track in
                    Button {
                        controller.selectSubtitle(track)
                    } label: {
                        if track == controller.subtitle {
                            Label(track.label, systemImage: "checkmark")
                        } else {
                            Text(track.label)
                        }
                    }
                }
            } label: {
                Label(controller.subtitle?.label ?? String(localized: "Субтитры"), systemImage: "captions.bubble")
                    .labelStyle(.titleAndIcon)
            }
            .fixedSize()
            .help("Субтитры")
            .accessibilityLabel("Субтитры")
        }
    }
}

/// Shown while the video waits for data: before it starts, after a jump to a part not loaded yet,
/// and while a frozen picture loads again.
private struct LoadingBadge: View {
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
private struct RecoveryNote: View {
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

/// The system player view. Its own full-screen button is hidden: the window goes full screen instead,
/// so the subtitles drawn over it stay visible.
private struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    let onSeek: (Double) -> Void
    /// Whether any of the window is on screen: hidden or minimized, nobody sees a frozen picture.
    let onVisibilityChange: (Bool) -> Void

    func makeNSView(context: Context) -> TitleBarHidingPlayerView {
        let view = TitleBarHidingPlayerView()
        view.player = player
        view.controlsStyle = .floating
        view.showsFullScreenToggleButton = false
        view.speeds = PlayerController.speedOptions.map { AVPlaybackSpeed(rate: $0, localizedName: PlayerController.speedLabel($0)) }
        view.allowsPictureInPicturePlayback = true
        view.onSeek = onSeek
        view.onVisibilityChange = onVisibilityChange
        // Space, arrows and J/K/L reach the player without clicking it first.
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ view: TitleBarHidingPlayerView, context: Context) {
        if view.player !== player { view.player = player }
        view.onSeek = onSeek
        view.onVisibilityChange = onVisibilityChange
    }
}

/// Hides the window's title bar along with the floating controls, as QuickTime does: a few seconds
/// after the mouse stops while the video plays. It stays while paused, under the pointer or with a
/// menu open; in full screen the system hides it.
/// ← and → jump 10 seconds, as in web players, instead of AVPlayerView's step of a frame.
private final class TitleBarHidingPlayerView: AVPlayerView {
    /// Called with ±10 for the arrow keys.
    var onSeek: ((Double) -> Void)?
    /// Called when the window comes on screen or leaves it: minimized, hidden or covered whole.
    var onVisibilityChange: ((Bool) -> Void)?

    /// The jump for ← or →. Taken in the window's event monitor: the keys go to the player's inner
    /// controls, not to this view. With a modifier, or for any other key, the system player keeps them.
    private func jump(for event: NSEvent) -> Double? {
        guard event.type == .keyDown, event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty else { return nil }
        switch event.keyCode {
        case 123: return -10
        case 124: return 10
        default: return nil
        }
    }

    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []
    private var hideTimer: Timer?
    private var openMenus = 0
    private var isTitleBarHidden = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopWatching()
        guard let window else { return }
        window.acceptsMouseMovedEvents = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .keyDown]) { [weak self] event in
            let handled = MainActor.assumeIsolated {
                guard let self, event.window === self.window else { return false }
                self.userDidSomething()
                guard let jump = self.jump(for: event), let onSeek = self.onSeek else { return false }
                onSeek(jump)
                return true
            }
            return handled ? nil : event
        }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.openMenus += 1
                    self?.userDidSomething()
                }
            },
            center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.openMenus = max(self.openMenus - 1, 0)
                    self.userDidSomething()
                }
            },
            center.addObserver(forName: NSWindow.willEnterFullScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setTitleBarHidden(false) }
            },
            center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopWatching() }
            },
            center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let window = self.window else { return }
                    self.onVisibilityChange?(window.occlusionState.contains(.visible))
                }
            },
        ]
        onVisibilityChange?(window.occlusionState.contains(.visible))
        userDidSomething()
    }

    private func stopWatching() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        hideTimer?.invalidate()
        hideTimer = nil
    }

    private func userDidSomething() {
        setTitleBarHidden(false)
        scheduleHide()
    }

    private func scheduleHide() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.hideIfIdle() }
        }
    }

    /// Paused or otherwise busy, it looks again later rather than waiting for the mouse.
    private func hideIfIdle() {
        guard let window else { return }
        guard player?.timeControlStatus != .paused, openMenus == 0,
              !window.styleMask.contains(.fullScreen), !isPointerOverTitleBar(window)
        else { return scheduleHide() }
        setTitleBarHidden(true)
    }

    private func isPointerOverTitleBar(_ window: NSWindow) -> Bool {
        let point = window.mouseLocationOutsideOfEventStream
        return point.y > window.contentLayoutRect.maxY && NSRect(origin: .zero, size: window.frame.size).contains(point)
    }

    /// Fades the title, toolbar and window buttons together through the view that holds them,
    /// so the video does not move as hiding the toolbar itself would make it.
    private func setTitleBarHidden(_ hidden: Bool) {
        guard hidden != isTitleBarHidden, let window else { return }
        let themeFrame = window.contentView?.superview
        var titleBar: NSView? = window.standardWindowButton(.closeButton)
        while let parent = titleBar?.superview, parent !== themeFrame { titleBar = parent }
        guard let titleBar else { return }
        isTitleBarHidden = hidden
        NSAnimationContext.runAnimationGroup { context in
            context.duration = hidden ? 0.4 : 0.15
            titleBar.animator().alphaValue = hidden ? 0 : 1
        }
    }
}
