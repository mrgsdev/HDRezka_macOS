import AVKit
import SwiftUI

/// The system player, for Settings → Плеер → «Системный»: the macOS playback controls over the video,
/// as before the player had its own, with quality, speed, the dub, the time left and subtitles in the
/// window's toolbar. It plays through the same controller as the app's own player, so progress, the
/// dub, the Playback menu, Now Playing and the recovery of a frozen picture work the same.
struct SystemPlayerView: View {
    let session: PlayerSession
    @Environment(\.dismiss) private var dismiss
    @AppStorage("playerTimeLeftStyle") private var timeLeftStyle = TimeLeftStyle.both
    /// The loaded share after the time, until all of the video is in.
    @AppStorage("playerShowsLoaded") private var showsLoaded = true
    /// The time-left menu's values as they were when a menu opened; nil while none is open.
    @State private var frozenTimeLeft: TimeLeftSnapshot?

    /// The window's, for the size of the subtitles.
    @State private var width: CGFloat = 1280

    private let look = PlayerLook.current

    /// What the time-left item in the toolbar shows. Held still while its menu is open: the loaded
    /// share changes with every percent and the time every minute, and a menu whose items change under
    /// the pointer keeps its highlight where the old item was, off the row being pointed at.
    private struct TimeLeftSnapshot {
        let timeLeft: PlayerController.TimeLeft
        let speed: Float
        let loadedShare: String?
        let loadedLine: String?
    }

    private var controller: PlayerController { session.controller }

    private var liveTimeLeft: TimeLeftSnapshot? {
        controller.timeLeft.map {
            TimeLeftSnapshot(timeLeft: $0, speed: controller.speed, loadedShare: controller.loadedShare, loadedLine: controller.loadedLine)
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Under the title bar too: the toolbar floats over the picture with no background of its own.
            SystemPlayerSurface(
                session: session,
                onKey: handle
            )
            .ignoresSafeArea()

            // While a frozen picture loads again: the still the viewer saw, over the reload's jumps.
            if let still = controller.recoveryStill {
                Image(decorative: still, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: session.fillsWindow ? .fill : .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .background(.black)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if let text = controller.subtitleText {
                SubtitleText(text: text, fontSize: SubtitleText.fontSize(inWidth: width))
                    .padding(.horizontal, 80)
                    // Above the floating playback controls.
                    .padding(.bottom, 96)
                    .allowsHitTesting(false)
            }

            if let text = controller.secondSubtitleText {
                SubtitleText(text: text, fontSize: SubtitleText.fontSize(inWidth: width))
                    .padding(.horizontal, 80)
                    // Under the toolbar, and under a notice that comes below it.
                    .padding(.top, controller.notice != nil ? 112 : 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
            }

            if let jump = controller.seekHint {
                SeekHint(seconds: jump, look: look)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: controller.seekHint == nil)
        .animation(.easeOut(duration: 0.2), value: controller.isLoading || controller.isBuffering || controller.isRecovering)
        .animation(.easeOut(duration: 0.2), value: controller.showsRecoveryNote)
        .animation(.easeOut(duration: 0.2), value: controller.notice)
        .background(.black)
        .frame(minWidth: 640, minHeight: 360)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .navigationTitle(controller.request.title)
        .navigationSubtitle(controller.subtitleLine)
        .toolbar {
            ToolbarItemGroup {
                qualityMenu
                speedMenu
                timeLeftMenu
                dubMenu
                subtitlesMenu
                if controller.nextEpisode != nil {
                    Button {
                        controller.playNext()
                    } label: {
                        Label("Следующая серия", systemImage: "forward.end.fill")
                    }
                    // ⇧⌘N itself is in the Playback menu.
                    .help("Следующая серия (⇧⌘N)")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
            frozenTimeLeft = liveTimeLeft
            controller.holdSubtitleMenus(true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in
            frozenTimeLeft = nil
            controller.holdSubtitleMenus(false)
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        // In full screen the video takes the whole screen; the toolbar slides in with the menu bar.
        .windowToolbarFullScreenVisibility(.onHover)
        .focusedSceneValue(\.playerSession, session)
        .onAppear {
            controller.onClose = { dismiss() }
            // A window brought back with the app, for a title kid mode now hides.
            guard ParentalControl.shared.allows(controller.request) else { return dismiss() }
            controller.start()
        }
        .onDisappear { PlayerPresenter.shared.closed(session) }
        .alert("Не удалось воспроизвести", isPresented: Binding(
            get: { controller.errorMessage != nil },
            set: { if !$0 { controller.errorMessage = nil } }
        )) {
            Button("Закрыть", role: .cancel) { session.closeWindow() }
        } message: {
            Text(controller.errorMessage ?? "")
        }
    }

    /// The keys the system controls leave alone, the same as in the app's own player: ← → jump
    /// 10 seconds rather than a frame, ↑ ↓ change the volume, M mutes, F and Esc go in and out of
    /// full screen, Z changes the scale. Space, J, K and L stay with the system player.
    private func handle(_ key: PlayerKey) -> Bool {
        switch key {
        case .left: controller.seek(by: -10)
        case .right: controller.seek(by: 10)
        case .up: controller.changeVolume(by: 0.1)
        case .down: controller.changeVolume(by: -0.1)
        case .mute: controller.setMuted(!controller.isMuted)
        case .fullScreen: session.toggleFullScreen()
        case .scale: session.toggleScale()
        case .escape:
            guard session.isFullScreen else { return false }
            session.toggleFullScreen()
        default:
            return false
        }
        return true
    }

    // MARK: Toolbar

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
                .disabled(controller.isLocked(option))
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

    /// Every dub of the title; picking one plays it from the same place. Premium dubs are greyed out
    /// without Premium, and so are dubs found to lack the episode.
    @ViewBuilder
    private var dubMenu: some View {
        if controller.translators.count > 1 {
            Menu {
                ForEach(controller.translators) { translator in
                    let lacksEpisode = controller.translatorsWithoutEpisode.contains(translator.id)
                    let isLocked = translator.isPremium && !AuthSession.shared.isPremium
                    let title = [translator.name, translator.isPremium ? "Premium" : nil, lacksEpisode ? String(localized: "нет этой серии") : nil]
                        .compactMap { $0 }
                        .joined(separator: " · ")
                    Button {
                        controller.switchTranslator(translator)
                    } label: {
                        if translator.id == controller.request.translator.id {
                            Label(title, systemImage: "checkmark")
                        } else {
                            Text(title)
                        }
                    }
                    .disabled(lacksEpisode || (isLocked && translator.id != controller.request.translator.id))
                }
            } label: {
                Label(controller.pendingTranslator?.name ?? controller.request.translator.name, systemImage: "waveform")
                    .labelStyle(.titleAndIcon)
            }
            .fixedSize()
            .help("Озвучка")
            .accessibilityLabel("Озвучка")
        }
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
        if !controller.menuSubtitleTracks.isEmpty {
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
                ForEach(controller.menuSubtitleTracks) { track in
                    Button {
                        controller.selectSubtitle(track)
                    } label: {
                        if track == controller.subtitle {
                            Label(track.title, systemImage: "checkmark")
                        } else {
                            Text(track.title)
                        }
                    }
                }
                Divider()
                SubtitleLookMenus(controller: controller)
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

/// The system player view. Its own full-screen button is hidden: the window goes full screen instead,
/// so the subtitles drawn over it stay visible. Now Playing is the controller's, as in the app's own
/// player, so the view doesn't tell the system a second time.
private struct SystemPlayerSurface: NSViewRepresentable {
    let session: PlayerSession
    let onKey: (PlayerKey) -> Bool

    func makeNSView(context: Context) -> TitleBarHidingPlayerView {
        let view = TitleBarHidingPlayerView()
        view.player = session.controller.player
        view.controlsStyle = .floating
        view.showsFullScreenToggleButton = false
        view.updatesNowPlayingInfoCenter = false
        view.speeds = PlayerController.speedOptions.map { AVPlaybackSpeed(rate: $0, localizedName: PlayerController.speedLabel($0)) }
        view.allowsPictureInPicturePlayback = true
        configure(view)
        // Space, arrows and J/K/L reach the player without clicking it first.
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ view: TitleBarHidingPlayerView, context: Context) {
        if view.player !== session.controller.player { view.player = session.controller.player }
        configure(view)
        let gravity: AVLayerVideoGravity = session.fillsWindow ? .resizeAspectFill : .resizeAspect
        if view.videoGravity != gravity { view.videoGravity = gravity }
    }

    private func configure(_ view: TitleBarHidingPlayerView) {
        let session = session
        view.onKey = onKey
        view.onVisibilityChange = { session.controller.setVideoVisible($0) }
        view.onWindowChange = { session.window = $0 }
        view.onFullScreenChange = { session.isFullScreen = $0 }
    }
}

/// Hides the window's title bar along with the floating controls, as QuickTime does: a few seconds
/// after the mouse stops while the video plays. It stays while paused, under the pointer or with a
/// menu open; in full screen the system hides it.
private final class TitleBarHidingPlayerView: AVPlayerView {
    /// Returns whether the key was used; an unused one goes on to the system player.
    var onKey: ((PlayerKey) -> Bool)?
    /// Called when the window comes on screen or leaves it: minimized, hidden or covered whole.
    var onVisibilityChange: ((Bool) -> Void)?
    var onWindowChange: ((NSWindow?) -> Void)?
    var onFullScreenChange: ((Bool) -> Void)?

    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []
    private var hideTimer: Timer?
    private var openMenus = 0
    private var isTitleBarHidden = false

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        // The next title's view takes the window with the title bar shown.
        setTitleBarHidden(false)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopWatching()
        onWindowChange?(window)
        guard let window else { return }
        window.acceptsMouseMovedEvents = true
        // The keys go to the player's inner controls, not to this view, so they are taken here.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .keyDown]) { [weak self] event in
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, event.window === self.window else { return false }
                self.userDidSomething()
                guard let key = PlayerKey(event), let onKey = self.onKey else { return false }
                // Held down, M, F and Z would flip back and forth; Space and K stay with the system player.
                if event.isARepeat, !key.repeats { return key == .mute || key == .fullScreen || key == .scale }
                return onKey(key)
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
                MainActor.assumeIsolated {
                    self?.setTitleBarHidden(false)
                    self?.onFullScreenChange?(true)
                }
            },
            center.addObserver(forName: NSWindow.didExitFullScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onFullScreenChange?(false) }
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
        onFullScreenChange?(window.styleMask.contains(.fullScreen))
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
            context.duration = DesignVersion.isStill ? 0 : hidden ? 0.4 : 0.15
            titleBar.animator().alphaValue = hidden ? 0 : 1
        }
    }
}
