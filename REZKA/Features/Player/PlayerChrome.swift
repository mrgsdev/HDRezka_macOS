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
    @ObservationIgnored weak var window: NSWindow?

    init(request: PlaybackRequest) {
        controller = PlayerController(request: request)
        chrome.isPlaying = { [weak controller] in controller?.isPlaying ?? false }
    }

    func toggleFullScreen() {
        window?.toggleFullScreen(nil)
    }

    func toggleScale() {
        fillsWindow.toggle()
    }
}

/// The two panels over the controls.
enum PlayerPanel: Equatable {
    /// «Озвучка | Субтитры».
    case audio
    /// «Качество | Скорость».
    case settings
}

/// A row picked with the keyboard in an open panel: its column and its place in it.
struct PanelSpot: Equatable {
    var column: Int
    var row: Int
}

/// The keys the player answers itself, by where they are on the keyboard rather than by the letter,
/// so F and M work in the Russian layout too.
enum PlayerKey {
    case space, playPause, left, right, back, forward, up, down, mute, fullScreen, scale, escape, enter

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
            poke()
        }
    }
    /// The row the arrow keys are on in the open panel; nil until a key is pressed or the pointer
    /// comes over a row.
    var highlight: PanelSpot?
    /// While the seek bar is dragged, where it is held, as a share of the length: the time labels
    /// follow it, and the jump happens when it is let go.
    var scrubFraction: Double? {
        didSet {
            if (scrubFraction == nil) != (oldValue == nil) { poke() }
        }
    }
    var isScrubbing: Bool { scrubFraction != nil }
    var isPointerOverControls = false
    var hasKeyboardFocus = false
    /// The time-left menu or another menu is open.
    var openMenus = 0 {
        didSet { poke() }
    }

    @ObservationIgnored var isPlaying: () -> Bool = { false }
    /// Something the window knows keeps the controls up, such as the pointer over the title bar.
    @ObservationIgnored var holdsControls: () -> Bool = { false }
    @ObservationIgnored private var hideTask: Task<Void, Never>?

    static let idleDelay: Duration = .seconds(3)

    /// The mouse moved, a key was pressed or playback paused: shows the controls and starts the count
    /// again.
    func poke() {
        if !isVisible { isVisible = true }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: Self.idleDelay)
            guard !Task.isCancelled else { return }
            self?.hideIfIdle()
        }
    }

    /// Paused or otherwise busy, it looks again later rather than waiting for the mouse.
    private func hideIfIdle() {
        guard isPlaying(), panel == nil, !isScrubbing, !isPointerOverControls, !hasKeyboardFocus, openMenus == 0,
              !holdsControls(), !NSWorkspace.shared.isVoiceOverEnabled
        else { return poke() }
        isVisible = false
    }

    func stop() {
        hideTask?.cancel()
        hideTask = nil
    }
}
