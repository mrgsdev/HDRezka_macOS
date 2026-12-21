import SwiftUI

/// The first screen before signing in, a short film in one take: the REZKA wordmark is pulled into
/// a dot just past its last letter, the dot stretches into the «Войти» button, the button rounds into a
/// camera shutter that opens on a still, and the circle grows over the window until the still is the
/// sign-in screen's background.
struct LoginIntro: View {
    /// The photo the shutter opens on: the one the sign-in screen starts with, so the two meet.
    let still: String
    let onFinish: () -> Void

    @State private var start = Date()
    @State private var isFinished = false

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(paused: isFinished)) { context in
                scene(at: context.date.timeIntervalSince(start), stage: Stage(size: proxy.size))
            }
        }
        .background(
            EllipticalGradient(
                colors: [Color(white: 0.09), Color(white: 0.02)],
                center: .center, startRadiusFraction: 0, endRadiusFraction: 0.8
            )
        )
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture(perform: finish)
        .overlay(alignment: .bottomTrailing) {
            Button("Пропустить", action: finish)
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.55))
                .padding(24)
        }
        .task {
            try? await Task.sleep(for: .seconds(Beat.end))
            finish()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("REZKA")
    }

    private func finish() {
        guard !isFinished else { return }
        isFinished = true
        onFinish()
    }

    // MARK: Timing

    /// When each part of the film starts and ends, in seconds from the start.
    private enum Beat {
        static let wordIn = (0.0, 0.6)
        static let collapse = (1.1, 1.55)
        /// The dot showing where the letters vanish.
        static let dot = (1.35, 1.55)
        static let pop = (1.5, 1.78)
        static let button = (1.8, 2.5)
        static let label = (2.5, 2.9)
        static let round = (3.25, 3.75)
        static let iris = (3.45, 4.1)
        static let grow = (4.3, 5.4)
        static let end = 5.45
    }

    // MARK: Scene

    private func scene(at time: Double, stage: Stage) -> some View {
        let open = Self.easeInOut(Self.progress(time, Beat.iris))

        return ZStack {
            if time < Beat.collapse.1 {
                wordmark(at: time, stage: stage)
            }

            // The dot leaves a trail as it runs to the middle.
            if time > Beat.button.0, time < Beat.button.1 {
                let now = shape(at: time, stage: stage)
                ForEach([3, 2, 1], id: \.self) { lag in
                    let box = shape(at: time - Double(lag) * 0.035, stage: stage)
                    let travel = hypot(box.center.x - now.center.x, box.center.y - now.center.y)
                    RoundedRectangle(cornerRadius: box.corner)
                        .fill(Self.pink)
                        .frame(width: box.width, height: box.height)
                        .opacity(min(1, travel / (12 * stage.unit)) * 0.24 / Double(lag))
                        .position(box.center)
                }
            }

            if open > 0 {
                still(at: time, stage: stage)
            }
            if time > Beat.dot.0, open < 1 {
                button(at: time, open: open, stage: stage)
            }
        }
        .frame(width: stage.size.width, height: stage.size.height)
    }

    /// The wordmark and the line under it; the letters shrink into the dot, leaving a trail. The dot
    /// itself is the button, drawn on its own.
    private func wordmark(at time: Double, stage: Stage) -> some View {
        let shown = Self.easeOut(Self.progress(time, Beat.wordIn))
        let pull = Self.easeIn(Self.progress(time, Beat.collapse))
        let line = Self.easeOut(Self.progress(time, Beat.wordIn, delay: 0.15))
            * (1 - Self.progress(time, (Beat.collapse.0 - 0.15, Beat.collapse.0 + 0.05)))

        return ZStack {
            ZStack {
                ForEach([3, 2, 1, 0], id: \.self) { lag in
                    let lagging = Self.easeIn(Self.progress(time - Double(lag) * 0.03, Beat.collapse))
                    Image("Logo")
                        .resizable()
                        .frame(width: stage.logo.width, height: stage.logo.height)
                        .scaleEffect(max(1 - lagging, 0.001), anchor: stage.dotAnchor)
                        .opacity(lag == 0 ? 1 : min(1, (pull - lagging) * 8) * 0.3 / Double(lag))
                }
            }
            .blur(radius: (1 - shown) * 10)
            .opacity(shown)
            .position(stage.logoCenter)

            Text("Фильмы и сериалы на Mac")
                .font(.system(size: 15 * stage.unit, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize()
                .opacity(line)
                .position(
                    x: stage.center.x,
                    y: stage.logoCenter.y + stage.logo.height * (Glyphs.baseline - 0.5) + 30 * stage.unit
                )
        }
    }

    /// The dot, then the pink button with «Войти» rising into it, then the shutter closing over it and
    /// opening on the still.
    private func button(at time: Double, open: Double, stage: Stage) -> some View {
        let box = shape(at: time, stage: stage)
        let rise = Self.easeOut(Self.progress(time, Beat.label))
        let fade = Self.progress(time, (Beat.round.0, Beat.round.0 + 0.2))

        return ZStack {
            Shutter(open: open, edges: Self.progress(time, Beat.round))
            if rise > 0, fade < 1 {
                Text("Войти")
                    .font(.system(size: 19 * stage.unit, weight: .semibold))
                    .foregroundStyle(Self.ink)
                    .fixedSize()
                    .offset(y: (1 - rise) * box.height * 0.8)
                    .opacity(1 - fade)
            }
        }
        .frame(width: max(box.width, 1), height: max(box.height, 1))
        .clipShape(RoundedRectangle(cornerRadius: box.corner))
        .shadow(color: .black.opacity(0.45), radius: 16 * stage.unit, y: 6 * stage.unit)
        .position(box.center)
    }

    /// The still seen through the circle. It fills what of the circle is inside the window, so it
    /// grows with the circle until it fills the window, darkened as the sign-in screen's background is,
    /// and the two meet.
    private func still(at time: Double, stage: Stage) -> some View {
        let box = shape(at: time, stage: stage)
        let grow = Self.easeInOut(Self.progress(time, Beat.grow))
        let seen = CGSize(width: min(box.width, stage.size.width), height: min(box.height, stage.size.height))

        return ZStack {
            Image(still)
                .resizable()
                .scaledToFill()
                .frame(width: seen.width, height: seen.height)
            Color.black.opacity(0.45 * grow)
            RadialGradient(
                colors: [.black.opacity(0.55 * grow), .black.opacity(0)],
                center: .center, startRadius: 0, endRadius: 520
            )
        }
        .frame(width: stage.size.width, height: stage.size.height)
        .mask {
            RoundedRectangle(cornerRadius: box.corner)
                .frame(width: box.width, height: box.height)
                .position(box.center)
        }
        .shadow(color: .black.opacity(0.45 * (1 - grow)), radius: 16 * stage.unit, y: 6 * stage.unit)
        .position(stage.center)
    }

    /// The dot's way through the film: a dot, a button, a round shutter, and a circle wider than the
    /// window.
    private func shape(at time: Double, stage: Stage) -> Box {
        let dot = Box(center: stage.dot, round: stage.dotSide)
        if time < Beat.button.0 {
            // Out of the vanishing letters, with a small swell as the last of them land in it.
            let grown = Self.easeOut(Self.progress(time, Beat.dot))
            return dot.scaled(grown * (1 + 0.3 * sin(.pi * Self.progress(time, Beat.pop))))
        }

        let button = Box(center: stage.center, width: stage.button.width, height: stage.button.height, corner: LoginControl.corner * stage.unit)
        if time < Beat.round.0 {
            let share = Self.progress(time, Beat.button)
            let swell = Self.spring(share)
            let height = Self.mix(dot.height, button.height, swell)
            return Box(
                center: Self.mix(dot.center, button.center, Self.easeInOut(share)),
                width: Self.mix(dot.width, button.width, swell),
                height: height,
                corner: Self.mix(dot.corner, button.corner, share)
            )
        }

        let circle = Box(center: stage.center, round: stage.circle)
        if time < Beat.grow.0 {
            return .mix(button, circle, Self.easeInOut(Self.progress(time, Beat.round)))
        }
        // Wide enough to take in the window's corners.
        let cover = Box(center: stage.center, round: hypot(stage.size.width, stage.size.height) + 4)
        return .mix(circle, cover, Self.easeInOut(Self.progress(time, Beat.grow)))
    }

    // MARK: Geometry

    private struct Box {
        var center: CGPoint
        var width: CGFloat
        var height: CGFloat
        var corner: CGFloat

        init(center: CGPoint, width: CGFloat, height: CGFloat, corner: CGFloat) {
            self.center = center
            self.width = width
            self.height = height
            self.corner = corner
        }

        /// A circle.
        init(center: CGPoint, round side: CGFloat) {
            self.init(center: center, width: side, height: side, corner: side / 2)
        }

        func scaled(_ factor: CGFloat) -> Box {
            Box(center: center, width: width * factor, height: height * factor, corner: corner * factor)
        }

        static func mix(_ from: Box, _ to: Box, _ share: Double) -> Box {
            Box(
                center: LoginIntro.mix(from.center, to.center, share),
                width: LoginIntro.mix(from.width, to.width, share),
                height: LoginIntro.mix(from.height, to.height, share),
                corner: LoginIntro.mix(from.corner, to.corner, share)
            )
        }
    }

    /// The wordmark image's letters as shares of its frame, measured from the artwork (2400 × 600).
    private enum Glyphs {
        static let aspect: CGFloat = 4
        static let left: CGFloat = 102 / 2400
        static let right: CGFloat = 2325 / 2400
        static let top: CGFloat = 68 / 600
        static let baseline: CGFloat = 531 / 600
        /// The upright of the R: the dot is as wide.
        static let stem: CGFloat = 143 / 600
        /// Between the A and the dot, as between the letters.
        static let spacing: CGFloat = 70 / 600
    }

    /// Where everything stands in a window of this size.
    private struct Stage {
        let size: CGSize
        let center: CGPoint
        /// Points per point of a 720-point-high window, within limits.
        let unit: CGFloat
        let logo: CGSize
        let logoCenter: CGPoint
        /// The dot the letters shrink into, just past the A and level with the middle of the capitals:
        /// its middle in the window, and in the wordmark as a share of its frame.
        let dot: CGPoint
        let dotAnchor: UnitPoint
        let dotSide: CGFloat
        let button: CGSize
        let circle: CGFloat

        init(size: CGSize) {
            self.size = size
            center = CGPoint(x: size.width / 2, y: size.height / 2)
            unit = min(max(min(size.width, size.height) / 720, 0.8), 1.6)

            let width = min(size.width * 0.56, 640 * unit)
            let height = width / Glyphs.aspect
            logo = CGSize(width: width, height: height)
            dotSide = height * Glyphs.stem
            let down = height * (Glyphs.top + Glyphs.baseline) / 2
            let stop = CGPoint(x: width * Glyphs.right + height * Glyphs.spacing + dotSide / 2, y: down)
            // The letters centered across, the capitals a little above the middle to leave room for
            // the line under them.
            let across = width * (Glyphs.left + Glyphs.right) / 2
            let origin = CGPoint(x: center.x - across, y: center.y - 14 * unit - down)
            logoCenter = CGPoint(x: origin.x + width / 2, y: origin.y + height / 2)
            dot = CGPoint(x: origin.x + stop.x, y: origin.y + stop.y)
            dotAnchor = UnitPoint(x: stop.x / width, y: stop.y / height)

            button = CGSize(width: 210 * unit, height: 60 * unit)
            circle = 128 * unit
        }
    }

    // MARK: Colors

    /// The wordmark's pink, for the dot, the button and the shutter.
    private static let pink = Brand.pink
    /// Text on the pink.
    private static let ink = Color(white: 0.07)

    // MARK: Curves

    private static func progress(_ time: Double, _ beat: (Double, Double), delay: Double = 0) -> Double {
        min(max((time - beat.0 - delay) / (beat.1 - beat.0), 0), 1)
    }

    private static func easeIn(_ progress: Double) -> Double { progress * progress * progress }

    private static func easeOut(_ progress: Double) -> Double { 1 - pow(1 - progress, 3) }

    private static func easeInOut(_ progress: Double) -> Double {
        progress < 0.5 ? 4 * progress * progress * progress : 1 - pow(-2 * progress + 2, 3) / 2
    }

    /// Past the mark and back, as a spring settles.
    private static func spring(_ progress: Double) -> Double {
        progress >= 1 ? 1 : 1 - exp(-8 * progress) * cos(8 * progress)
    }

    private static func mix(_ from: CGFloat, _ to: CGFloat, _ share: Double) -> CGFloat {
        from + (to - from) * share
    }

    private static func mix(_ from: CGPoint, _ to: CGPoint, _ share: Double) -> CGPoint {
        CGPoint(x: mix(from.x, to.x, share), y: mix(from.y, to.y, share))
    }
}

/// A camera shutter in the wordmark's pink: six blades round a six-sided opening that widens and
/// turns as `open` goes from 0 to 1. Shut, the blades meet in the middle and nothing shows through.
private struct Shutter: View {
    let open: Double
    /// How plainly the blades stand apart: 0 is one flat pink.
    let edges: Double

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let rim = hypot(size.width, size.height) / 2
            // Wide open, the opening's sides clear the corners: past rim / cos 30°.
            let radius: CGFloat = rim * 1.2 * open
            let turn: CGFloat = (30 + 70 * open) * .pi / 180
            let reach = rim * 3

            func corner(_ index: Int) -> CGPoint {
                let angle: CGFloat = turn + CGFloat(index) * .pi / 3
                return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            }
            /// On along the opening's side that leaves corner `side`, out past the rim.
            func beyond(_ point: CGPoint, side: Int) -> CGPoint {
                let angle: CGFloat = turn + CGFloat(side) * .pi / 3 + 2 * .pi / 3
                return CGPoint(x: point.x + reach * cos(angle), y: point.y + reach * sin(angle))
            }

            // One pink sheet with the opening cut out, so no seam shows between blades.
            var cover = Path(CGRect(origin: .zero, size: size))
            if radius > 0 {
                cover.addLines((0..<6).map(corner))
                cover.closeSubpath()
            }
            context.fill(cover, with: .color(Brand.pink), style: FillStyle(eoFill: true))

            for index in 0..<6 {
                let from = corner(index), to = corner(index + 1)
                if index.isMultiple(of: 2) {
                    var blade = Path()
                    blade.move(to: from)
                    blade.addLine(to: to)
                    blade.addLine(to: beyond(to, side: index))
                    blade.addLine(to: beyond(from, side: index - 1))
                    blade.closeSubpath()
                    context.fill(blade, with: .color(.black.opacity(0.07 * edges)))
                }
                var crease = Path()
                crease.move(to: to)
                crease.addLine(to: beyond(to, side: index))
                context.stroke(crease, with: .color(Self.crease.opacity(edges)), lineWidth: 1)
            }

            if radius > 0 {
                var opening = Path()
                opening.addLines((0..<6).map(corner))
                opening.closeSubpath()
                context.stroke(opening, with: .color(.black.opacity(0.3)), lineWidth: 1.5)
            }
        }
    }

    /// The fold between two blades: the pink, deepened.
    private static let crease = Color(red: 0.84, green: 0.56, blue: 0.6)
}
