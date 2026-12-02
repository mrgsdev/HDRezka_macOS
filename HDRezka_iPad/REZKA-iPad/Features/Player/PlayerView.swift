import AVKit
import SwiftUI

/// The player over the whole screen: the system player with its own controls (play, timeline, speed,
/// picture in picture, AirPlay), the site's subtitles drawn over the video, and a bar above it with the
/// title, the time left, quality, subtitles and the next episode.
struct PlayerView: View {
    @State private var controller: PlayerController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass

    init(request: PlaybackRequest) {
        _controller = State(initialValue: PlayerController(request: request))
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            PlayerSurface(controller: controller)
                .overlay {
                    if controller.isLoading {
                        LoadingBadge()
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: controller.isLoading)
        }
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onAppear {
            controller.onClose = { dismiss() }
            controller.start()
        }
        .onDisappear {
            controller.finish()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { controller.saveNow() }
        }
        .alert("Не удалось воспроизвести", isPresented: Binding(
            get: { controller.errorMessage != nil },
            set: { if !$0 { controller.errorMessage = nil } }
        )) {
            Button("Закрыть", role: .cancel) { dismiss() }
        } message: {
            Text(controller.errorMessage ?? "")
        }
    }

    // MARK: Bar

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.title3.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Закрыть")

            VStack(alignment: .leading, spacing: 2) {
                Text(controller.request.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(controller.subtitleLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .layoutPriority(-1)

            Spacer(minLength: 8)

            if let timeLeft = controller.timeLeft {
                TimeLeftLabel(timeLeft: timeLeft, speed: controller.speed, isCompact: sizeClass == .compact)
            }
            qualityMenu
            subtitlesMenu
            if controller.nextEpisode != nil {
                Button {
                    controller.playNext()
                } label: {
                    Label("Следующая серия", systemImage: "forward.end.fill")
                        .labelStyle(.iconOnly)
                        .font(.title3)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(height: 56)
    }

    private var qualityMenu: some View {
        Menu {
            ForEach(controller.sortedQualities) { option in
                Button {
                    controller.switchQuality(option)
                } label: {
                    ChoiceLabel(title: option.isPremium ? "\(option.label) ★ Premium" : option.label, isOn: option == controller.quality)
                }
            }
        } label: {
            Label(controller.quality?.label ?? String(localized: "Качество"), systemImage: "slider.horizontal.3")
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(.white.opacity(0.12), in: Capsule())
        }
        .fixedSize()
        .disabled(controller.stream == nil)
        .accessibilityLabel("Качество")
    }

    @ViewBuilder
    private var subtitlesMenu: some View {
        if let subtitles = controller.stream?.subtitles, !subtitles.isEmpty {
            Menu {
                Button {
                    controller.selectSubtitle(nil)
                } label: {
                    ChoiceLabel(title: String(localized: "Выключены"), isOn: controller.subtitle == nil)
                }
                ForEach(subtitles) { track in
                    Button {
                        controller.selectSubtitle(track)
                    } label: {
                        ChoiceLabel(title: track.label, isOn: track == controller.subtitle)
                    }
                }
            } label: {
                Image(systemName: controller.subtitle == nil ? "captions.bubble" : "captions.bubble.fill")
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Субтитры")
        }
    }
}

/// «Осталось 1 ч 12 мин · до 23:40»: what is left at the current speed and when it ends.
/// A tap switches between both, only the time left and only the end time; the choice is kept.
private struct TimeLeftLabel: View {
    enum Style: String {
        case both, left, end

        var next: Style {
            switch self {
            case .both: .left
            case .left: .end
            case .end: .both
            }
        }
    }

    let timeLeft: PlayerController.TimeLeft
    let speed: Float
    let isCompact: Bool

    @AppStorage("playerTimeLeftStyle") private var style = Style.both

    var body: some View {
        Button {
            style = style.next
        } label: {
            Label {
                Text(text)
                    .monospacedDigit()
                    .lineLimit(1)
            } icon: {
                Image(systemName: "clock")
            }
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(.white.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("Сколько осталось")
        .accessibilityValue(String(localized: "Осталось \(timeLeft.leftText), закончится в \(timeLeft.endText)"))
    }

    private var text: String {
        // On a narrow screen without the words around the numbers.
        let speedNote = speed == 1 ? "" : " · \(PlayerController.speedLabel(speed))"
        switch (style, isCompact) {
        case (.both, false): return String(localized: "Осталось \(timeLeft.leftText) · до \(timeLeft.endText)") + speedNote
        case (.both, true): return "\(timeLeft.leftText) · \(timeLeft.endText)"
        case (.left, false): return String(localized: "Осталось \(timeLeft.leftText)") + speedNote
        case (.left, true): return timeLeft.leftText
        case (.end, false): return String(localized: "Закончится в \(timeLeft.endText)")
        case (.end, true): return timeLeft.endText
        }
    }
}

/// Shown while the stream is fetched and the video starts.
private struct LoadingBadge: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
                .tint(.white)
            Text("Загружаем видео…")
                .font(.headline)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: System player

/// The system player with the site's subtitles in its content overlay: they stay over the picture in the
/// player's own full screen too, and under its controls.
private struct PlayerSurface: UIViewControllerRepresentable {
    let controller: PlayerController

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let playerController = AVPlayerViewController()
        playerController.player = controller.player
        playerController.allowsPictureInPicturePlayback = true
        playerController.canStartPictureInPictureAutomaticallyFromInline = true
        playerController.speeds = PlayerController.speedOptions.map {
            AVPlaybackSpeed(rate: $0, localizedName: PlayerController.speedLabel($0))
        }
        playerController.view.backgroundColor = .black

        let subtitles = UIHostingController(rootView: SubtitleOverlay(controller: controller))
        subtitles.view.backgroundColor = .clear
        subtitles.view.isUserInteractionEnabled = false
        subtitles.safeAreaRegions = []
        if let overlay = playerController.contentOverlayView {
            playerController.addChild(subtitles)
            subtitles.view.frame = overlay.bounds
            subtitles.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            overlay.addSubview(subtitles.view)
            subtitles.didMove(toParent: playerController)
        }
        return playerController
    }

    func updateUIViewController(_ playerController: AVPlayerViewController, context: Context) {}
}

/// The current subtitle line near the bottom of the picture, sized to the player.
private struct SubtitleOverlay: View {
    let controller: PlayerController

    var body: some View {
        GeometryReader { proxy in
            VStack {
                Spacer()
                if let text = controller.subtitleText {
                    Text(text)
                        .font(.system(size: max(18, min(proxy.size.width / 36, 34)), weight: .semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .shadow(color: .black, radius: 2)
                        .shadow(color: .black, radius: 6)
                        .padding(.horizontal, proxy.size.width * 0.08)
                        // Above the system controls along the bottom.
                        .padding(.bottom, proxy.size.height * 0.1 + 24)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }
}
