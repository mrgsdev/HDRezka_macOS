import SwiftUI

/// «Плеер обновился»: a note in the app's own player, once, for those who knew the system player it
/// replaced, with the way back to it in Settings. Someone who never watched anything in the app never
/// saw the old player, so there is nothing to tell them.
@MainActor
enum PlayerIntro {
    private static let key = "playerIntro"

    private enum State: String {
        /// The note waits for the next video in the app's own player.
        case pending
        /// Shown, or not needed.
        case done
    }

    /// Decided once, at the first launch with the app's own player, before anything plays in it:
    /// history from before means the old player was seen.
    static func prepare() {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: key) == nil else { return }
        let watchedBefore = !WatchProgressStore.shared.isEmpty || !WatchStats.shared.titles.isEmpty
        defaults.set((watchedBefore ? State.pending : .done).rawValue, forKey: key)
    }

    static var isPending: Bool {
        UserDefaults.standard.string(forKey: key) == State.pending.rawValue
    }

    /// Shown, or the player was picked in Settings already: it doesn't come again.
    static func markDone() {
        UserDefaults.standard.set(State.done.rawValue, forKey: key)
    }
}

/// The note itself, at the top of the player window, over the video: what changed, and where the
/// system player is for those who'd rather have it. Playback goes on under it until it is closed.
struct PlayerIntroNote: View {
    let look: PlayerLook
    let onOpenSettings: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(look.accent)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text("Плеер обновился")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Свои кнопки, панели озвучки и качества, подсказка над полосой перемотки. Если привычнее прежний плеер macOS, его можно вернуть в Настройках → Плеер.")
                    .font(.callout)
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("Понятно", action: onClose)
                        .buttonStyle(PlayerPillButtonStyle(look: look))
                        .keyboardShortcut(.defaultAction)
                    Button("Открыть настройки", action: onOpenSettings)
                        .buttonStyle(PlayerPillButtonStyle(look: look))
                }
                .padding(.top, 4)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: 480, alignment: .leading)
        .playerPanelBackground(look)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
    }
}
