import SwiftUI

/// The seek bar: a thin line that thickens under the pointer, with every loaded stretch drawn on it
/// and the played part in the design's accent. Over the pointer, a bubble with the time there and how
/// far that is from now. A click jumps there; a drag moves the knob and the time, and the jump happens
/// when it is let go: the site serves one big file, and a jump for every step of a drag would keep the
/// server busy for nothing.
struct PlayerScrubber: View {
    let controller: PlayerController
    let chrome: PlayerChrome
    let look: PlayerLook

    @State private var hoverX: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let hitHeight: CGFloat = 24

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let duration = controller.duration
            let played = chrome.scrubFraction ?? (duration > 0 ? min(max(controller.position / duration, 0), 1) : 0)
            let isActive = hoverX != nil || chrome.isScrubbing
            let thickness: CGFloat = look.respondsToHover ? (isActive ? 7 : 4) : 5
            let pointer = chrome.scrubFraction.map { $0 * width } ?? hoverX

            ZStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    Rectangle().fill(.white.opacity(0.2))
                    ForEach(Array(controller.loadedRanges.enumerated()), id: \.offset) { _, range in
                        Rectangle()
                            .fill(.white.opacity(0.28))
                            .frame(width: width * (range.upperBound - range.lowerBound))
                            .offset(x: width * range.lowerBound)
                    }
                    // From the playhead to the pointer, a little lighter: the stretch a click would skip.
                    if let hoverX, !chrome.isScrubbing, hoverX > width * played {
                        Rectangle()
                            .fill(.white.opacity(0.16))
                            .frame(width: hoverX - width * played)
                            .offset(x: width * played)
                    }
                    Rectangle()
                        .fill(look.fill)
                        .frame(width: width * played)
                }
                .frame(width: width, height: thickness)
                .clipShape(Capsule())

                Circle()
                    .fill(.white)
                    .frame(width: 14, height: 14)
                    .modifier(KnobGlow(look: look))
                    .offset(x: width * played - 7)
                    .opacity(isActive ? 1 : 0)
                    .scaleEffect(isActive || reduceMotion ? 1 : 0.4)
            }
            .frame(width: width, height: Self.hitHeight)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case let .active(location): hoverX = min(max(location.x, 0), width)
                case .ended: hoverX = nil
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard duration > 0 else { return }
                        chrome.scrubFraction = min(max(value.location.x / width, 0), 1)
                    }
                    .onEnded { value in
                        defer { chrome.scrubFraction = nil }
                        guard duration > 0 else { return }
                        controller.seek(to: min(max(value.location.x / width, 0), 1) * duration)
                    }
            )
            .overlay(alignment: .topLeading) {
                if let pointer, duration > 0 {
                    TimeBubble(time: pointer / width * duration, from: controller.position, look: look)
                        .fixedSize()
                        // Centred over the pointer, kept inside the bar at its ends.
                        .frame(width: 84)
                        .offset(x: min(max(pointer, 42), width - 42) - 42, y: -50)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: isActive)
        }
        .frame(height: Self.hitHeight)
        .accessibilityElement()
        .accessibilityLabel("Позиция")
        .accessibilityValue(Text("\(controller.position.playbackTime) из \(controller.duration.playbackTime)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: controller.seek(by: 10)
            case .decrement: controller.seek(by: -10)
            @unknown default: break
            }
        }
    }
}

/// «Кинозал»: the knob lit in the accent; elsewhere a plain white dot.
private struct KnobGlow: ViewModifier {
    let look: PlayerLook

    func body(content: Content) -> some View {
        if look.glows {
            content.shadow(color: look.accent.opacity(0.8), radius: 6)
        } else {
            content
        }
    }
}

/// The time under the pointer, and below it how far that is from where playback is now.
private struct TimeBubble: View {
    let time: Double
    let from: Double
    let look: PlayerLook

    var body: some View {
        let difference = time - from
        VStack(spacing: 1) {
            Text(verbatim: time.playbackTime)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
            Text(verbatim: (difference < 0 ? "−" : "+") + abs(difference).playbackTime)
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .playerPanelBackground(look, cornerRadius: 9)
    }
}
