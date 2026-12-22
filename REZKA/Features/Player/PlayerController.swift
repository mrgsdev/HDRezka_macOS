import AVFoundation
import Foundation
import Observation
import os

/// Plays one title in the player window: picks the stream and quality, shows WebVTT subtitles,
/// resumes where the viewer stopped, moves on to the next episode and syncs the position with the site.
/// Same rules as the Apple TV player. Also holds what the player's own controls show: where playback
/// is, what has loaded, the volume and the dubs.
@MainActor
@Observable
final class PlayerController {
    /// Offered in the player's settings panel and in the Playback menu.
    static let speedOptions: [Float] = [0.5, 1, 1.25, 1.5, 1.75, 2]

    private(set) var request: PlaybackRequest
    /// The dub the window was opened with, to tell the title's page when another one was picked here.
    @ObservationIgnored private let openedWith: Translator
    let player = AVPlayer()
    private(set) var stream: StreamInfo?
    private(set) var quality: StreamQuality?
    private(set) var subtitle: SubtitleTrack?
    private(set) var subtitleText: String?
    private(set) var isLoading = true
    private(set) var speed: Float = 1
    var errorMessage: String?
    /// The sum of the latest run of ← → jumps, shown over the video for a moment; nil hides it.
    private(set) var seekHint: Double?
    /// Playback has waited for data for more than a moment, e.g. after a jump to a part not loaded yet.
    private(set) var isBuffering = false
    /// How much of the video has loaded, in whole percent; nil until its length is known.
    /// The system controls don't show it.
    private(set) var loadedPercent: Int?
    /// What is left of the episode or film at the current speed, and the clock time it ends; nil until
    /// the video is ready, and for a teaser clip.
    private(set) var timeLeft: TimeLeft?
    /// The picture froze while the sound went on, and the video is loading again from where it stopped.
    private(set) var isRecovering = false
    /// The frozen picture, kept over the video while it loads again: the reload shows the film's first
    /// frame for a moment before it jumps back to where the picture stopped. Nil otherwise.
    private(set) var recoveryStill: CGImage?
    /// A few reloads in a row didn't bring the picture back: the note over the video says so until
    /// closed, another quality or the next episode.
    private(set) var showsRecoveryNote = false
    /// Where playback is, in seconds, moved four times a second while it plays; mid-jump, where the
    /// jump goes.
    private(set) var position: Double = 0
    /// The episode's or film's length in seconds; 0 until the video is ready.
    private(set) var duration: Double = 0
    /// Playing or waiting to play, as opposed to paused by the viewer.
    private(set) var isPlaying = false
    /// The stretches of the video loaded so far, as fractions of its length: after a jump ahead there
    /// are several, and the seek bar draws each.
    private(set) var loadedRanges: [ClosedRange<Double>] = []
    /// 0…1, kept between windows and launches.
    private(set) var volume: Float
    private(set) var isMuted: Bool
    /// Dubs found to have no video for the episode on screen, so the dub panel greys them out.
    private(set) var translatorsWithoutEpisode: Set<String> = []
    /// The dub being switched to, while its video is looked up.
    private(set) var pendingTranslator: Translator?
    /// A short message over the video, such as a dub that would not load; nil hides it.
    private(set) var notice: String?
    /// The video plays on a TV through AirPlay.
    private(set) var isAirPlayActive = false
    /// The picture's size, for its shape: the scale button shows only where it would take bars
    /// away. Zero until the video is ready.
    private(set) var videoSize: CGSize = .zero

    struct TimeLeft: Equatable {
        /// Real minutes left, rounded up: the last seconds still show one minute.
        let minutes: Int
        /// To the minute, so the toolbar changes once a minute, not with every tick.
        let endsAt: Date

        /// "12 мин", "1 ч 50 мин".
        var leftText: String {
            Duration.seconds(minutes * 60)
                .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(AppLanguage.locale))
        }

        /// "23:40", or "11:40 PM" in English.
        var endText: String {
            endsAt.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(AppLanguage.locale))
        }
    }
    /// Closes the window; set by the view.
    var onClose: (() -> Void)?

    private static let volumeKey = "playerVolume"
    private static let mutedKey = "playerMuted"

    @ObservationIgnored private var cues: [SubtitleCue] = []
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var loadedObservation: NSKeyValueObservation?
    @ObservationIgnored private var sizeObservation: NSKeyValueObservation?
    @ObservationIgnored private var waitingObservation: NSKeyValueObservation?
    @ObservationIgnored private var speedObservation: NSKeyValueObservation?
    @ObservationIgnored private var airPlayObservation: NSKeyValueObservation?
    @ObservationIgnored private var volumeObservation: NSKeyValueObservation?
    @ObservationIgnored private var mutedObservation: NSKeyValueObservation?
    @ObservationIgnored private var bufferingTask: Task<Void, Never>?
    /// Moves «закончится в» on while paused, when the time observer is quiet.
    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var subtitleTask: Task<Void, Never>?
    @ObservationIgnored private var remoteSaveTask: Task<Void, Never>?
    @ObservationIgnored private var translatorTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private let nowPlaying = NowPlayingBridge()
    /// When Now Playing last heard the position, to correct its own count now and then.
    @ObservationIgnored private var lastNowPlayingUpdate = Date.distantPast
    @ObservationIgnored private var pendingSeek: Double?
    /// Where the episode being looked up is to start; nil resumes from its saved place.
    @ObservationIgnored private var loadingStart: Double?
    @ObservationIgnored private var usingFallback = false
    /// The viewer wants it playing, as opposed to paused: a second server taking over goes by this, as
    /// the video that failed plays nothing either way.
    @ObservationIgnored private var wantsToPlay = true
    @ObservationIgnored private var lastLocalSave = Date.distantPast
    @ObservationIgnored private var lastRemoteSave = Date()
    @ObservationIgnored private var isStarted = false
    /// Where a jump in flight is headed, so quick presses add up instead of starting from the old time.
    @ObservationIgnored private var seekTarget: Double?
    @ObservationIgnored private var seekHintTask: Task<Void, Never>?
    @ObservationIgnored private var isTornDown = false
    /// Keeps the Mac and its screen from going to sleep while a video plays; nil while paused.
    @ObservationIgnored private var awakeActivity: NSObjectProtocol?
    @ObservationIgnored private var awakeOptions: ProcessInfo.ActivityOptions = []
    @ObservationIgnored private let watchdog = FrozenVideoWatchdog()
    /// When the picture was last brought back, to stop after a few tries in a row.
    @ObservationIgnored private var recoveries: [Date] = []
    /// Checks that found a new frame since the latest reload. A few in a row mean the picture runs again;
    /// one alone may be the last frame before the place the reload went to, shown after the jump.
    @ObservationIgnored private var framesSinceReload = 0
    /// No more reloads until another quality or episode: the server is too slow for now.
    @ObservationIgnored private var recoveryGaveUp = false
    /// Whether the window is on screen. Hidden or minimized, the frames aren't checked: nobody sees a
    /// frozen picture, and the system may not draw any while the sound plays on.
    @ObservationIgnored private var isVideoVisible = true

    private static let log = Logger(subsystem: "com.mrgsdev.hdrezkamac", category: "player")
    /// Tries within this many seconds count as in a row.
    private static let recoveryWindow: TimeInterval = 120
    private static let maxRecoveries = 3
    /// The last tick's position, to count what played since for «Итоги».
    @ObservationIgnored private var lastTickTime: Double?
    /// The achievements have heard that this episode or film played to the end.
    @ObservationIgnored private var finishNoted = false

    init(request: PlaybackRequest) {
        self.request = request
        openedWith = request.translator
        let defaults = UserDefaults.standard
        volume = defaults.object(forKey: Self.volumeKey) as? Float ?? 1
        isMuted = defaults.bool(forKey: Self.mutedKey)
    }

    /// Loads the stream and starts playback; called once the window appears. Not done in `init`:
    /// SwiftUI may build the view, and so a controller, more than once, and every extra one
    /// would play the episode in the background — the sound doubled.
    func start() {
        guard !isStarted, !isTornDown else { return }
        isStarted = true
        player.volume = volume
        player.isMuted = isMuted
        nowPlaying.start(for: self)
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time.seconds) }
        }
        waitingObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.timeControlChanged() }
            }
        }
        // Should anything set the speed straight on the player, the controls follow.
        speedObservation = player.observe(\.defaultRate, options: [.new]) { [weak self] player, _ in
            let rate = player.defaultRate
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, rate > 0, rate != self.speed else { return }
                    self.speed = rate
                    self.updateTimeLeft()
                    self.updateNowPlaying()
                }
            }
        }
        airPlayObservation = player.observe(\.isExternalPlaybackActive, options: [.initial, .new]) { [weak self] player, _ in
            let active = player.isExternalPlaybackActive
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.isAirPlayActive = active
                    self?.updateKeepAwake()
                }
            }
        }
        // The system player's own slider and mute button set these straight on the player: they are
        // kept and remembered all the same.
        volumeObservation = player.observe(\.volume, options: [.new]) { [weak self] player, _ in
            let volume = player.volume
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, !self.isTornDown, volume != self.volume else { return }
                    self.setVolume(volume)
                }
            }
        }
        mutedObservation = player.observe(\.isMuted, options: [.new]) { [weak self] player, _ in
            let muted = player.isMuted
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, !self.isTornDown, muted != self.isMuted else { return }
                    self.setMuted(muted)
                }
            }
        }
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard let self else { return }
                self.updateTimeLeft()
            }
        }
        load(startAt: request.startPosition)
        AchievementTracker.shared.noteStart()
    }

    // MARK: Titles

    var episodeLabel: String? {
        guard let seasonId = request.seasonId, let episodeId = request.episodeId else { return nil }
        let season = request.seasons.first { $0.id == seasonId }
        let episode = season?.episodes.first { $0.id == episodeId }
        return [season?.title ?? String(localized: "Сезон \(seasonId)"), episode?.title ?? String(localized: "Серия \(episodeId)"), request.translator.name].joined(separator: " · ")
    }

    /// The episode and dub. How much has loaded is in the toolbar, with the time left.
    var subtitleLine: String {
        episodeLabel ?? request.translator.name
    }

    /// "45 %" until all of the video has loaded; nil once it has.
    var loadedShare: String? {
        guard let loadedPercent, loadedPercent < 100 else { return nil }
        return (Double(loadedPercent) / 100).formatted(.percent.locale(AppLanguage.locale))
    }

    /// «Серия загружена на 45 %», in full for the time-left menu.
    var loadedLine: String? {
        guard let share = loadedShare else { return nil }
        if request.episodeId != nil { return String(localized: "Серия загружена на \(share)") }
        return switch request.kind {
        case .cartoon: String(localized: "Мультфильм загружен на \(share)")
        case .anime: String(localized: "Аниме загружено на \(share)")
        default: String(localized: "Фильм загружен на \(share)")
        }
    }

    // MARK: Loading

    private func load(startAt: Double?) {
        loadTask?.cancel()
        loadingStart = startAt
        finishNoted = false
        isLoading = true
        // The last episode's qualities and subtitles are not this one's: the panels wait for the new
        // list rather than offer a file of the episode before.
        stream = nil
        timeLeft = nil
        seekTarget = nil
        resetRecovery()
        // A track of the last episode still on its way is not this one's.
        subtitleTask?.cancel()
        cues = []
        subtitleText = nil

        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let stream = try await RezkaClient.shared.stream(
                    postId: request.postId,
                    translator: request.translator,
                    seasonId: request.seasonId,
                    episodeId: request.episodeId,
                    favs: request.favs
                )
                try Task.checkCancellation()
                guard let quality = QualityPreference.pick(from: stream.qualities, allowPremium: AuthSession.shared.isPremium) else {
                    throw RezkaError.noStreams
                }
                self.stream = stream
                play(quality, at: startAt ?? savedPosition())
                restoreSubtitle()
            } catch where error.isCancellation {
                // Another episode asked for, or the window closed: URLSession says so with its own
                // error, which is no failure to show.
            } catch {
                isLoading = false
                AuthSession.shared.handle(error)
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Starts `quality` at `position`. Paused, another quality or dub stays paused on its first
    /// frame there: only a new episode, a reload of a frozen picture and the start play by themselves.
    private func play(_ quality: StreamQuality, at position: Double, fallback: Bool = false, autoplay: Bool = true) {
        self.quality = quality
        usingFallback = fallback
        wantsToPlay = autoplay
        pendingSeek = position > 1 ? position : nil
        self.position = position
        loadedRanges = []

        let item = AVPlayerItem(url: fallback ? (quality.fallbackURL ?? quality.url) : quality.url)
        loadedPercent = nil
        watchdog.attach(to: item)
        observe(item)
        player.replaceCurrentItem(with: item)
        player.defaultRate = speed
        if autoplay { player.play() }
    }

    private func observe(_ item: AVPlayerItem) {
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.statusChanged(item) }
            }
        }
        loadedObservation = item.observe(\.loadedTimeRanges, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.updateLoaded() }
            }
        }
        sizeObservation = item.observe(\.presentationSize, options: [.new]) { [weak self] item, _ in
            let size = item.presentationSize
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    // A new item starts at zero; the last known shape stays until it has its own.
                    guard let self, size.width > 0, size.height > 0, size != self.videoSize else { return }
                    self.videoSize = size
                }
            }
        }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.itemDidFinish() }
        }
    }

    private func statusChanged(_ item: AVPlayerItem) {
        guard item === player.currentItem else { return }
        switch item.status {
        case .readyToPlay:
            isLoading = false
            duration = currentDuration
            if let pendingSeek {
                self.pendingSeek = nil
                // Until the jump lands, the seek bar, the time left and a save go by where it is
                // headed: the item reports 0:00 meanwhile.
                seekTarget = pendingSeek
                player.seek(to: CMTime(seconds: pendingSeek, preferredTimescale: 600)) { [weak self] _ in
                    Task { @MainActor in
                        guard let self else { return }
                        if self.seekTarget == pendingSeek { self.seekTarget = nil }
                        self.updateNowPlaying()
                    }
                }
            }
            updateTimeLeft()
            updateNowPlaying()
        case .failed:
            endRecovery()
            if !usingFallback, let quality, quality.fallbackURL != nil {
                play(quality, at: pendingSeek ?? currentPosition, fallback: true, autoplay: wantsToPlay)
            } else {
                isLoading = false
                errorMessage = (item.error ?? RezkaError.noStreams).localizedDescription
            }
        default:
            break
        }
    }

    /// All loaded stretches together: after a jump ahead there are several.
    private func updateLoaded() {
        let duration = currentDuration
        guard duration > 0, let item = player.currentItem else { return }
        let ranges = item.loadedTimeRanges.map(\.timeRangeValue)
            .filter { $0.start.seconds.isFinite && $0.duration.seconds.isFinite && $0.duration.seconds > 0 }
        let seconds = ranges.map(\.duration.seconds).reduce(0, +)
        // The last fraction of a second is often never reported as loaded.
        let percent = seconds >= duration - 1 ? 100 : min(Int(seconds / duration * 100), 99)
        if percent != loadedPercent { loadedPercent = percent }
        // To a thousandth of the length: finer than the seek bar can draw, and it redraws less often.
        let fractions = ranges.map { range -> ClosedRange<Double> in
            let start = (range.start.seconds / duration * 1000).rounded(.down) / 1000
            let end = ((range.start.seconds + range.duration.seconds) / duration * 1000).rounded(.up) / 1000
            return max(start, 0)...min(max(end, start), 1)
        }
        if fractions != loadedRanges { loadedRanges = fractions }
    }

    private func itemDidFinish() {
        // The video of the episode before, while the next one is looked up.
        guard stream != nil else { return }
        guard !isPreviewClip else {
            // A premium-quality teaser ended: keep the episode unwatched.
            onClose?()
            return
        }
        recordProgress(force: true, finished: true)
        if nextEpisode != nil {
            playNext()
        } else {
            onClose?()
        }
    }

    // MARK: Playback

    /// Space, a click on the video, the play button and the media key.
    func togglePlayPause() {
        // Nor the last episode's video while the next one is looked up: that one plays by itself.
        guard player.currentItem != nil, stream != nil, !isTornDown else { return }
        if player.timeControlStatus == .paused {
            // `play()` resumes at `defaultRate`, the chosen speed.
            wantsToPlay = true
            player.play()
        } else {
            wantsToPlay = false
            player.pause()
        }
    }

    func setPlaying(_ playing: Bool) {
        guard playing != (player.timeControlStatus != .paused) else { return }
        togglePlayPause()
    }

    // MARK: Jumps

    /// ← and → in the player: moves by `seconds` within the episode and adds the run up on screen.
    func seek(by seconds: Double) {
        guard jump(to: (seekTarget ?? pendingSeek ?? currentPosition) + seconds) else { return }
        seekHint = (seekHint ?? 0) + seconds
        seekHintTask?.cancel()
        seekHintTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            self?.seekHint = nil
        }
    }

    /// A click or a drag on the seek bar: straight to that second, without the hint the arrows show.
    func seek(to seconds: Double) {
        jump(to: seconds)
    }

    /// Starts a jump, or, while another quality or dub of the video loads, moves the place it is to
    /// start from. Before the length is known there is nowhere to jump.
    /// Quick jumps add up from where the last one is headed, not from where the picture still is.
    @discardableResult
    private func jump(to seconds: Double) -> Bool {
        guard stream != nil, let item = player.currentItem, item.status != .failed else { return false }
        guard item.status == .readyToPlay, pendingSeek == nil else {
            guard duration > 0 else { return false }
            let target = min(max(seconds, 0), duration - 1)
            pendingSeek = target
            position = target
            updateTimeLeft()
            return true
        }
        watchdog.reset()
        let end = currentDuration > 0 ? currentDuration - 1 : .greatestFiniteMagnitude
        let target = min(max(seconds, 0), end)
        seekTarget = target
        position = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.seekTarget == target { self.seekTarget = nil }
                self.updateNowPlaying()
            }
        }
        updateTimeLeft()
        return true
    }

    // MARK: Sound

    /// The slider. Dragged with the sound off, it brings the sound back at the level set.
    func setVolume(_ value: Float) {
        storeVolume(value)
        if isMuted, volume > 0 { setMuted(false) }
    }

    /// ↑ and ↓. Up with the sound off brings it back from where it was, a step louder, as the system's
    /// volume does; down only makes it quieter and leaves the sound off.
    func changeVolume(by step: Float) {
        storeVolume(volume + step)
        if isMuted, step > 0 { setMuted(false) }
    }

    private func storeVolume(_ value: Float) {
        volume = min(max(value, 0), 1)
        player.volume = volume
        UserDefaults.standard.set(volume, forKey: Self.volumeKey)
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        player.isMuted = muted
        UserDefaults.standard.set(muted, forKey: Self.mutedKey)
    }

    // MARK: Buffering

    /// Shows the loading badge once playback has waited half a second for data: after a jump to a part
    /// not loaded yet the video otherwise just looks frozen. Shorter waits show nothing.
    private func timeControlChanged() {
        guard !isTornDown else { return }
        // Paused, waiting or started again, possibly after a jump on the timeline: the frames start over.
        watchdog.reset()
        let playing = player.timeControlStatus != .paused
        if playing != isPlaying {
            isPlaying = playing
            updateNowPlaying()
            updateKeepAwake()
        }
        guard player.timeControlStatus == .waitingToPlayAtSpecifiedRate, player.currentItem != nil else {
            bufferingTask?.cancel()
            bufferingTask = nil
            isBuffering = false
            return
        }
        guard bufferingTask == nil else { return }
        bufferingTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.isBuffering = true
        }
    }

    // MARK: Menus

    var sortedQualities: [StreamQuality] {
        (stream?.qualities ?? []).sorted { $0.rank > $1.rank }
    }

    /// Without Premium a premium quality plays a teaser of a minute, then the window closes. The one
    /// playing stays open to choice: it plays only when there is nothing else.
    func isLocked(_ option: StreamQuality) -> Bool {
        option.isPremium && !AuthSession.shared.isPremium && option != quality
    }

    func switchQuality(_ option: StreamQuality) {
        guard option != quality, !isLocked(option) else { return }
        resetRecovery()
        QualityPreference.current = option.label
        play(option, at: seekTarget ?? currentPosition, autoplay: isPlaying)
    }

    /// `defaultRate` is what `play()` resumes at, so the speed survives pausing and the next episode.
    func setSpeed(_ rate: Float) {
        speed = rate
        player.defaultRate = rate
        if player.rate != 0 { player.rate = rate }
        updateTimeLeft()
        updateNowPlaying()
    }

    static func speedLabel(_ rate: Float) -> String {
        rate == 1 ? String(localized: "Обычная") : rate.formatted(.number.locale(AppLanguage.locale)) + "×"
    }

    private func restoreSubtitle() {
        let track = SubtitlePreference.current.flatMap { label in stream?.subtitles.first { $0.label == label } }
        selectSubtitle(track, remember: false)
    }

    func selectSubtitle(_ track: SubtitleTrack?, remember: Bool = true) {
        subtitle = track
        cues = []
        subtitleText = nil
        if remember { SubtitlePreference.current = track?.label }

        subtitleTask?.cancel()
        guard let track else { return }
        subtitleTask = Task { [weak self] in
            guard let text = try? await RezkaClient.shared.downloadText(track.url) else { return }
            let cues = WebVTT.parse(text)
            guard let self, !Task.isCancelled, subtitle == track else { return }
            self.cues = cues
            refreshSubtitleText()
        }
    }

    /// The lines for where playback is, without waiting for a tick: paused, none comes.
    private func refreshSubtitleText() {
        showLines(at: seekTarget ?? pendingSeek ?? currentPosition)
    }

    private func showLines(at time: Double) {
        let text = WebVTT.text(at: time - subtitleShift, in: cues)
        if text != subtitleText { subtitleText = text }
    }

    /// Seconds the subtitles come later than their file says, below zero earlier.
    var subtitleShift: Double { subtitle == nil ? 0 : SubtitleLook.shared.shift(for: shiftKey) }

    var canShiftSubtitles: Bool { subtitle != nil }

    /// Kept for the title and the dub: another dub may be of another cut, while the files of one are
    /// late by the same in every language and every episode.
    private var shiftKey: String { "\(request.postId)/\(request.translator.id)" }

    /// `showsNotice` says over the video how far they are now, where nothing else shows it.
    func shiftSubtitles(by seconds: Double, showsNotice: Bool = true) {
        changeSubtitleShift(showsNotice: showsNotice) { $0 + seconds }
    }

    func resetSubtitleShift(showsNotice: Bool = true) {
        changeSubtitleShift(showsNotice: showsNotice) { _ in 0 }
    }

    private func changeSubtitleShift(showsNotice: Bool, _ change: (Double) -> Double) {
        guard canShiftSubtitles else { return }
        SubtitleLook.shared.setShift(change(subtitleShift), for: shiftKey)
        refreshSubtitleText()
        guard showsNotice else { return }
        show(notice: SubtitleLook.shiftText(subtitleShift).map { String(localized: "Субтитры \($0)") } ?? String(localized: "Субтитры без сдвига"))
    }

    // MARK: Progress

    /// Where the episode on screen is. 0 while the next one is looked up: the video still in the player
    /// is the one before, and its place and length are not this one's. It stays there rather than being
    /// taken out, so picture in picture goes on into the next episode.
    private var currentPosition: Double {
        guard stream != nil else { return 0 }
        let seconds = player.currentTime().seconds
        return seconds.isFinite ? seconds : 0
    }

    private var currentDuration: Double {
        guard stream != nil else { return 0 }
        let seconds = player.currentItem?.duration.seconds ?? 0
        return seconds.isFinite ? seconds : 0
    }

    private func tick(_ time: Double) {
        guard stream != nil else { return }
        if time.isFinite, seekTarget == nil, pendingSeek == nil, !isRecovering, time != position { position = time }
        // Another quality or dub of the same episode has no length until it is ready: the old one
        // stays meanwhile. The next episode sets it to 0 itself.
        if currentDuration > 0, duration != currentDuration, !isRecovering { duration = currentDuration }
        if Date().timeIntervalSince(lastNowPlayingUpdate) > 15 { updateNowPlaying() }
        if !cues.isEmpty { showLines(at: time) }
        if Date().timeIntervalSince(lastLocalSave) > 5 { recordProgress() }
        countWatched(upTo: time)
        updateTimeLeft()
        watchFrames()
    }

    // MARK: Frozen picture

    /// Checks the frames while the video plays; see `FrozenVideoWatchdog`. Paused, waiting for data,
    /// mid-jump or loading, there is nothing to check and the count starts over.
    private func watchFrames() {
        guard FrozenVideoRecovery.isEnabled, isVideoVisible, !recoveryGaveUp, !isTornDown, !isLoading, !isPreviewClip,
              pendingSeek == nil, seekTarget == nil,
              player.timeControlStatus == .playing, player.currentItem?.status == .readyToPlay
        else {
            watchdog.reset()
            return
        }
        switch watchdog.check() {
        case .frame:
            // Back once frames keep coming, wherever the reload landed: the jump may have gone to the
            // keyframe a few seconds before the place asked for.
            if isRecovering {
                framesSinceReload += 1
                if framesSinceReload >= 3 { endRecovery() }
            }
        case .waiting:
            break
        case let .frozen(stoppedAt):
            recover(stoppedAt: stoppedAt)
        }
    }

    /// The picture froze while the sound went on: loads the video again, in this window, from where the
    /// picture stopped, so the seconds heard over the still are seen too. Speed, dub and subtitles stay.
    /// The second try in a row goes to the other server when the site gave two; after three within two
    /// minutes it stops and says so, rather than reloading over and over.
    private func recover(stoppedAt: Double?) {
        guard let quality else { return }
        let position = stoppedAt ?? max(currentPosition - FrozenVideoWatchdog.threshold * Double(speed), 0)
        // Some files end their picture a moment before the sound: nothing to bring back there.
        guard currentDuration - position > FrozenVideoWatchdog.threshold * Double(speed) + 2 else { return }
        let now = Date()
        recoveries = recoveries.filter { now.timeIntervalSince($0) < Self.recoveryWindow } + [now]
        guard recoveries.count <= Self.maxRecoveries else {
            Self.log.error("Picture frozen at \(position, privacy: .public) s again after \(Self.maxRecoveries) reloads; giving up")
            endRecovery()
            recoveryGaveUp = true
            showsRecoveryNote = true
            return
        }
        let fallback = recoveries.count >= 2 && quality.fallbackURL != nil ? !usingFallback : usingFallback
        Self.log.notice("Picture frozen at \(position, privacy: .public) s; reloading, try \(self.recoveries.count), \(fallback ? "fallback" : "main", privacy: .public) server")
        // The same still for every try in a row: it is what the viewer last saw.
        if recoveryStill == nil { recoveryStill = watchdog.stillImage() }
        isRecovering = true
        framesSinceReload = 0
        play(quality, at: position, fallback: fallback)
    }

    /// From the player view, as the window comes on screen or leaves it. Back on screen, the count starts
    /// over: the frames may take a moment.
    func setVideoVisible(_ visible: Bool) {
        guard visible != isVideoVisible else { return }
        isVideoVisible = visible
        watchdog.reset()
    }

    /// The note over the video after reloads didn't help, closed by its button. No reloads start again
    /// until another quality or episode.
    func dismissRecoveryNote() {
        showsRecoveryNote = false
    }

    private func endRecovery() {
        isRecovering = false
        recoveryStill = nil
    }

    private func resetRecovery() {
        endRecovery()
        showsRecoveryNote = false
        recoveryGaveUp = false
        recoveries = []
    }

    /// The rest of the video divided by the speed: at 2× an hour left takes half an hour. Paused, it is
    /// what is left once playback resumes, so the end moves on with the clock.
    private func updateTimeLeft() {
        // Kept as it was while the video reloads: the new item has no length yet.
        guard !isRecovering else { return }
        // Another quality or dub of the episode has no length of its own until it is ready.
        let duration = currentDuration > 0 ? currentDuration : self.duration
        // Mid-jump, from where the arrows are taking it rather than where the picture still is.
        let position = seekTarget ?? pendingSeek ?? currentPosition
        let left = max(duration - position, 0) / Double(max(speed, 0.1))
        guard !isTornDown, !isLoading, duration > 0, !isPreviewClip, left >= 1 else {
            if timeLeft != nil { timeLeft = nil }
            return
        }
        let end = Date().addingTimeInterval(left).timeIntervalSinceReferenceDate
        let value = TimeLeft(
            minutes: Int((left / 60).rounded(.up)),
            endsAt: Date(timeIntervalSinceReferenceDate: (end / 60).rounded(.down) * 60)
        )
        if value != timeLeft { timeLeft = value }
    }

    /// Adds the video that played since the last tick; a jump or a pause adds nothing.
    private func countWatched(upTo time: Double) {
        defer { lastTickTime = time }
        guard let last = lastTickTime, player.timeControlStatus == .playing, pendingSeek == nil, !isPreviewClip else { return }
        let played = time - last
        guard played > 0, played < 1.5 * Double(max(player.rate, 1)) else { return }
        WatchStats.shared.add(played, postId: request.postId, title: WatchStats.Title(
            name: request.title,
            kind: request.kind ?? .unknown,
            genres: request.genres ?? WatchStats.shared.titles[request.postId]?.genres ?? [],
            posterURL: request.posterURL,
            path: request.path ?? WatchStats.shared.titles[request.postId]?.path,
            countries: request.countries ?? WatchStats.shared.titles[request.postId]?.countries,
            year: request.year ?? WatchStats.shared.titles[request.postId]?.year
        ), dub: request.translator.name)
    }

    private func savedPosition() -> Double {
        guard let entry = WatchProgressStore.shared.entry(postId: request.postId, seasonId: request.seasonId, episodeId: request.episodeId),
              !entry.isFinished, entry.position > 15 else { return 0 }
        return max(entry.position - 3, 0)
    }

    /// Clips under 3 minutes are teasers (e.g. premium quality on a free account), not the episode.
    private var isPreviewClip: Bool {
        currentDuration > 0 && currentDuration < 180
    }

    private func recordProgress(force: Bool = false, finished: Bool = false) {
        let duration = currentDuration
        guard duration > 0, pendingSeek == nil, !isPreviewClip else { return }
        let position = finished ? duration : seekTarget ?? currentPosition
        guard position > 0 else { return }
        lastLocalSave = Date()

        WatchProgressStore.shared.update(.init(
            postId: request.postId,
            translatorId: request.translator.id,
            seasonId: request.seasonId,
            episodeId: request.episodeId,
            position: position,
            duration: duration,
            updatedAt: Date()
        ), persistNow: force)
        // As far as «finished» goes for saved positions: the credits need not run out.
        if position >= duration * 0.92, !finishNoted {
            finishNoted = true
            AchievementTracker.shared.noteFinished(request)
        }
        AchievementTracker.shared.noteWatching()

        if force || Date().timeIntervalSince(lastRemoteSave) > 60 {
            lastRemoteSave = Date()
            let request = request
            remoteSaveTask = Task {
                await RezkaClient.shared.saveProgress(
                    postId: request.postId,
                    translatorId: request.translator.id,
                    seasonId: request.seasonId,
                    episodeId: request.episodeId,
                    position: position,
                    duration: duration
                )
            }
        }
    }

    // MARK: Episodes

    var nextEpisode: Episode? {
        guard let seasonId = request.seasonId, let episodeId = request.episodeId else { return nil }
        let all = request.seasons.flatMap(\.episodes)
        guard let index = all.firstIndex(where: { $0.seasonId == seasonId && $0.id == episodeId }), index + 1 < all.count else { return nil }
        return all[index + 1]
    }

    func playNext() {
        guard let next = nextEpisode else { return }
        recordProgress(force: true)
        translatorTask?.cancel()
        pendingTranslator = nil
        translatorsWithoutEpisode = []
        request.seasonId = next.seasonId
        request.episodeId = next.id
        player.pause()
        position = 0
        duration = 0
        loadedRanges = []
        load(startAt: nil)
        updateNowPlaying()
    }

    /// "Серия 2", or "Сезон 2, Серия 1" when the next one starts a season.
    var nextEpisodeTitle: String? {
        guard let next = nextEpisode else { return nil }
        guard next.seasonId != request.seasonId else { return next.title }
        let season = request.seasons.first { $0.id == next.seasonId }?.title ?? String(localized: "Сезон \(next.seasonId)")
        return "\(season), \(next.title)"
    }

    // MARK: Dubs

    /// Every dub of the title; only the one playing when the window was opened without the list.
    var translators: [Translator] {
        guard let all = request.translators, !all.isEmpty else { return [request.translator] }
        return all
    }

    /// Plays the same episode or film in another dub, from where it is now, at the same speed and
    /// with the same subtitles. For a series, the dub's episodes are looked up first: should it lack
    /// this one, it is greyed out in the panel and the dub on screen plays on. A failure says so and
    /// changes nothing either.
    func switchTranslator(_ translator: Translator) {
        guard translator != request.translator, !isTornDown else { return }
        translatorTask?.cancel()
        pendingTranslator = translator
        let request = request
        translatorTask = Task { [weak self] in
            do {
                var seasons = request.seasons
                if let seasonId = request.seasonId, let episodeId = request.episodeId {
                    seasons = try await RezkaClient.shared.seasons(postId: request.postId, translatorId: translator.id, favs: request.favs)
                    try Task.checkCancellation()
                    let hasEpisode = seasons.contains { $0.id == seasonId && $0.episodes.contains { $0.id == episodeId } }
                    guard hasEpisode else {
                        self?.translatorsWithoutEpisode.insert(translator.id)
                        self?.pendingTranslator = nil
                        return
                    }
                }
                let stream = try await RezkaClient.shared.stream(
                    postId: request.postId,
                    translator: translator,
                    seasonId: request.seasonId,
                    episodeId: request.episodeId,
                    favs: request.favs
                )
                try Task.checkCancellation()
                guard let self, !self.isTornDown else { return }
                // The same quality when the dub has it, else as at the start.
                guard let quality = stream.qualities.first(where: { $0.label == self.quality?.label && (!$0.isPremium || AuthSession.shared.isPremium) })
                    ?? QualityPreference.pick(from: stream.qualities, allowPremium: AuthSession.shared.isPremium)
                else { throw RezkaError.noStreams }
                // While the episode is still being looked up, at the start or after «Следующая серия»,
                // nothing plays yet: the new dub starts where that one was going to, and plays.
                let isStarting = self.stream == nil
                // From where it is headed when it is still on its way to the place it resumes at.
                let position = isStarting
                    ? self.loadingStart ?? self.savedPosition()
                    : self.pendingSeek ?? self.seekTarget ?? self.currentPosition
                // Paused stays paused.
                let autoplay = self.isPlaying || isStarting
                // The old dub's place is saved under it before the new one takes over.
                self.recordProgress(force: true)
                // An episode still loading in the old dub would replace the new one when it came.
                self.loadTask?.cancel()
                self.request.translator = translator
                self.request.seasons = seasons
                self.stream = stream
                self.pendingTranslator = nil
                self.resetRecovery()
                self.play(quality, at: position, autoplay: autoplay)
                self.restoreSubtitle()
                self.updateNowPlaying()
            } catch where error.isCancellation {
            } catch {
                guard let self else { return }
                self.pendingTranslator = nil
                AuthSession.shared.handle(error)
                self.show(notice: String(localized: "Не удалось включить озвучку «\(translator.name)»"))
            }
        }
    }

    private func show(notice: String) {
        self.notice = notice
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    // MARK: Now Playing

    /// Tells the system what plays, for Control Center and the media keys, as the system player did.
    /// It counts the seconds on from the rate itself, so this is needed only when something changes,
    /// or when this window takes over again from another player window that closed.
    func updateNowPlaying() {
        guard !isTornDown else { return }
        lastNowPlayingUpdate = Date()
        nowPlaying.update(
            title: request.title,
            subtitle: episodeLabel,
            position: seekTarget ?? pendingSeek ?? currentPosition,
            duration: currentDuration,
            rate: player.timeControlStatus == .playing ? speed : 0,
            isPlaying: player.timeControlStatus != .paused
        )
    }

    // MARK: Teardown

    /// Saves the final position and stops playback when the window closes.
    func finish() {
        guard !isTornDown else { return }
        isTornDown = true
        recordProgress(force: true)
        // Once the final position reaches the site, let "continue watching" refresh.
        let save = remoteSaveTask
        if request.translator != openedWith {
            NotificationCenter.default.post(name: .dubChangedInPlayer, object: nil, userInfo: ["postId": request.postId, "translatorId": request.translator.id])
        }
        Task {
            await save?.value
            NotificationCenter.default.post(name: .watchHistoryChanged, object: nil)
        }
        loadTask?.cancel()
        subtitleTask?.cancel()
        translatorTask?.cancel()
        noticeTask?.cancel()
        nowPlaying.stop()
        seekHintTask?.cancel()
        bufferingTask?.cancel()
        clockTask?.cancel()
        waitingObservation = nil
        speedObservation = nil
        airPlayObservation = nil
        volumeObservation = nil
        mutedObservation = nil
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        statusObservation = nil
        loadedObservation = nil
        sizeObservation = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        updateKeepAwake()
    }

    /// Nobody touches the Mac through a film, so without this it dims and goes to sleep mid-scene.
    /// While the video plays on a TV over AirPlay only the Mac has to stay awake, not its screen.
    /// Paused, or with the window closed, the Mac sleeps as it likes again.
    private func updateKeepAwake() {
        var options: ProcessInfo.ActivityOptions = []
        if isPlaying, !isTornDown {
            options = isAirPlayActive ? [.idleSystemSleepDisabled] : [.idleDisplaySleepDisabled, .idleSystemSleepDisabled]
        }
        guard options != awakeOptions else { return }
        if let awakeActivity { ProcessInfo.processInfo.endActivity(awakeActivity) }
        awakeActivity = options.isEmpty ? nil : ProcessInfo.processInfo.beginActivity(options: options, reason: "Video playback")
        awakeOptions = options
    }
}
