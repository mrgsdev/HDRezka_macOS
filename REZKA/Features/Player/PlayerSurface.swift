import AVKit
import SwiftUI

/// The video itself, in a plain player layer with no controls of its own: the player's controls are
/// drawn over it in SwiftUI. It also takes the window's keys and mouse moves for the controls, fades the
/// title bar with them as QuickTime does, and hides the pointer while they are hidden.
struct PlayerSurface: NSViewRepresentable {
    let session: PlayerSession
    /// Whether the controls are up: the title bar and the pointer follow.
    let controlsVisible: Bool
    /// The picture fills the window rather than showing whole between black bars.
    let fillsWindow: Bool
    /// Returns whether the key was used; an unused one goes on to the focused control or the window.
    let onKey: (PlayerKey) -> Bool
    let onClick: () -> Void
    let onDoubleClick: () -> Void

    func makeNSView(context: Context) -> PlayerVideoView {
        let view = PlayerVideoView()
        view.player = session.controller.player
        session.pictureInPicture.attach(view.playerLayer)
        configure(view)
        return view
    }

    func updateNSView(_ view: PlayerVideoView, context: Context) {
        if view.player !== session.controller.player { view.player = session.controller.player }
        configure(view)
        view.setControlsVisible(controlsVisible)
        view.setFillsWindow(fillsWindow)
    }

    private func configure(_ view: PlayerVideoView) {
        let session = session
        view.onKey = onKey
        view.onClick = onClick
        view.onDoubleClick = onDoubleClick
        view.onActivity = { session.chrome.poke() }
        view.onMenuTracking = { began in
            session.chrome.openMenus = max(session.chrome.openMenus + (began ? 1 : -1), 0)
            session.controller.holdSubtitleMenus(session.chrome.openMenus > 0)
        }
        view.onWindowChange = { window in session.window = window }
        view.onFullScreenChange = { session.isFullScreen = $0 }
        view.onVisibilityChange = { visible in
            // In picture in picture the video stays in view with the window hidden.
            session.controller.setVideoVisible(visible || session.pictureInPicture.isActive)
        }
        session.chrome.holdsControls = { [weak view] in view?.isPointerOverTitleBar ?? false }
    }
}

final class PlayerVideoView: NSView {
    var player: AVPlayer? {
        get { playerLayer.player }
        set { playerLayer.player = newValue }
    }

    var playerLayer: AVPlayerLayer {
        // swiftlint:disable:next force_cast
        layer as! AVPlayerLayer
    }

    var onKey: ((PlayerKey) -> Bool)?
    var onClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onActivity: (() -> Void)?
    var onMenuTracking: ((Bool) -> Void)?
    var onWindowChange: ((NSWindow?) -> Void)?
    var onFullScreenChange: ((Bool) -> Void)?
    /// Called when the window comes on screen or leaves it: minimized, hidden or covered whole.
    var onVisibilityChange: ((Bool) -> Void)?

    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []
    private var isTitleBarHidden = false
    private var areControlsVisible = true
    /// The press that may yet become a drag of the window or a click on the video.
    private var pressEvent: NSEvent?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(String(localized: "Видео"))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func makeBackingLayer() -> CALayer {
        let layer = AVPlayerLayer()
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = NSColor.black.cgColor
        return layer
    }

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        pressEvent = event
        window?.makeFirstResponder(self)
    }

    /// Dragging the picture moves the window, as in QuickTime: with the title bar hidden it is the
    /// only handle there is.
    override func mouseDragged(with event: NSEvent) {
        guard let press = pressEvent, let window, !window.styleMask.contains(.fullScreen) else { return }
        let start = press.locationInWindow, now = event.locationInWindow
        guard hypot(now.x - start.x, now.y - start.y) > 3 else { return }
        pressEvent = nil
        window.performDrag(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        guard pressEvent != nil else { return }
        pressEvent = nil
        switch event.clickCount {
        case 1: onClick?()
        case 2: onDoubleClick?()
        default: break
        }
    }

    // MARK: Window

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
        // The keys reach the player without clicking it first, also when it takes the place of another
        // title's, which leaves the window in the same go.
        DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(self) }
        window.acceptsMouseMovedEvents = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged, .scrollWheel, .keyDown]) { [weak self] event in
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, event.window === self.window else { return false }
                self.onActivity?()
                guard let key = PlayerKey(event), let onKey = self.onKey else { return false }
                if event.isARepeat, !key.repeats { return true }
                return onKey(key)
            }
            return handled ? nil : event
        }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onMenuTracking?(true) }
            },
            center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.onMenuTracking?(false) }
            },
            center.addObserver(forName: NSWindow.willEnterFullScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    // The system shows and hides the title bar in full screen.
                    self?.setTitleBarHidden(false)
                    self?.onFullScreenChange?(true)
                }
            },
            center.addObserver(forName: NSWindow.didExitFullScreenNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    // Back in a window with the controls hidden, the title bar goes with them again.
                    if !self.areControlsVisible { self.setTitleBarHidden(true) }
                    self.onFullScreenChange?(false)
                }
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
        onActivity?()
    }

    private func stopWatching() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    /// The title bar keeps the controls up while the pointer is on it, so the window buttons don't
    /// fade under it.
    var isPointerOverTitleBar: Bool {
        guard let window, !window.styleMask.contains(.fullScreen) else { return false }
        let point = window.mouseLocationOutsideOfEventStream
        let titleBarHeight = window.frame.height - window.contentLayoutRect.height
        return point.y > window.frame.height - max(titleBarHeight, 28) && NSRect(origin: .zero, size: window.frame.size).contains(point)
    }

    func setControlsVisible(_ visible: Bool) {
        guard visible != areControlsVisible else { return }
        areControlsVisible = visible
        if let window, !window.styleMask.contains(.fullScreen) { setTitleBarHidden(!visible) }
        // The pointer goes with the controls while it rests over the video, and comes back as it moves.
        if !visible, let window, window.isKeyWindow,
           NSRect(origin: .zero, size: window.frame.size).contains(window.mouseLocationOutsideOfEventStream) {
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }

    /// Fills the window with the picture, cutting its edges, or fits it whole between black bars.
    /// The picture grows or shrinks into place, except in «Эко» and «Минимум» and with less motion.
    func setFillsWindow(_ fills: Bool) {
        let gravity: AVLayerVideoGravity = fills ? .resizeAspectFill : .resizeAspect
        guard playerLayer.videoGravity != gravity else { return }
        let animates = window != nil && !DesignVersion.isStill && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animates ? 0.3 : 0
            context.allowsImplicitAnimation = animates
            playerLayer.videoGravity = gravity
        }
    }

    /// Fades the title and window buttons together through the view that holds them, so the video
    /// does not move as hiding the title bar itself would make it.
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

// MARK: - Picture in picture

/// «Картинка в картинке» for the player layer: the system floats the video in a small window of its
/// own; the player window shows a note and a button to bring it back.
@MainActor
@Observable
final class PictureInPictureModel: NSObject, AVPictureInPictureControllerDelegate {
    private(set) var isPossible = false
    private(set) var isActive = false
    @ObservationIgnored private var controller: AVPictureInPictureController?
    @ObservationIgnored private var possibleObservation: NSKeyValueObservation?
    @ObservationIgnored private var isOver = false

    func attach(_ layer: AVPlayerLayer) {
        guard controller == nil, AVPictureInPictureController.isPictureInPictureSupported(),
              let controller = AVPictureInPictureController(playerLayer: layer)
        else { return }
        controller.delegate = self
        possibleObservation = controller.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] controller, _ in
            let possible = controller.isPictureInPicturePossible
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.isPossible = possible }
            }
        }
        self.controller = controller
    }

    func toggle() {
        guard let controller else { return }
        if controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
        } else if controller.isPictureInPicturePossible {
            controller.startPictureInPicture()
        }
    }

    /// With the player itself, whose window may be closing: it isn't brought forward again.
    func stop() {
        isOver = true
        if controller?.isPictureInPictureActive == true { controller?.stopPictureInPicture() }
    }

    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        Task { @MainActor in self.isActive = true }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        Task { @MainActor in self.isActive = false }
    }

    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        Task { @MainActor in self.isActive = false }
    }

    /// The small window's «back» button: the player window comes forward to take the video again.
    nonisolated func pictureInPictureController(_ controller: AVPictureInPictureController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        Task { @MainActor in
            let window = (controller.playerLayer.delegate as? NSView)?.window
            if let window, !self.isOver {
                if window.isMiniaturized { window.deminiaturize(nil) }
                window.makeKeyAndOrderFront(nil)
                NSApp.activate()
            }
            completionHandler(true)
        }
    }
}

// MARK: - AirPlay

/// The system's AirPlay menu of the TVs and speakers nearby, under the video AirPlay symbol: on the Mac
/// the system button can only draw the audio one. Lit in the accent while the video plays on a TV.
struct AirPlayButton: View {
    let player: AVPlayer
    let isActive: Bool
    let look: PlayerLook

    @State private var isHovered = false

    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(isHovered ? 0.12 : 0))
            RoutePicker(player: player)
            Image(systemName: "airplayvideo")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(isActive ? look.accent : .white)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(width: 36, height: 36)
        .onHover { isHovered = $0 }
        .help("AirPlay")
    }
}

private struct RoutePicker: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.player = player
        view.isRoutePickerButtonBordered = false
        // Its own symbol is drawn over in SwiftUI; the button stays to open the menu.
        for state in [AVRoutePickerView.ButtonState.normal, .normalHighlighted, .active, .activeHighlighted] {
            view.setRoutePickerButtonColor(.clear, for: state)
        }
        view.setAccessibilityLabel(String(localized: "AirPlay"))
        return view
    }

    func updateNSView(_ view: AVRoutePickerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}
