import MediaPlayer

/// «Исполняется» in Control Center and the keyboard's play, pause and skip keys. The system player
/// view did this by itself; the player's own controls draw the video in a plain layer, so it is done
/// here: the title, the episode and dub, where it is, and commands back to the controller.
@MainActor
final class NowPlayingBridge {
    private weak var controller: PlayerController?
    private var targets: [(MPRemoteCommand, Any)] = []
    /// Another player window may have taken over since; only the latest one clears what is shown.
    private static weak var current: NowPlayingBridge?
    /// Every player window's bridge, oldest first: when the one in charge closes, the one opened
    /// before it takes over again.
    private static var running: [WeakBridge] = []

    private struct WeakBridge {
        weak var bridge: NowPlayingBridge?
    }

    func start(for controller: PlayerController) {
        self.controller = controller
        Self.current = self
        Self.running.append(WeakBridge(bridge: self))
        let center = MPRemoteCommandCenter.shared()
        add(center.togglePlayPauseCommand) { $0.togglePlayPause() }
        add(center.playCommand) { $0.setPlaying(true) }
        add(center.pauseCommand) { $0.setPlaying(false) }
        center.skipForwardCommand.preferredIntervals = [10]
        center.skipBackwardCommand.preferredIntervals = [10]
        add(center.skipForwardCommand) { $0.seek(by: 10) }
        add(center.skipBackwardCommand) { $0.seek(by: -10) }
        add(center.nextTrackCommand) { $0.playNext() }
        let position = center.changePlaybackPositionCommand
        position.isEnabled = true
        targets.append((position, position.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let seconds = event.positionTime
            return MainActor.assumeIsolated {
                guard let self, Self.current === self, let controller = self.controller else { return .noSuchContent }
                controller.seek(to: seconds)
                return .success
            }
        }))
    }

    private func add(_ command: MPRemoteCommand, _ action: @escaping (PlayerController) -> Void) {
        command.isEnabled = true
        targets.append((command, command.addTarget { [weak self] _ in
            MainActor.assumeIsolated {
                // With two player windows open, the one started last answers.
                guard let self, Self.current === self, let controller = self.controller else { return .noSuchContent }
                action(controller)
                return .success
            }
        }))
    }

    func update(title: String, subtitle: String?, position: Double, duration: Double, rate: Float, isPlaying: Bool) {
        guard Self.current === self else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position.isFinite ? max(position, 0) : 0,
            MPNowPlayingInfoPropertyPlaybackRate: Double(rate),
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
        ]
        if let subtitle { info[MPMediaItemPropertyArtist] = subtitle }
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = info
        center.playbackState = isPlaying ? .playing : .paused
        MPRemoteCommandCenter.shared().nextTrackCommand.isEnabled = controller?.nextEpisode != nil
    }

    func stop() {
        for (command, target) in targets { command.removeTarget(target) }
        targets = []
        Self.running.removeAll { $0.bridge == nil || $0.bridge === self }
        guard Self.current === self else { return }
        // A window still open takes Control Center and the media keys back, with what it plays.
        if let next = Self.running.last?.bridge, let controller = next.controller {
            Self.current = next
            controller.updateNowPlaying()
            return
        }
        Self.current = nil
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = nil
        center.playbackState = .stopped
    }
}
