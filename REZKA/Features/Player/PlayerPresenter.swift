import SwiftUI

/// What the player plays. There is one player: a title started while another plays takes its place in
/// the same window, which keeps its size, its place on the screen and full screen.
@MainActor
@Observable
final class PlayerPresenter {
    static let shared = PlayerPresenter()

    /// nil while the player is closed.
    private(set) var session: PlayerSession?
    /// Which of the two players it is in; Settings may have another by now, for the next title.
    private(set) var style = PlayerStyle.custom

    /// Set by the library window, which has SwiftUI's actions for them.
    @ObservationIgnored var openWindow: ((PlayerStyle) -> Void)?
    @ObservationIgnored var closeWindow: ((PlayerStyle) -> Void)?

    /// Details screens call it through `DetailsModel.play`.
    func present(_ request: PlaybackRequest) {
        let window = session?.window
        if let session, session.controller.plays(request) {
            // On already: it only comes forward, and goes on if it was paused.
            session.controller.setPlaying(true)
        } else {
            let next = PlayerStyle.current
            // Before the new one starts: the place it saves may be where the same title goes on from.
            session?.close()
            if session != nil, style != next {
                if let window {
                    // With the message of a failure on it, `closeWindow` would leave it there, empty.
                    if let message = window.attachedSheet { window.endSheet(message) }
                    window.close()
                } else {
                    // Not on screen yet.
                    closeWindow?(style)
                }
            }
            style = next
            session = PlayerSession(request: request)
        }
        openWindow?(style)
        if let window, window.isMiniaturized { window.deminiaturize(nil) }
    }

    /// The dub the title plays in, for a page opened meanwhile.
    func dub(of postId: String) -> String? {
        guard let request = session?.controller.request, request.postId == postId else { return nil }
        return request.translator.id
    }

    /// From the player's view, as it goes: the window closed, or another title is there by now.
    func closed(_ session: PlayerSession) {
        session.close()
        if self.session === session { self.session = nil }
    }
}

/// The player window of either style.
struct PlayerWindow: View {
    let style: PlayerStyle

    /// SwiftUI keeps a closed window for a while, and its view would take up the next title too: a second
    /// player of the same video, which even came back on screen with the message of a failure.
    @State private var isClosed = false

    var body: some View {
        let presenter = PlayerPresenter.shared
        ZStack {
            if !isClosed, presenter.style == style, let session = presenter.session {
                Group {
                    switch style {
                    case .custom: PlayerView(session: session)
                    case .system: SystemPlayerView(session: session)
                    }
                }
                // Another title starts with everything of the view's own afresh.
                .id(ObjectIdentifier(session))
                .environment(AuthSession.shared)
                .ecoStill()
                // Video looks best framed in dark, whatever the app's theme.
                .preferredColorScheme(.dark)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { isClosed = false }
        .onDisappear { isClosed = true }
    }
}
