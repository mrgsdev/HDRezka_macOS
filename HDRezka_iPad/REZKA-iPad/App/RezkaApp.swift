import AVFoundation
import SwiftUI

@main
struct RezkaApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        URLCache.shared = URLCache(memoryCapacity: 60 * 1024 * 1024, diskCapacity: 400 * 1024 * 1024)
        // Sound with the silent switch on, and the picture goes on in picture in picture.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(AuthSession.shared)
                .environment(WatchProgressStore.shared)
                // The site's own look: dark navy.
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            CookieVault.save()
            WatchProgressStore.shared.persist()
        }
    }
}

struct RootView: View {
    @Environment(AuthSession.self) private var auth
    @State private var player = PlayerPresenter.shared

    var body: some View {
        Group {
            if auth.isLoggedIn {
                MainView()
            } else {
                LoginView()
            }
        }
        .fullScreenCover(item: $player.session) { session in
            PlayerView(request: session.request)
                .environment(AuthSession.shared)
        }
    }
}

/// One showing of the player, over everything else.
struct PlayerSession: Identifiable {
    let id = UUID()
    let request: PlaybackRequest
}

/// Opens the player. Details screens call it through `DetailsModel.play`.
@MainActor
@Observable
final class PlayerPresenter {
    static let shared = PlayerPresenter()

    var session: PlayerSession?

    static func present(_ request: PlaybackRequest) {
        shared.session = PlayerSession(request: request)
    }
}
