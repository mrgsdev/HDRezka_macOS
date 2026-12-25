import AppKit
import Observation

/// One player window: the playback, the state of its controls, and picture in picture. Published to
/// the Playback menu, which acts on the window in front.
@MainActor
@Observable
final class PlayerSession {
    let controller: PlayerController
    let chrome = PlayerChrome()
    let pictureInPicture = PictureInPictureModel()
    /// Whether the window fills the screen; the full-screen button and Esc follow it.
    var isFullScreen = false
    /// The picture fills the window, its edges cut off, rather than showing whole between black
    /// bars: the system player's scale button. Kept for the window, as there.
    var fillsWindow = false
    /// Set by the video view once it is in a window.
    @ObservationIgnored weak var window: NSWindow? {
        // «+» in a tab bar would open a second window of the same video. A bar shown once comes back with
        // every window, so it goes first.
        didSet {
            guard let window, window.tabbingMode != .disallowed else { return }
            if window.tabGroup?.isTabBarVisible == true { window.toggleTabBar(nil) }
            window.tabbingMode = .disallowed
        }
    }

    init(request: PlaybackRequest) {
        controller = PlayerController(request: request)
        chrome.isPlaying = { [weak controller] in controller?.isPlaying ?? false }
    }

    /// Ends it for good: the window closed, or another title takes its place there.
    func close() {
        // Nothing of it may close the window any more, or stay over the next title.
        controller.onClose = nil
        controller.errorMessage = nil
        chrome.stop()
        pictureInPicture.stop()
        controller.finish()
    }

    /// Also with the message of a failure on the window: SwiftUI's own closing would leave it there, empty.
    func closeWindow() {
        guard let window else { return }
        if let message = window.attachedSheet { window.endSheet(message) }
        window.close()
        // While the window is on its way into full screen, the first one only gets it there.
        if window.isVisible { window.close() }
    }

    func toggleFullScreen() {
        window?.toggleFullScreen(nil)
    }

    func toggleScale() {
        fillsWindow.toggle()
    }
}

/// The panels over the controls.
enum PlayerPanel: Equatable {
    /// «Озвучка | Субтитры».
    case audio
    /// «Размер | Фон | Сдвиг» of the subtitles, from the last row of the panel above.
    case subtitles
    /// The language that goes at the top at the same time, from a row of the first panel too.
    case secondSubtitles
    /// «Качество | Скорость».
    case settings
}

/// A row of an open panel: its column and its `id`, by which it stays the same row when others come
/// in above it.
struct PanelSpot: Equatable {
    var column: Int
    var id: String
}

/// What the panel lists under «Субтитры».
struct SubtitleList: Equatable {
    var tracks: [SubtitleTrack] = []
    /// Other dubs are still being asked: a line at the end says so.
    var isLooking = false
}

/// The keys the player answers itself, by where they are on the keyboard rather than by the letter,
/// so F and M work in the Russian layout too.
enum PlayerKey {
    case space, playPause, left, right, back, forward, up, down, mute, fullScreen, scale, escape, enter

    /// Held down, the jumps and the volume go on; a key that switches something would flip it back and
    /// forth with the keyboard's repeat.
    var repeats: Bool {
        switch self {
        case .left, .right, .back, .forward, .up, .down: true
        default: false
        }
    }

    init?(_ event: NSEvent) {
        guard event.type == .keyDown,
              event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
        else { return nil }
        switch event.keyCode {
        case 49: self = .space
        case 40: self = .playPause // K
        case 123: self = .left
        case 124: self = .right
        case 38: self = .back // J
        case 37: self = .forward // L
        case 126: self = .up
        case 125: self = .down
        case 46: self = .mute // M
        case 3: self = .fullScreen // F
        case 6: self = .scale // Z
        case 53: self = .escape
        case 36, 76: self = .enter
        default: return nil
        }
    }
}

/// What the controls over the video show and when they go: three seconds after the mouse stops
/// while the video plays, along with the title bar and the pointer. They stay while paused, under the
/// pointer, with a panel or menu open, while the seek bar is dragged, while a control has the keyboard
/// focus, and with VoiceOver on.
@MainActor
@Observable
final class PlayerChrome {
    private(set) var isVisible = true
    var panel: PlayerPanel? {
        didSet {
            guard panel != oldValue else { return }
            highlight = nil
            highlightFromKeyboard = false
            // A panel taken away under the pointer never hears it leave; one that opens another in its
            // place is still under it.
            if panel == nil { isPointerOverPanel = false }
            poke()
        }
    }
    /// The row the arrow keys are on in the open panel; nil until a key is pressed or the pointer
    /// comes over a row.
    var highlight: PanelSpot?
    /// The arrows put the highlight where it is, not the pointer: only then does Space choose the
    /// row, rather than pause or play the video under a panel the pointer happens to rest on.
    @ObservationIgnored var highlightFromKeyboard = false
    /// While the seek bar is dragged, where it is held, as a share of the length: the time labels
    /// follow it, and the jump happens when it is let go.
    var scrubFraction: Double? {
        didSet {
            if (scrubFraction == nil) != (oldValue == nil) { poke() }
        }
    }
    var isScrubbing: Bool { scrubFraction != nil }
    /// The pointer is over the bottom bar, or over the open panel. Two flags, as the pointer goes from
    /// one to the other and the two hear about it in either order.
    var isPointerOverBar = false
    var isPointerOverPanel = false
    var hasKeyboardFocus = false
    /// The subtitles as the panel lists them; see `show`.
    private(set) var subtitles = SubtitleList()
    /// Newer ones, waiting for the pointer to stop.
    @ObservationIgnored private var nextSubtitles: SubtitleList?
    @ObservationIgnored private var subtitlesTask: Task<Void, Never>?
    /// The time-left menu or another menu is open.
    var openMenus = 0 {
        didSet { poke() }
    }

    @ObservationIgnored var isPlaying: () -> Bool = { false }
    /// Something the window knows keeps the controls up, such as the pointer over the title bar.
    @ObservationIgnored var holdsControls: () -> Bool = { false }
    @ObservationIgnored private var hideTask: Task<Void, Never>?
    /// The last mouse move, key or pause.
    @ObservationIgnored private var lastActivity = ContinuousClock.now

    static let idleDelay: Duration = .seconds(3)
    /// How long the pointer rests before rows may move under it.
    private static let restDelay: Duration = .seconds(1)

    /// The list grows as the other dubs answer. While the pointer moves over the open panel, the rows
    /// stay where they are, or a click would land on another than the one aimed at.
    func show(_ list: SubtitleList) {
        nextSubtitles = list
        // Another episode's tracks aren't offered for a moment longer.
        if list.tracks.isEmpty || !isPointerMovingOverPanel { return showNextSubtitles() }
        guard subtitlesTask == nil else { return }
        subtitlesTask = Task { [weak self] in
            while self?.isPointerMovingOverPanel == true {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
            }
            self?.showNextSubtitles()
        }
    }

    private var isPointerMovingOverPanel: Bool {
        panel != nil && isPointerOverPanel && ContinuousClock.now - lastActivity < Self.restDelay
    }

    private func showNextSubtitles() {
        subtitlesTask?.cancel()
        subtitlesTask = nil
        guard let list = nextSubtitles else { return }
        nextSubtitles = nil
        guard list != subtitles else { return }
        subtitles = list
        // Another row may be under the pointer now: it lights up when the pointer moves.
        if isPointerOverPanel, !highlightFromKeyboard { highlight = nil }
    }

    /// The mouse moved, a key was pressed or playback paused: shows the controls and starts the count
    /// again. Called for every mouse move, so it only notes the time; one task waits out the count.
    func poke() {
        lastActivity = .now
        if !isVisible { isVisible = true }
        guard hideTask == nil else { return }
        hideTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                let deadline = self.lastActivity + Self.idleDelay
                guard ContinuousClock.now >= deadline else {
                    try? await Task.sleep(until: deadline)
                    continue
                }
                if self.canHide {
                    self.isVisible = false
                    self.hideTask = nil
                    return
                }
                // Paused or otherwise busy: it looks again later rather than waiting for the mouse.
                self.lastActivity = .now
            }
        }
    }

    private var canHide: Bool {
        isPlaying() && panel == nil && !isScrubbing && !isPointerOverBar && !isPointerOverPanel && !hasKeyboardFocus
            && openMenus == 0 && !holdsControls() && !NSWorkspace.shared.isVoiceOverEnabled
    }

    func stop() {
        subtitlesTask?.cancel()
        subtitlesTask = nil
        hideTask?.cancel()
        hideTask = nil
    }
}
