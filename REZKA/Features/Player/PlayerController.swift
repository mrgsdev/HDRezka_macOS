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
    let player: AVPlayer = JumpNotingPlayer()
    private(set) var stream: StreamInfo?
    private(set) var quality: StreamQuality?
    /// The dub's own tracks and, as they are found, those of the title's other dubs.
    private(set) var subtitleTracks: [SubtitleTrack] = []
    /// The other dubs are still being asked for theirs: the list may grow.
    private(set) var isLookingForSubtitles = false
    private(set) var subtitle: SubtitleTrack?
    private(set) var subtitleText: String?
    /// At the top of the picture at the same time as the first, in another language: to learn it.
    private(set) var secondSubtitle: SubtitleTrack?
    private(set) var secondSubtitleText: String?
    /// The tracks as they were when a menu opened; nil while none is open.
    private var heldSubtitleTracks: [SubtitleTrack]?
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
    @ObservationIgnored private var brokenObserver: NSObjectProtocol?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var loadedObservation: NSKeyValueObservation?
    @ObservationIgnored private var sizeObservation: NSKeyValueObservation?
    @ObservationIgnored private var lengthObservation: NSKeyValueObservation?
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
    @ObservationIgnored private var secondSubtitleTask: Task<Void, Never>?
    @ObservationIgnored private var secondCues: [SubtitleCue] = []
    @ObservationIgnored private var moreSubtitlesTask: Task<Void, Never>?
    /// What the site has with each dub for this episode, kept so that changing dubs asks for nothing twice.
    @ObservationIgnored private var subtitlesByDub: [Translator: [SubtitleTrack]] = [:]
    /// Dubs without an episode of this season: they aren't asked again in the next ones. One that has it
    /// without subtitles is: forced ones come only with an episode that needs them.
    @ObservationIgnored private var dubsBehind: Set<Translator> = []
    /// How many lines there are in the files read so far.
    @ObservationIgnored private var linesByFile: [URL: Int] = [:]
    /// Files that didn't load, until they do.
    @ObservationIgnored private var unreadFiles: Set<URL> = []
    /// Where a file in the list came from.
    @ObservationIgnored private var dubByFile: [URL: Translator] = [:]
    /// Subtitle files of this episode, read or on their way.
    @ObservationIgnored private var cuesByFile: [URL: Task<[SubtitleCue]?, Never>] = [:]
    /// The tracks last picked, by `id`. Remembered for the next title too.
    @ObservationIgnored private var subtitleChoice = SubtitlePreference.current
    @ObservationIgnored private var secondSubtitleChoice = SubtitlePreference.second
    @ObservationIgnored private var remoteSaveTask: Task<Void, Never>?
    @ObservationIgnored private var translatorTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private let nowPlaying = NowPlayingBridge()
    /// When Now Playing last heard the position, to correct its own count now and then.
    @ObservationIgnored private var lastNowPlayingUpdate = Date.distantPast
    @ObservationIgnored private var pendingSeek: Double?
    /// Where the episode being looked up is to start; nil resumes from its saved place.
    @ObservationIgnored private var loadingStart: Double?
    /// Which of the quality's links plays; see `StreamQuality.sources`.
    @ObservationIgnored private var sourceIndex = 0
    /// «Формат видео» as it was when this video started: its other links and reloads keep to it.
    @ObservationIgnored private var format = VideoFormat.current
    /// Goes from HLS to the plain file when it has to; see `watchWaiting` and `leaveHLS`.
    @ObservationIgnored private var waitTask: Task<Void, Never>?
    /// HLS can't go on, and the plain file is yet to take over.
    @ObservationIgnored private var isLeavingHLS = false
    /// The most that a video in HLS has said it lasts; see `lengthChanged`.
    @ObservationIgnored private var fullLength: Double = 0
    private var playsHLS: Bool { format == .hls && sourceIndex == 0 && quality?.hlsURL != nil }
    /// The viewer wants it playing, as opposed to paused: a second server taking over goes by this, as
    /// the video that failed plays nothing either way.
    @ObservationIgnored private var wantsToPlay = true
    @ObservationIgnored private var rateObserver: NSObjectProtocol?
    @ObservationIgnored private var lastLocalSave = Date.distantPast
    @ObservationIgnored private var lastRemoteSave = Date()
    @ObservationIgnored private var isStarted = false
    /// Where a jump in flight is headed, so quick presses add up instead of starting from the old time.
    @ObservationIgnored private var seekTarget: Double? {
        didSet { if seekTarget != nil { playedTo = nil } }
    }
    /// How far the video has come by playing, with no jump since; see `startsOver`.
    @ObservationIgnored private var playedTo: Double?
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
        // The system player's own buttons and picture in picture pause and play straight on the player.
        // Stopping by itself, for want of video, is no wish of the viewer's.
        rateObserver = NotificationCenter.default.addObserver(forName: AVPlayer.rateDidChangeNotification, object: player, queue: .main) { [weak self] note in
            guard note.userInfo?[AVPlayer.rateDidChangeReasonKey] as? AVPlayer.RateDidChangeReason == .setRateCalled else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                self.wantsToPlay = self.player.rate != 0
            }
        }
        // So does the system player's timeline: its jumps count as the controls' own.
        (player as? JumpNotingPlayer)?.onJump = { [weak self] target, isOver in
            guard let self, stream != nil, pendingSeek == nil, !isTornDown else { return }
            if !isOver {
                watchdog.reset()
                seekTarget = target
                position = target
            } else if seekTarget == target {
                seekTarget = nil
                updateNowPlaying()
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
        waitTask?.cancel()
        isLeavingHLS = false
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
        secondSubtitleTask?.cancel()
        moreSubtitlesTask?.cancel()
        isLookingForSubtitles = false
        subtitleTracks = []
        subtitlesByDub = [:]
        cuesByFile = [:]
        linesByFile = [:]
        unreadFiles = []
        dubByFile = [:]
        cues = []
        subtitleText = nil
        secondCues = []
        secondSubtitleText = nil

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
                showSubtitles(of: stream)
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
    /// `source` is the link to go on with when the same video loads again; nil starts from the first,
    /// in the format chosen in Settings by now.
    private func play(_ quality: StreamQuality, at position: Double, source: Int? = nil, autoplay: Bool = true) {
        waitTask?.cancel()
        isLeavingHLS = false
        self.quality = quality
        if source == nil { format = .current }
        sourceIndex = source ?? 0
        wantsToPlay = autoplay
        pendingSeek = position > 1 ? position : nil
        playedTo = nil
        self.position = position
        loadedRanges = []

        let item = AVPlayerItem(url: quality.sources(format)[sourceIndex])
        loadedPercent = nil
        watchdog.attach(to: item)
        observe(item)
        player.replaceCurrentItem(with: item)
        player.defaultRate = speed
        if autoplay { player.play() }
        watchWaiting()
    }

    /// A server may sit on a piece of HLS without an error: AVPlayer never asks for it again and waits
    /// for good. After 20 seconds with nothing new loaded the plain file takes over from the same place.
    /// Without a network HLS waits as the plain file does, and has 20 seconds more once it is back.
    private func watchWaiting() {
        guard !isLeavingHLS else { return }
        waitTask?.cancel()
        guard playsHLS, stream != nil, !isTornDown, player.timeControlStatus == .waitingToPlayAtSpecifiedRate else { return }
        waitTask = Task { [weak self] in
            while !Task.isCancelled {
                // Not counting the time the Mac sleeps.
                try? await Task.sleep(for: .seconds(20), clock: .suspending)
                guard !Task.isCancelled else { return }
                if await self?.playPlainFile(because: "HLS gave nothing for 20 s") != false { return }
                repeat {
                    try? await Task.sleep(for: .seconds(5))
                    guard !Task.isCancelled else { return }
                } while await self?.answeringSource() == nil
            }
        }
    }

    /// Pieces of HLS that the server refuses, AVPlayer leaves out without an error: the video only gets
    /// shorter and soon "ends" in the middle, which would count it as watched and go on to the next
    /// episode. The plain file takes over as soon as that begins.
    private func lengthChanged(_ length: Double, of item: AVPlayerItem) {
        guard item === player.currentItem, playsHLS, length.isFinite else { return }
        fullLength = max(fullLength, length)
        guard fullLength - length > 2 else { return }
        leaveHLS(because: "HLS lost \(fullLength - length) s of the video")
    }

    /// A piece refused as forbidden or as asked for too often (401, 403, 429), AVPlayer neither leaves out
    /// nor waits for: it plays the last one it has over and over, for good. Seen by the time going back
    /// without a jump, from where nothing more has loaded.
    private func startsOver(at time: Double) -> Bool {
        guard playsHLS, let playedTo, time < playedTo - 1, let item = player.currentItem else { return false }
        return !item.loadedTimeRanges.map(\.timeRangeValue).contains {
            $0.start.seconds <= playedTo && $0.end.seconds > playedTo + 2
        }
    }

    /// HLS can't go on. What it has loaded plays while a server with the plain file is looked for, which
    /// takes a moment, or as long as there is no network.
    private func leaveHLS(because reason: String) {
        guard playsHLS, stream != nil, !isTornDown, !isLeavingHLS else { return }
        isLeavingHLS = true
        waitTask?.cancel()
        waitTask = Task { [weak self] in
            while !Task.isCancelled {
                if await self?.playPlainFile(because: reason) != false { return }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    /// Goes on with the plain file from the same place. False when no server answers.
    private func playPlainFile(because reason: String) async -> Bool {
        guard let source = await answeringSource() else { return false }
        guard !Task.isCancelled, let quality else { return true }
        Self.log.error("\(reason, privacy: .public); playing the plain file, source \(source)")
        play(quality, at: position, source: source, autoplay: wantsToPlay)
        return true
    }

    /// The first of the links behind HLS whose server answers. A refusal counts too, unless another link
    /// may still give the video: it is for the player to deal with. Nil most likely means that there is
    /// no network. The second link is asked when the first fails or says nothing for 5 seconds.
    private func answeringSource() async -> Int? {
        guard let quality else { return nil }
        var links = Array(quality.sources(format).enumerated().dropFirst().reversed())
        return await withTaskGroup(of: (index: Int, answer: LinkAnswer).self) { group in
            var asked: Set<Int> = []
            var refused: Int?
            func askNext() {
                guard let (index, url) = links.popLast() else { return }
                asked.insert(index)
                group.addTask { (index, await Self.ask(url)) }
                guard !links.isEmpty else { return }
                group.addTask {
                    try? await Task.sleep(for: .seconds(5))
                    return (index, .late)
                }
            }
            askNext()
            for await (index, answer) in group {
                switch answer {
                case .gives:
                    group.cancelAll()
                    return index
                case .refuses:
                    asked.remove(index)
                    refused = min(refused ?? index, index)
                case .silent:
                    asked.remove(index)
                    askNext()
                case .late:
                    if asked.contains(index) { askNext() }
                }
                // Nobody left to wait for, or the first refuses: the player tries the next one itself.
                if asked.isEmpty || refused.map({ index in asked.allSatisfy { $0 > index } }) == true {
                    group.cancelAll()
                    return refused
                }
            }
            return refused
        }
    }

    private enum LinkAnswer { case gives, refuses, silent, late }

    /// Two bytes of the video. The site's servers may take 20 seconds just to connect.
    private nonisolated static func ask(_ url: URL) async -> LinkAnswer {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 40)
        request.setValue("bytes=0-1", forHTTPHeaderField: "Range")
        request.httpShouldHandleCookies = false
        guard let (bytes, response) = try? await URLSession.shared.bytes(for: request) else { return .silent }
        bytes.task.cancel()
        return (response as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } == true ? .gives : .refuses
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
        fullLength = 0
        lengthObservation = !playsHLS ? nil : item.observe(\.duration, options: [.new]) { [weak self] item, _ in
            let length = item.duration.seconds
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.lengthChanged(length, of: item) }
            }
        }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.itemDidFinish() }
        }
        // A piece of HLS that makes no video stops the player, with the item still ready.
        if let brokenObserver { NotificationCenter.default.removeObserver(brokenObserver) }
        brokenObserver = !playsHLS ? nil : NotificationCenter.default.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.leaveHLS(because: "HLS broke off")
                // Stopped, but not by the viewer: it shows as loading, not as a pause.
                if self.isLeavingHLS { self.isLoading = true }
            }
        }
    }

    private func statusChanged(_ item: AVPlayerItem) {
        guard item === player.currentItem else { return }
        switch item.status {
        case .readyToPlay:
            isLoading = false
            duration = currentDuration
            if stream != nil { updateSubtitleTracks() }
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
            if let quality, sourceIndex + 1 < quality.sources(format).count {
                Self.log.error("Source \(self.sourceIndex) failed: \(item.error?.localizedDescription ?? "", privacy: .public); trying the next one")
                // Where it is headed, too: a failed item reports 0:00 in the middle of a jump.
                play(quality, at: position, source: sourceIndex + 1, autoplay: wantsToPlay)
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
        watchWaiting()
        let duration = currentDuration
        guard duration > 0, let item = player.currentItem else { return }
        let ranges = item.loadedTimeRanges.map(\.timeRangeValue)
            .filter { $0.start.seconds.isFinite && $0.duration.seconds.isFinite && $0.duration.seconds > 0 }
        let seconds = ranges.map(\.duration.seconds).reduce(0, +)
        // HLS keeps only a minute or two ahead: its share would hardly move, so it isn't told.
        if !playsHLS {
            // The last fraction of a second is often never reported as loaded.
            let percent = seconds >= duration - 1 ? 100 : min(Int(seconds / duration * 100), 99)
            if percent != loadedPercent { loadedPercent = percent }
        }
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
        // A web page or nothing at all in place of the pieces ends HLS where they begin, its length the
        // same as before. The last piece may be a little shorter than promised.
        if playsHLS, currentDuration == 0 || currentPosition < currentDuration - 5 {
            leaveHLS(because: "HLS ended at \(currentPosition) s of \(currentDuration)")
        }
        guard !isLeavingHLS else {
            // Only the end of what had loaded: the rest is on its way.
            isLoading = true
            return
        }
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

    /// Whether this is what is asked for already, by the dub and the episode it has come to by now. Not
    /// when it is to start over, or didn't start. «Смотреть» isn't starting over: the page has it for a
    /// film just begun or nearly over, too.
    func plays(_ request: PlaybackRequest) -> Bool {
        !request.startsOver && errorMessage == nil && !isTornDown
            && request.postId == self.request.postId
            && request.translator.id == self.request.translator.id
            && request.seasonId == self.request.seasonId && request.episodeId == self.request.episodeId
    }

    func setPlaying(_ playing: Bool) {
        guard playing != (player.timeControlStatus != .paused) else { return }
        togglePlayPause()
    }

    // MARK: Jumps

    /// ← and → in the player: moves by `seconds` within the episode and adds the run up on screen.
    func seek(by seconds: Double) {
        // Not from the item's own time: it is 0:00 when HLS broke off before it got to its place.
        guard jump(to: position + seconds) else { return }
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
        watchWaiting()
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
        // Not the item's own time: it is 0:00 while the video still loads. Nor `isPlaying`: a player
        // that stopped by itself, for want of video, isn't paused.
        play(option, at: position, autoplay: wantsToPlay)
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

    /// The dub's own tracks at once, then the rest: the site gives every dub only its own, so what
    /// could be read hung on what was heard. With a dub that is often just the lines it leaves
    /// untranslated, under the same «Русский» as the whole text of the original.
    private func showSubtitles(of stream: StreamInfo) {
        moreSubtitlesTask?.cancel()
        let dub = request.translator
        // Known from before with the same tracks, they stay: their files are read by now.
        if subtitlesByDub[dub]?.map(\.label) != stream.subtitles.map(\.label) {
            subtitlesByDub[dub] = stream.subtitles
        }
        isLookingForSubtitles = otherSubtitleSources.contains(where: isWorthAsking)
        updateSubtitleTracks()
        moreSubtitlesTask = Task { [weak self] in await self?.gatherSubtitles() }
    }

    /// Asks the other dubs for theirs. What didn't come, a dub or a file, is asked for twice more, later
    /// and quietly: one request lost isn't to leave the film without a language.
    private func gatherSubtitles() async {
        await askOtherDubs()
        guard !Task.isCancelled else { return }
        isLookingForSubtitles = false
        restoreSubtitles()

        for pause in [30, 180] {
            guard !unreadFiles.isEmpty || otherSubtitleSources.contains(where: isWorthAsking) else { return }
            try? await Task.sleep(for: .seconds(pause))
            guard !Task.isCancelled else { return }
            for file in unreadFiles {
                _ = await readCues(from: file)
                guard !Task.isCancelled else { return }
            }
            updateSubtitleTracks()
            await askOtherDubs()
            guard !Task.isCancelled else { return }
        }
    }

    /// The original first, for the whole text; then, once the video plays, every other dub, one at a
    /// time and with a pause: a title may have dozens, and the site stops answering to a rush. After two
    /// in a row without an answer it is left alone.
    private func askOtherDubs() async {
        let current = request.translator
        let original = originalTranslator
        var failures = 0
        if let original, original != current, await !loadSubtitles(of: original) { failures = 1 }
        guard !Task.isCancelled else { return }
        updateSubtitleTracks()
        // Its files may be slow to come: the other dubs don't wait for them.
        async let own: Void = tellForced(of: current)

        while duration == 0 {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
        }
        for dub in otherSubtitleSources where dub != original {
            if failures < 2, isWorthAsking(dub) {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                failures = await loadSubtitles(of: dub) ? 0 : failures + 1
            }
            await tellForced(of: dub)
            guard !Task.isCancelled else { return }
        }
        await own
    }

    private func isWorthAsking(_ dub: Translator) -> Bool {
        guard subtitlesByDub[dub] == nil else { return false }
        return dub == originalTranslator || !dubsBehind.contains(dub) && !translatorsWithoutEpisode.contains(dub.id)
    }

    /// Returns false when the site doesn't answer, or not with what was asked for. A dub without this
    /// episode is an answer too: it has nothing.
    private func loadSubtitles(of dub: Translator) async -> Bool {
        guard subtitlesByDub[dub] == nil else { return true }
        let request = request
        do {
            let tracks = try await RezkaClient.shared.stream(
                postId: request.postId,
                translator: dub,
                seasonId: request.seasonId,
                episodeId: request.episodeId,
                favs: request.favs
            ).subtitles
            guard !Task.isCancelled else { return false }
            subtitlesByDub[dub] = tracks
            return true
        } catch {
            guard !Task.isCancelled else { return false }
            switch error as? RezkaError {
            case .noStreams, .site:
                subtitlesByDub[dub] = []
                dubsBehind.insert(dub)
                return true
            case .parsing, .loginRequired, .badStatus, nil:
                return false
            }
        }
    }

    /// Reads the dub's files to tell its forced tracks, and the original's to compare them with. Not
    /// those that would add nothing: the list has the language in full and forced already.
    private func tellForced(of dub: Translator) async {
        let original = originalTranslator.flatMap { subtitlesByDub[$0] } ?? []
        for track in subtitlesByDub[dub] ?? [] where dub != originalTranslator {
            if linesByFile[track.url] == nil {
                if dub != request.translator, subtitleTracks.filter({ $0.label == track.label }).count > 1 { continue }
                guard !unreadFiles.contains(track.url), await readCues(from: track.url) != nil else { continue }
                guard !Task.isCancelled else { return }
            }
            let whole = original.first { $0.label == track.label } ?? original.first
            if let whole, linesByFile[whole.url] == nil, !unreadFiles.contains(whole.url) { _ = await readCues(from: whole.url) }
            guard !Task.isCancelled else { return }
        }
        guard !Task.isCancelled else { return }
        updateSubtitleTracks()
    }

    /// A forced track has less than half the lines the original has in the same language, or less than a
    /// quarter of what it has in another, whose lines are split differently. Without the original it goes
    /// by the other files, or by less than a line in three minutes: few lines alone may be all there is
    /// in a film with little talk. Nothing is said about a file not read yet.
    private func isForced(_ track: SubtitleTrack, of dub: Translator) -> Bool {
        guard dub != originalTranslator, let lines = linesByFile[track.url] else { return false }
        let original = originalTranslator.flatMap { subtitlesByDub[$0] } ?? []
        if let same = original.first(where: { $0.label == track.label }).flatMap({ linesByFile[$0.url] }) {
            return lines * 2 < same
        }
        if let other = original.compactMap({ linesByFile[$0.url] }).max() { return lines * 4 < other }
        let others = linesByFile.filter { $0.key != track.url }.values.max() ?? 0
        return lines * 4 < others || Double(lines) * 3 < duration / 60
    }

    /// One full and one forced track for each language: the dub's own when it has one, as it fits in
    /// time, else the original's, else the first other dub's. The languages keep their places when
    /// the dub changes.
    private func updateSubtitleTracks() {
        let current = request.translator
        let original = originalTranslator
        var full: [String: SubtitleTrack] = [:]
        var forced: [String: SubtitleTrack] = [:]
        // The dub's own not read yet, which may be forced ones, and files that didn't load: only where
        // no other dub has the language.
        var doubtful: [String: SubtitleTrack] = [:]
        dubByFile = [:]
        for dub in [current] + otherSubtitleSources {
            for track in subtitlesByDub[dub] ?? [] {
                if dubByFile[track.url] == nil { dubByFile[track.url] = dub }
                if isForced(track, of: dub) {
                    if forced[track.label] == nil { forced[track.label] = track.forced }
                } else if linesByFile[track.url] != nil || (dub == original && !unreadFiles.contains(track.url)) {
                    if full[track.label] == nil { full[track.label] = track }
                } else if dub == current || dub == original {
                    if doubtful[track.label] == nil { doubtful[track.label] = track }
                }
            }
        }
        full.merge(doubtful) { known, _ in known }

        var languages: [String] = []
        for dub in [original].compactMap({ $0 }) + translators {
            for track in subtitlesByDub[dub] ?? [] where !languages.contains(track.label) { languages.append(track.label) }
        }
        let tracks = languages.flatMap { [full[$0], forced[$0]].compactMap { $0 } }
        if tracks != subtitleTracks { subtitleTracks = tracks }
        restoreSubtitles()
    }

    /// The dub whose subtitles are the whole text.
    private var originalTranslator: Translator? {
        let subtitled = subtitleSources.filter(\.hasSubtitles)
        return subtitled.first { $0.name.localizedCaseInsensitiveContains("оригинал") } ?? subtitled.first
    }

    /// The dubs whose subtitles fit: of the same cut as the one playing, or the lines would be off in time.
    private var subtitleSources: [Translator] {
        translators.filter {
            $0.isDirector == request.translator.isDirector && (!$0.isPremium || AuthSession.shared.isPremium)
        }
    }

    /// All but the one playing, the original first.
    private var otherSubtitleSources: [Translator] {
        let original = originalTranslator
        return (subtitleSources.filter { $0 == original } + subtitleSources.filter { $0 != original }).filter { $0 != request.translator }
    }

    /// nil when the file didn't load; asked for again, it is tried again.
    private func readCues(from file: URL) async -> [SubtitleCue]? {
        if let reading = cuesByFile[file] { return await reading.value }
        let reading = Task { [weak self] () -> [SubtitleCue]? in
            let cues = (try? await RezkaClient.shared.downloadText(file)).map(WebVTT.parse)
            // Noted before anyone waiting for the file goes on. Not for the episode before, whose files
            // are let go of.
            if let self, cuesByFile[file] != nil {
                linesByFile[file] = cues?.count
                if cues == nil {
                    cuesByFile[file] = nil
                    unreadFiles.insert(file)
                } else {
                    unreadFiles.remove(file)
                }
            }
            return cues
        }
        cuesByFile[file] = reading
        return await reading.value
    }

    /// The tracks chosen last. The full one missing, the forced one in its language. The
    /// forced one missing, what this dub itself has in the language; with the original that is the whole
    /// text, so only once no dub turned out to have a forced one.
    private func restoreSubtitles() {
        let track = subtitleChoice.flatMap { choice in
            subtitleTracks.first { $0.id == choice }
                ?? subtitleTracks.first { $0.label == choice }
                ?? (request.translator == originalTranslator && isLookingForSubtitles ? nil : subtitlesByDub[request.translator]?.first { $0.forced.id == choice })
        }
        if let track, track.url == subtitle?.url, !cues.isEmpty || unreadFiles.contains(track.url) {
            // The same file: at most it has turned out to be a forced one.
            if track != subtitle { subtitle = track }
        } else {
            selectSubtitle(track, remember: false)
        }

        let second = secondSubtitleChoice.flatMap { choice in secondSubtitleTracks.first { $0.id == choice } }
        if let second, second == secondSubtitle, !secondCues.isEmpty || unreadFiles.contains(second.url) {
            // It stays as it is.
        } else {
            selectSecondSubtitle(second, remember: false)
        }
        // Another dub may have a shift of its own.
        refreshSubtitleText()
    }

    /// What can go at the top: the languages the first one isn't in. Forced lines would only repeat it.
    var secondSubtitleTracks: [SubtitleTrack] { secondSubtitleTracks(in: subtitleTracks) }

    /// The same of a list held still while it is on screen.
    func secondSubtitleTracks(in tracks: [SubtitleTrack]) -> [SubtitleTrack] {
        tracks.filter { !$0.isForced && $0.label != subtitle?.label }
    }

    /// The tracks as a menu lists them: held still while one is open, as its items would move from under
    /// the pointer with every dub that answers.
    var menuSubtitleTracks: [SubtitleTrack] { heldSubtitleTracks ?? subtitleTracks }

    /// Called when a menu opens anywhere in the app, and when it closes.
    func holdSubtitleMenus(_ isOpen: Bool) {
        guard isOpen != (heldSubtitleTracks != nil) else { return }
        heldSubtitleTracks = isOpen ? subtitleTracks : nil
    }

    /// The track as it is known now: the list it was picked from may have been held still since it changed.
    /// nil when the episode it belongs to is no longer the one playing.
    private func listed(_ track: SubtitleTrack) -> SubtitleTrack? {
        subtitleTracks.first { $0.id == track.id } ?? subtitleTracks.first { $0.url == track.url }
    }

    func selectSecondSubtitle(_ picked: SubtitleTrack?, remember: Bool = true) {
        let track = remember ? picked.flatMap(listed) : picked
        secondSubtitle = track
        secondCues = []
        secondSubtitleText = nil
        if remember {
            secondSubtitleChoice = (track ?? picked)?.id
            SubtitlePreference.second = secondSubtitleChoice
        }

        secondSubtitleTask?.cancel()
        guard let track else { return }
        secondSubtitleTask = Task { [weak self] in
            let cues = await self?.readCues(from: track.url)
            guard let self, !Task.isCancelled, secondSubtitle == track else { return }
            // Another dub may have the language too.
            guard let cues else { return updateSubtitleTracks() }
            secondCues = cues
            refreshSubtitleText()
        }
    }

    func selectSubtitle(_ picked: SubtitleTrack?, remember: Bool = true) {
        let previous = subtitle
        let track = remember ? picked.flatMap(listed) : picked
        subtitle = track
        cues = []
        subtitleText = nil
        if remember {
            subtitleChoice = (track ?? picked)?.id
            SubtitlePreference.current = subtitleChoice
        }
        // The language at the top chosen for the bottom: the two change places.
        if remember, let track, track.label == secondSubtitle?.label {
            selectSecondSubtitle(secondSubtitleTracks.first { $0.label == previous?.label })
        }

        subtitleTask?.cancel()
        guard let track else { return }
        subtitleTask = Task { [weak self] in
            let cues = await self?.readCues(from: track.url)
            guard let self, !Task.isCancelled, subtitle?.url == track.url else { return }
            guard let cues else { return updateSubtitleTracks() }
            self.cues = cues
            refreshSubtitleText()
        }
    }

    /// The lines for where playback is, without waiting for a tick: paused, none comes.
    private func refreshSubtitleText() {
        showLines(at: seekTarget ?? pendingSeek ?? currentPosition)
    }

    private func showLines(at time: Double) {
        let text = WebVTT.text(at: time - shift(of: subtitle), in: cues)
        if text != subtitleText { subtitleText = text }
        let second = WebVTT.text(at: time - shift(of: secondSubtitle), in: secondCues)
        if second != secondSubtitleText { secondSubtitleText = second }
    }

    /// Seconds the subtitles come later than their file says, below zero earlier; of the two, the lower's.
    var subtitleShift: Double { shift(of: subtitle ?? secondSubtitle) }

    var canShiftSubtitles: Bool { subtitle != nil || secondSubtitle != nil }

    private func shift(of track: SubtitleTrack?) -> Double {
        track.map { SubtitleLook.shared.shift(for: shiftKey(of: $0)) } ?? 0
    }

    /// Kept for the title, the dub playing and the dub the file came with: another dub may be of another
    /// cut, while the files of one are late by the same in every language and every episode.
    private func shiftKey(of track: SubtitleTrack) -> String {
        "\(request.postId)/\(request.translator.id)/\((dubByFile[track.url] ?? request.translator).id)"
    }

    /// `showsNotice` says over the video how far they are now, where nothing else shows it.
    func shiftSubtitles(by seconds: Double, showsNotice: Bool = true) {
        changeSubtitleShift(showsNotice: showsNotice) { $0 + seconds }
    }

    func resetSubtitleShift(showsNotice: Bool = true) {
        changeSubtitleShift(showsNotice: showsNotice) { _ in 0 }
    }

    /// Both languages move together; from two dubs, each by its own.
    private func changeSubtitleShift(showsNotice: Bool, _ change: (Double) -> Double) {
        let keys = Set([subtitle, secondSubtitle].compactMap { $0.map(shiftKey) })
        guard !keys.isEmpty else { return }
        for key in keys { SubtitleLook.shared.setShift(change(SubtitleLook.shared.shift(for: key)), for: key) }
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
        // HLS that loses pieces gets shorter; the film doesn't.
        return seconds.isFinite ? max(seconds, playsHLS ? fullLength : 0) : 0
    }

    private func tick(_ time: Double) {
        guard stream != nil else { return }
        if seekTarget == nil, pendingSeek == nil, !isRecovering {
            // Before the place is taken from the time: the plain file goes on from where this one came to.
            if startsOver(at: time) {
                leaveHLS(because: "HLS plays its last piece over")
                // Not once more while a server is looked for: it ends here and shows as loading.
                player.currentItem?.forwardPlaybackEndTime = CMTime(seconds: time + 0.1, preferredTimescale: 600)
            }
            playedTo = time
        }
        // Broken HLS falls back to where it was before the jump, or to 0:00, and the plain file is to
        // take over from neither.
        if time.isFinite, seekTarget == nil, pendingSeek == nil, !isRecovering, time != position, !isLeavingHLS || time > position { position = time }
        // Another quality or dub of the same episode has no length until it is ready: the old one
        // stays meanwhile. The next episode sets it to 0 itself.
        if currentDuration > 0, duration != currentDuration, !isRecovering { duration = currentDuration }
        if Date().timeIntervalSince(lastNowPlayingUpdate) > 15 { updateNowPlaying() }
        showLines(at: time)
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
    /// The second try in a row goes to the quality's next link when there is one; after three within
    /// two minutes it stops and says so, rather than reloading over and over.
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
        let source = recoveries.count >= 2 ? (sourceIndex + 1) % quality.sources(format).count : sourceIndex
        Self.log.notice("Picture frozen at \(position, privacy: .public) s; reloading, try \(self.recoveries.count), source \(source)")
        // The same still for every try in a row: it is what the viewer last saw.
        if recoveryStill == nil { recoveryStill = watchdog.stillImage() }
        isRecovering = true
        framesSinceReload = 0
        play(quality, at: position, source: source)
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
        if next.seasonId != request.seasonId { dubsBehind = [] }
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
                    : self.position
                // Paused stays paused.
                let autoplay = self.wantsToPlay || isStarting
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
                self.showSubtitles(of: stream)
                self.updateNowPlaying()
                // At once, not as the player closes: until then «Продолжить» would ask for the old one.
                NotificationCenter.default.post(name: .dubChangedInPlayer, object: nil, userInfo: ["postId": request.postId, "translatorId": translator.id])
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
    /// It counts the seconds on from the rate itself, so this is needed only when something changes.
    private func updateNowPlaying() {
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
        Task {
            await save?.value
            NotificationCenter.default.post(name: .watchHistoryChanged, object: nil)
        }
        loadTask?.cancel()
        subtitleTask?.cancel()
        secondSubtitleTask?.cancel()
        moreSubtitlesTask?.cancel()
        translatorTask?.cancel()
        noticeTask?.cancel()
        nowPlaying.stop()
        seekHintTask?.cancel()
        bufferingTask?.cancel()
        waitTask?.cancel()
        clockTask?.cancel()
        waitingObservation = nil
        speedObservation = nil
        airPlayObservation = nil
        volumeObservation = nil
        mutedObservation = nil
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        for observer in [endObserver, brokenObserver, rateObserver] {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }
        timeObserver = nil
        endObserver = nil
        brokenObserver = nil
        rateObserver = nil
        statusObservation = nil
        loadedObservation = nil
        sizeObservation = nil
        lengthObservation = nil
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

/// Tells of the jumps that the system player makes straight on the player, from its timeline and keys.
/// Otherwise they are heard of only once they land, and a jump to a piece of HLS that never comes doesn't:
/// the plain file would take over from the place before it. The controller's own jumps don't come here.
private final class JumpNotingPlayer: AVPlayer {
    /// Where the jump goes, and whether it is over: landed, broken off or replaced by another.
    @MainActor var onJump: ((_ target: Double, _ isOver: Bool) -> Void)?

    /// The system player calls this one, and not on the main thread.
    override func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime, completionHandler: @escaping @Sendable (Bool) -> Void) {
        tell(time.seconds, isOver: false)
        super.seek(to: time, toleranceBefore: toleranceBefore, toleranceAfter: toleranceAfter) { [weak self] finished in
            self?.tell(time.seconds, isOver: true)
            completionHandler(finished)
        }
    }

    private nonisolated func tell(_ target: Double, isOver: Bool) {
        guard target.isFinite else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.onJump?(target, isOver) }
        }
    }
}
