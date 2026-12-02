import SwiftUI
import UIKit

/// The REZKA look shared with the Mac and Apple TV apps: pink wordmark on dark navy.
enum Brand {
    static let navy = Color(red: 2 / 255, green: 18 / 255, blue: 25 / 255)
    static let pink = Color(red: 1, green: 221 / 255, blue: 221 / 255)

    /// Cards, chips and table rows.
    static let panel = Color.white.opacity(0.06)
    /// The thin outline around posters.
    static let stroke = Color.white.opacity(0.08)
    /// Ratings and stars.
    static let gold = Color(uiColor: .systemYellow)
    /// The plain background, under a details page's blurred poster.
    static let canvas = navy

    static let background = LinearGradient(
        colors: [Color(red: 10 / 255, green: 32 / 255, blue: 42 / 255), canvas],
        startPoint: .top,
        endPoint: .bottom
    )

    /// Where a poster or a cover is still loading or missing.
    static let placeholder = LinearGradient(
        colors: [Color(white: 0.2), Color(white: 0.11)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

/// Spacing shared by the screens.
enum Metrics {
    /// From the screen's edge to the content.
    static let margin: CGFloat = 24
    /// A poster on a shelf that scrolls sideways.
    static let shelfCard: CGFloat = 150
    /// The narrowest poster in a grid; columns grow up to `gridCardMax` to fill the width.
    static let gridCardMin: CGFloat = 150
    static let gridCardMax: CGFloat = 200
}

extension View {
    /// Every screen sits on the navy gradient, also behind the navigation bar.
    func screenBackground() -> some View {
        background(Brand.background.ignoresSafeArea())
    }
}

// MARK: Flow

/// Lays its views out in lines like words, starting a new line when the width runs out:
/// buttons keep their full labels on a narrow screen instead of being squeezed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = arrange(subviews, width: proposal.width ?? .infinity)
        let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: proposal.width ?? lines.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in line.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                // A view wider than the whole line gets the line's width, and truncates.
                let width = min(size.width, bounds.width)
                // Centered in its line, so a link sits level with the buttons beside it.
                let origin = CGPoint(x: x, y: y + (line.height - size.height) / 2)
                subviews[index].place(at: origin, proposal: ProposedViewSize(width: width, height: size.height))
                x += width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    private struct Line {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Line] {
        var lines: [Line] = []
        var line = Line()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let itemWidth = min(size.width, width)
            if !line.indices.isEmpty, line.width + spacing + itemWidth > width {
                lines.append(line)
                line = Line()
            }
            line.width += (line.indices.isEmpty ? 0 : spacing) + itemWidth
            line.height = max(line.height, size.height)
            line.indices.append(index)
        }
        if !line.indices.isEmpty { lines.append(line) }
        return lines
    }
}

// MARK: Posters

/// Decoded posters kept in memory so rows scrolling back into view show them at once.
enum PosterCache {
    private static let cache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()

    static func image(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    static func removeAll() {
        cache.removeAllObjects()
    }

    static func store(_ image: UIImage, for url: URL) {
        let pixels = image.size.width * image.scale * image.size.height * image.scale
        cache.setObject(image, forKey: url as NSURL, cost: Int(pixels) * 4)
    }
}

/// Loads a poster and retries a load that was cancelled because the view scrolled away.
struct PosterImage: View {
    let url: URL?

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image = url.flatMap(PosterCache.image(for:)) ?? image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .transition(.opacity)
            } else {
                ZStack {
                    Brand.placeholder
                    if failed {
                        Image(systemName: "film").font(.system(size: 28)).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .clipped()
        .task(id: url) { await load() }
    }

    private func load() async {
        guard let url else {
            failed = true
            return
        }
        if let cached = PosterCache.image(for: url) {
            image = cached
            return
        }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let decoded = UIImage(data: data) else {
                failed = true
                return
            }
            // Decoded off the main thread, so shelves scroll without stutter.
            let prepared = await decoded.byPreparingForDisplay() ?? decoded
            PosterCache.store(prepared, for: url)
            withAnimation(.easeOut(duration: 0.2)) { image = prepared }
        } catch {
            if !error.isCancellation { failed = true }
        }
    }
}

/// An entry of a poster's long-press menu, e.g. "remove from this list".
struct CardAction: Identifiable {
    let title: LocalizedStringKey
    let systemImage: String
    var isDestructive = false
    let perform: () -> Void

    let id = UUID()
}

extension View {
    @ViewBuilder
    func cardActions(_ actions: [CardAction]) -> some View {
        if actions.isEmpty {
            self
        } else {
            contextMenu {
                ForEach(actions) { action in
                    Button(role: action.isDestructive ? .destructive : nil, action: action.perform) {
                        Label(action.title, systemImage: action.systemImage)
                    }
                }
            }
        }
    }
}

struct PosterCard: View {
    let item: MediaItem
    /// nil fills the grid column.
    var width: CGFloat? = Metrics.shelfCard
    /// Shown on a long press; no menu when empty.
    var actions: [CardAction] = []

    var body: some View {
        NavigationLink(value: item) {
            VStack(alignment: .leading, spacing: 8) {
                Color.clear
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .overlay { PosterImage(url: item.posterURL) }
                    .overlay(alignment: .topTrailing) { KindBadge(kind: item.kind) }
                    .overlay(alignment: .bottomLeading) {
                        if let badge = item.badge {
                            Text(badge)
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(1)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .foregroundStyle(.white)
                                .background(.black.opacity(0.75), in: Capsule())
                                .padding(7)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Brand.stroke))
                    .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 10))
                    .hoverEffect(.lift)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(width: width, alignment: .leading)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .cardActions(actions)
    }
}

/// A titled shelf of posters that scrolls sideways. The title is plain text, or any view, like the home's
/// "Новые …" with its section links.
struct MediaRow<Title: View>: View {
    let items: [MediaItem]
    let actions: (MediaItem) -> [CardAction]
    let title: Title

    init(items: [MediaItem], actions: @escaping (MediaItem) -> [CardAction] = { _ in [] }, @ViewBuilder title: () -> Title) {
        self.items = items
        self.actions = actions
        self.title = title()
    }

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                title
                    .font(.title2.bold())
                    .padding(.horizontal, Metrics.margin)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 18) {
                        ForEach(items) { item in
                            PosterCard(item: item, width: Metrics.shelfCard, actions: actions(item))
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, 6)
                }
                .contentMargins(.horizontal, Metrics.margin, for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
            }
        }
    }
}

extension MediaRow where Title == Text {
    init(title: String, items: [MediaItem], actions: @escaping (MediaItem) -> [CardAction] = { _ in [] }) {
        self.init(items: items, actions: actions) { Text(title) }
    }
}

/// A grid of posters that asks for more when its last item appears.
struct MediaGrid: View {
    let items: [MediaItem]
    var onReachEnd: () async -> Void = {}
    var actions: (MediaItem) -> [CardAction] = { _ in [] }

    private let columns = [GridItem(.adaptive(minimum: Metrics.gridCardMin, maximum: Metrics.gridCardMax), spacing: 20, alignment: .top)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 26) {
            ForEach(items) { item in
                PosterCard(item: item, width: nil, actions: actions(item))
                    .onAppear {
                        if item.id == items.last?.id {
                            Task { await onReachEnd() }
                        }
                    }
            }
        }
    }
}

// MARK: States

struct ErrorStateView: View {
    let error: Error
    let retry: () async -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 40))
                .foregroundStyle(Brand.gold)
            Text(error.localizedDescription)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
            Button("Повторить") { Task { await retry() } }
                .buttonStyle(.bordered)
        }
        .padding(40)
    }
}

struct EmptyStateView: View {
    let text: LocalizedStringKey
    var icon = "tray"

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 40)).foregroundStyle(.secondary)
            Text(text)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
        }
        .padding(40)
    }
}

/// Footer for paged grids: spinner, error with retry, or empty state.
struct PagedFooter: View {
    let loader: PagedLoader
    var emptyText: LocalizedStringKey = "Ничего не найдено"

    var body: some View {
        Group {
            if loader.isLoading {
                ProgressView().padding(30)
            } else if let error = loader.error {
                ErrorStateView(error: error) { await loader.loadMore() }
            } else if loader.items.isEmpty, !loader.hasMore {
                EmptyStateView(text: emptyText)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// A capsule button for the filters above a list: genre, sort, year.
struct FilterMenu<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu(content: content) {
            Label(title, systemImage: systemImage)
                .lineLimit(1)
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
    }
}

/// A menu item with a checkmark on the chosen one.
struct ChoiceLabel: View {
    let title: String
    let isOn: Bool

    var body: some View {
        if isOn {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }
}

extension View {
    /// Details pages and site lists open inside the current section's navigation stack.
    func mediaDestinations() -> some View {
        navigationDestination(for: MediaItem.self) { DetailsView(item: $0) }
            .navigationDestination(for: Listing.self) { ListingView(listing: $0) }
            .navigationDestination(for: PersonLink.self) { PersonView(person: $0) }
    }
}

extension Double {
    /// `754` → `12:34`, `3723` → `1:02:03`.
    var playbackTime: String {
        let total = Int(self)
        let hours = total / 3600, minutes = total / 60 % 60, seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }
}
