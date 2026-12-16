import SwiftUI

// MARK: Shimmer

extension View {
    /// A soft band of light passing over the view again and again, for shapes standing in for
    /// what is still loading. Still when the system asks for less motion.
    func shimmer(isActive: Bool = true) -> some View {
        modifier(Shimmer(isActive: isActive))
    }
}

private struct Shimmer: ViewModifier {
    let isActive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay {
                if isActive, !reduceMotion {
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        LinearGradient(
                            colors: [.clear, .white.opacity(colorScheme == .dark ? 0.07 : 0.45), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: max(width * 0.6, 80))
                        .offset(x: phase * width * 1.6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    }
                    .allowsHitTesting(false)
                    .onAppear {
                        phase = -0.6
                        withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: false).delay(0.1)) {
                            phase = 1
                        }
                    }
                }
            }
            .clipped()
    }
}

// MARK: Skeletons

/// Where a shelf of posters is about to be: a bar for its title and a row of empty posters.
struct SkeletonShelf: View {
    var count = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Brand.panel)
                .frame(width: 220, height: 22)
                .padding(.horizontal, Metrics.margin)
            HStack(alignment: .top, spacing: Metrics.posterGap) {
                ForEach(0..<count, id: \.self) { _ in
                    SkeletonPoster()
                }
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
        }
        .accessibilityHidden(true)
    }
}

/// An empty poster with two lines for its title.
struct SkeletonPoster: View {
    /// Nil fills the width it is given, like a poster in a stretching grid.
    var width: CGFloat? = Metrics.posterWidth

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(Brand.placeholder)
                .frame(width: width, height: width.map { $0 * 1.5 })
                .aspectRatio(2 / 3, contentMode: .fit)
                .shimmer()
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Brand.panel)
                .frame(height: 12)
                .padding(.trailing, 30)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Brand.panel)
                .frame(height: 10)
                .padding(.trailing, 80)
        }
        .frame(width: width)
    }
}

/// A page of shelves still loading, such as the home page before its first answer.
struct SkeletonShelves: View {
    var shelves = 3

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
            ForEach(0..<shelves, id: \.self) { _ in
                SkeletonShelf()
            }
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .transition(.opacity)
    }
}

// MARK: Spinner

/// The app's own loading mark: a rose arc running round a faint ring, with a line of words under it
/// when there is something to say.
struct LoadingView: View {
    var text: LocalizedStringKey?
    var size: CGFloat = 34

    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout {
            ProgressView()
        } else {
            spinner
        }
    }

    private var spinner: some View {
        VStack(spacing: 14) {
            SpinnerRing(size: size)
            if let text {
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(24)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityLabel(text.map { Text($0) } ?? Text("Загружается…"))
    }
}

/// A ring with a rose arc running round it, a turn a little under every second.
struct SpinnerRing: View {
    var size: CGFloat = 34
    var lineWidth: CGFloat = 3.5
    /// The faint ring behind the arc.
    var track: Color = Brand.panel
    /// The arc; white on a rose button.
    var tint: Color = Brand.rose

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout {
            // The first design's system spinner.
            ProgressView().controlSize(size <= 20 ? .small : .regular)
        } else {
            ring
        }
    }

    private var ring: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9
            ZStack {
                Circle()
                    .stroke(track, lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: 0.32)
                    .stroke(
                        AngularGradient(colors: [tint.opacity(0), tint], center: .center, startAngle: .degrees(0), endAngle: .degrees(115)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(turn * 360))
            }
            .frame(width: size, height: size)
        }
        .accessibilityHidden(true)
    }
}

/// A grid of empty posters, where a catalog's first page is about to be.
struct SkeletonGrid: View {
    var count = 12

    var body: some View {
        LazyVGrid(columns: MediaGrid.columns, alignment: .leading, spacing: Metrics.gridRowSpacing) {
            ForEach(0..<count, id: \.self) { _ in
                SkeletonPoster(width: nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
        .transition(.opacity)
    }
}
