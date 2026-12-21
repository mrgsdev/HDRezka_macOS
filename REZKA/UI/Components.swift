import AppKit
import SwiftUI

// MARK: Flow

/// Lays its views out in lines like words, starting a new line when the width runs out:
/// every chip in view without scrolling sideways, which a mouse wheel can't do, and buttons
/// that keep their full labels in a narrow window instead of being squeezed.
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
    private static let cache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()

    static func image(for url: URL) -> NSImage? {
        cache.object(forKey: url as NSURL)
    }

    static func removeAll() {
        cache.removeAllObjects()
    }

    static func store(_ image: NSImage, for url: URL) {
        let pixels = image.representations.first.map { $0.pixelsWide * $0.pixelsHigh } ?? 0
        cache.setObject(image, forKey: url as NSURL, cost: pixels * 4)
    }
}

/// Loads a poster and retries a load that was cancelled because the view scrolled away.
/// Until it comes, a soft light runs over the empty frame; then the picture settles in.
struct PosterImage: View {
    let url: URL?

    @State private var image: NSImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image = url.flatMap(PosterCache.image(for:)) ?? image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .transition(DesignVersion.isClassicLayout ? .opacity : .opacity.combined(with: .scale(scale: 1.04)))
            } else {
                ZStack {
                    Brand.placeholder
                    if failed {
                        Image(systemName: "film")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(.tertiary)
                    }
                }
                .shimmer(isActive: !failed && !DesignVersion.isClassicLayout)
            }
        }
        .clipped()
        .task(id: url) { await load() }
    }

    private func load() async {
        // «Минимум» loads no picture: whatever still shows a poster's frame keeps it empty.
        guard !DesignVersion.isText else { return }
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
            let loaded = DesignVersion.isStill ? await PosterDecoder.downsampled(data) : NSImage(data: data)
            guard let decoded = loaded else {
                failed = true
                return
            }
            PosterCache.store(decoded, for: url)
            withAnimation(.easeOut(duration: DesignVersion.isClassicLayout ? 0.2 : 0.45)) { image = decoded }
        } catch {
            if !error.isCancellation { failed = true }
        }
    }
}

/// An entry of a poster's context menu, e.g. "remove from this list".
struct CardAction: Identifiable {
    let title: LocalizedStringKey
    let systemImage: String
    var isDestructive = false
    let perform: () -> Void

    let id = UUID()
}

/// The Mac counterpart of tvOS focus: under the mouse pointer a card rises toward the viewer, catches
/// light from above, and a glint runs across it once.
struct HoverLift: ViewModifier {
    var cornerRadius: CGFloat = Radius.card
    var scale: CGFloat = 1.045

    @State private var isHovered = false
    /// Where the glint is: 0 before the card's left edge, 1 past its right one.
    @State private var glint: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if DesignVersion.isStill {
            // Still under the pointer: no hover to track and nothing to redraw.
            content
        } else if DesignVersion.isClassicLayout {
            content.modifier(ClassicHoverLift())
        } else {
            lift(content)
        }
    }

    private func lift(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let isDark = colorScheme == .dark
        return content
            .overlay {
                LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0)], startPoint: .top, endPoint: .center)
                    .clipShape(shape)
                    .opacity(isHovered ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .overlay {
                if !reduceMotion {
                    GeometryReader { proxy in
                        let size = proxy.size
                        LinearGradient(colors: [.white.opacity(0), .white.opacity(0.26), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: size.width * 0.4, height: size.height * 1.5)
                            .rotationEffect(.degrees(16))
                            .offset(x: -size.width * 0.8 + glint * size.width * 1.9, y: -size.height * 0.25)
                    }
                    .clipShape(shape)
                    .allowsHitTesting(false)
                }
            }
            .shadow(
                color: .black.opacity(isHovered ? (isDark ? 0.55 : 0.22) : (isDark ? 0.32 : 0.1)),
                radius: isHovered ? 20 : 6,
                y: isHovered ? 12 : 3
            )
            .scaleEffect(isHovered && !reduceMotion ? scale : 1)
            .animation(Motion.hover, value: isHovered)
            .onHover { inside in
                isHovered = inside
                guard !reduceMotion else { return }
                if inside {
                    withAnimation(.easeOut(duration: 0.8)) { glint = 1 }
                } else {
                    var reset = Transaction()
                    reset.disablesAnimations = true
                    withTransaction(reset) { glint = 0 }
                }
            }
    }
}

/// Fades a view in and slides it into place the first time it shows: posters as a shelf or a grid
/// comes in, a page's header as it opens. Only fades when the system asks for less motion.
struct Reveal: ViewModifier {
    var delay: Double = 0
    var edge: Edge = .bottom
    var distance: CGFloat = 18

    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        // The first design brought things in at once.
        if DesignVersion.isClassicLayout {
            content
        } else {
            revealing(content)
        }
    }

    private func revealing(_ content: Content) -> some View {
        let offset = isShown || reduceMotion ? 0 : distance
        return content
            .opacity(isShown ? 1 : 0)
            .offset(x: edge == .trailing ? offset : edge == .leading ? -offset : 0,
                    y: edge == .bottom ? offset : edge == .top ? -offset : 0)
            .onAppear {
                guard !isShown else { return }
                withAnimation(reduceMotion ? Motion.fade : Motion.reveal.delay(delay)) { isShown = true }
            }
    }
}

extension View {
    func hoverLift(cornerRadius: CGFloat = Radius.card, scale: CGFloat = 1.045) -> some View {
        modifier(HoverLift(cornerRadius: cornerRadius, scale: scale))
    }

    func reveal(delay: Double = 0, from edge: Edge = .bottom, distance: CGFloat = 18) -> some View {
        modifier(Reveal(delay: delay, edge: edge, distance: distance))
    }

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
    /// Nil fills the width it is given, as in a grid whose columns stretch with the window.
    var width: CGFloat? = Metrics.posterWidth
    /// Shown on right-click; no menu when empty.
    var actions: [CardAction] = []

    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout {
            ClassicPosterCard(item: item, width: width ?? 170, actions: actions)
        } else {
            card
        }
    }

    private var card: some View {
        NavigationLink(value: item) {
            VStack(alignment: .leading, spacing: 10) {
                Color.clear
                    .frame(width: width, height: width.map { $0 * 1.5 })
                    .aspectRatio(2 / 3, contentMode: .fit)
                    .overlay { PosterImage(url: item.posterURL) }
                    .overlay(alignment: .bottomLeading) {
                        if let badge = item.badge {
                            // On the poster itself, so white in both themes, over a shade that keeps it readable.
                            Text(badge)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .padding(.bottom, 9)
                                .padding(.top, 28)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(LinearGradient(colors: [.black.opacity(0), .black.opacity(0.78)], startPoint: .top, endPoint: .bottom))
                        }
                    }
                    .overlay(alignment: .topTrailing) { KindBadge(item: item) }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Brand.stroke))
                    .hoverLift()

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(2)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 2)
            }
            .frame(width: width, alignment: .leading)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.title)
        .cardActions(actions)
    }
}

/// A titled shelf of posters that scrolls sideways. The title is plain text, or any view, like the home's
/// "Новые …" with its section links.
///
/// A mouse wheel scrolls the page, not the shelf: taking it over here would leave the page no place to
/// scroll from, shelves cover most of it. So, as in the site's slider, arrows on the edges turn the shelf
/// a screen at a time, shown while the pointer is over it; ⇧ with the wheel turns it a poster at a time,
/// and a trackpad scrolls it sideways as usual.
///
/// The posters come in one after another from the right as the shelf first shows, and the ones cut
/// by the shelf's edges dim a little, so it reads as a strip that goes on.
struct MediaRow<Title: View>: View {
    private let allItems: [MediaItem]
    /// Without what kid mode hides.
    private var items: [MediaItem] { allItems.filter(ParentalControl.shared.allows) }
    let actions: (MediaItem) -> [CardAction]
    let title: Title
    /// The title stays with no posters to show: it is where they are picked, as in the newest shelf.
    private let keepsTitle: Bool

    /// The first poster in view; follows trackpad scrolling too.
    @State private var position: MediaItem.ID?
    @State private var isHovered = false
    @State private var width: CGFloat = 0
    @State private var wheelMonitor: Any?
    /// Wheel travel not yet turned into a whole poster.
    @State private var wheelTravel: CGFloat = 0

    // Computed: a generic type can't store statics.
    private static var cardWidth: CGFloat { Metrics.posterWidth }
    private static var spacing: CGFloat { Metrics.posterGap }
    private static var margin: CGFloat { Metrics.margin }
    private static var arrowSize: CGFloat { 40 }

    init(items: [MediaItem], keepsTitle: Bool = false, actions: @escaping (MediaItem) -> [CardAction] = { _ in [] }, @ViewBuilder title: () -> Title) {
        self.allItems = items
        self.keepsTitle = keepsTitle
        self.actions = actions
        self.title = title()
    }

    /// Kid mode may hide every card: then the shelf, title and all, is left out.
    @ViewBuilder
    var body: some View {
        if keepsTitle, items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                title
                    .font(DesignVersion.isText ? .title3.weight(.semibold) : DesignVersion.isClassicLayout ? .title2.bold() : .sectionTitle)
                Text("Здесь пока ничего нет")
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, DesignVersion.isClassicLayout ? 28 : Self.margin)
        } else if DesignVersion.isText {
            if !items.isEmpty {
                TextShelf(items: items, actions: actions, title: title)
            }
        } else if DesignVersion.isClassicLayout {
            ClassicMediaRow(items: allItems, actions: actions) { title }
        } else if !items.isEmpty {
            shelf
        }
    }

    private var shelf: some View {
        VStack(alignment: .leading, spacing: 6) {
            title
                .font(.sectionTitle)
                .padding(.horizontal, Self.margin)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Self.spacing) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        PosterCard(item: item, width: Self.cardWidth, actions: actions(item))
                            .reveal(delay: Motion.stagger(index), from: .trailing, distance: 36)
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                content
                                    .opacity(phase.isIdentity ? 1 : 0.5)
                                    .scaleEffect(phase.isIdentity ? 1 : 0.96, anchor: .bottom)
                            }
                    }
                }
                .scrollTargetLayout()
                // Room for a lifted poster's shadow, which the scroll view would cut off.
                .padding(.vertical, 16)
            }
            .contentMargins(.horizontal, Self.margin, for: .scrollContent)
            .scrollPosition(id: $position, anchor: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .overlay(alignment: .topLeading) {
                if isHovered, firstIndex > 0 { arrow(back: true) }
            }
            .overlay(alignment: .topTrailing) {
                if isHovered, firstIndex + pageSize < items.count { arrow(back: false) }
            }
            .onHover { inside in
                isHovered = inside
                if inside { watchShiftWheel() } else { stopWatchingShiftWheel() }
            }
            .onDisappear { stopWatchingShiftWheel() }
            .animation(Motion.hover, value: isHovered)
        }
    }

    /// How many posters fit in the visible width.
    private var pageSize: Int {
        max(1, Int((width - 2 * Self.margin + Self.spacing) / (Self.cardWidth + Self.spacing)))
    }

    private var firstIndex: Int {
        position.flatMap { id in items.firstIndex { $0.id == id } } ?? 0
    }

    /// Moves the shelf by whole posters; the last page is a full one, not a lone poster at the edge.
    private func move(by posters: Int) {
        let target = min(max(firstIndex + posters, 0), max(items.count - pageSize, 0))
        guard items.indices.contains(target) else { return }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.9)) { position = items[target].id }
    }

    /// While the pointer is over the shelf, ⇧ with the wheel turns it instead of the page. A wheel the
    /// system already turned sideways, or a trackpad, has a horizontal delta and is left to the scroll view.
    private func watchShiftWheel() {
        guard wheelMonitor == nil else { return }
        wheelMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard event.modifierFlags.contains(.shift), event.scrollingDeltaX == 0, event.scrollingDeltaY != 0 else { return event }
            // A notched wheel counts lines, one per click; a smooth one counts points.
            let perPoster: CGFloat = event.hasPreciseScrollingDeltas ? 80 : 1
            wheelTravel += event.scrollingDeltaY
            let posters = Int(wheelTravel / perPoster)
            if posters != 0 {
                wheelTravel -= CGFloat(posters) * perPoster
                // Down, or toward the user, moves on.
                move(by: -posters)
            }
            return nil
        }
    }

    private func stopWatchingShiftWheel() {
        if let wheelMonitor { NSEvent.removeMonitor(wheelMonitor) }
        wheelMonitor = nil
        wheelTravel = 0
    }

    private func arrow(back: Bool) -> some View {
        Button {
            move(by: back ? -pageSize : pageSize)
        } label: {
            Image(systemName: back ? "chevron.left" : "chevron.right")
        }
        .buttonStyle(CircleButtonStyle(size: Self.arrowSize))
        .help(back ? "Назад" : "Дальше")
        .accessibilityLabel(back ? "Назад" : "Дальше")
        // Level with the middle of the posters.
        .padding(.top, 16 + (Self.cardWidth * 1.5 - Self.arrowSize) / 2)
        .padding(.horizontal, 10)
        .transition(.opacity.combined(with: .scale(scale: 0.8)))
    }
}

extension MediaRow where Title == Text {
    init(title: String, items: [MediaItem], actions: @escaping (MediaItem) -> [CardAction] = { _ in [] }) {
        // Shelf titles such as "Новинки" are app text kept as plain strings; this finds their translation.
        self.init(items: items, actions: actions) { Text(LocalizedStringKey(title)) }
    }
}

/// A grid of posters that asks for more when its last item appears. Each row rises into place as it
/// first comes into view.
struct MediaGrid: View {
    let items: [MediaItem]
    var onReachEnd: () async -> Void = {}
    var actions: (MediaItem) -> [CardAction] = { _ in [] }

    /// Without what kid mode hides.
    private var visible: [MediaItem] { items.filter(ParentalControl.shared.allows) }

    /// Pages loaded on its own while kid mode hid nearly everything.
    @State private var extraPages = 0
    private static let maxExtraPages = 6

    /// As many columns as fit, stretched to the window's width so no gap is left on the right.
    static let columns = [GridItem(.adaptive(minimum: Metrics.posterWidth, maximum: Metrics.posterWidth * 1.3), spacing: Metrics.posterGap, alignment: .top)]

    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout, !DesignVersion.isText {
            ClassicMediaGrid(items: items, onReachEnd: onReachEnd, actions: actions)
        } else {
            grid
        }
    }

    private var grid: some View {
        Group {
            if !items.isEmpty, visible.isEmpty, extraPages >= Self.maxExtraPages || ParentalControl.shared.limit == nil {
                KidModeEmptyView()
            } else if DesignVersion.isText {
                // «Минимум»: one title to a line, with the same look further when kid mode hides most.
                TextList(items: visible, onReachEnd: onReachEnd, actions: actions)
            } else {
                LazyVGrid(columns: Self.columns, alignment: .leading, spacing: Metrics.gridRowSpacing) {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, item in
                        PosterCard(item: item, width: nil, actions: actions(item))
                            // A wave along each row; a row further down comes as the page scrolls to it.
                            .reveal(delay: Motion.stagger(index % 8, step: 0.035))
                            .onAppear {
                                if item.id == visible.last?.id {
                                    Task { await onReachEnd() }
                                }
                            }
                    }
                }
            }
        }
        // With only a few cards let through, nothing would scroll to the end to load more: look a few
        // pages further before saying there is nothing for this age.
        .task(id: items.count) {
            guard ParentalControl.shared.isOn, !items.isEmpty, visible.count < 12, extraPages < Self.maxExtraPages else { return }
            extraPages += 1
            await onReachEnd()
            // New titles start this over, and this task with it. Still here a moment later with nothing
            // to show, the list has ended. With cards in view the last one may be loading the page.
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled, visible.isEmpty else { return }
            extraPages = Self.maxExtraPages
        }
    }
}

// MARK: States

/// An icon in a soft round well, over the words of an empty or failed state.
private struct StateIcon: View {
    let systemName: String
    var tint: Color = .secondary

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 30, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 76, height: 76)
            .background(Brand.panel, in: Circle())
            .overlay(Circle().strokeBorder(Brand.stroke))
    }
}

struct ErrorStateView: View {
    let error: Error
    let retry: () async -> Void

    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout {
            ClassicErrorStateView(error: error, retry: retry)
        } else {
            state
        }
    }

    private var state: some View {
        VStack(spacing: 18) {
            StateIcon(systemName: "exclamationmark.triangle.fill", tint: Brand.gold)
            Text(error.localizedDescription)
                .font(.body)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
            Button {
                Task { await retry() }
            } label: {
                Label("Повторить", systemImage: "arrow.clockwise")
            }
            .buttonStyle(GlassButtonStyle(height: 34))
        }
        .padding(40)
        .reveal(distance: 10)
    }
}

struct EmptyStateView: View {
    let text: LocalizedStringKey
    var icon = "tray"

    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout {
            ClassicEmptyStateView(text: text, icon: icon)
        } else {
            state
        }
    }

    private var state: some View {
        VStack(spacing: 18) {
            StateIcon(systemName: icon)
            Text(text)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
        }
        .padding(40)
        .reveal(distance: 10)
    }
}

/// Where kid mode has hidden every title: says so, and where the age is changed.
struct KidModeEmptyView: View {
    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout {
            ClassicKidModeEmptyView()
        } else {
            state
        }
    }

    private var state: some View {
        VStack(spacing: 14) {
            StateIcon(systemName: "lock.shield")
                .padding(.bottom, 4)
            Text("Для выбранного возраста здесь ничего нет")
                .font(.title3.weight(.semibold))
            Text("Детский режим скрывает фильмы и сериалы старше \(ParentalControl.shared.limit?.title ?? ""). Возраст меняется в Настройках.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
        }
        .padding(40)
        .frame(maxWidth: .infinity)
        .reveal(distance: 10)
    }
}

/// Footer for paged grids: empty posters while the first page loads, a spinner for the next ones,
/// an error with retry, or the empty state.
struct PagedFooter: View {
    let loader: PagedLoader
    var emptyText: LocalizedStringKey = "Ничего не найдено"

    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout {
            ClassicPagedFooter(loader: loader, emptyText: emptyText)
        } else {
            footer
        }
    }

    private var footer: some View {
        Group {
            if loader.isLoading, loader.items.isEmpty {
                SkeletonGrid()
            } else if loader.isLoading {
                SpinnerRing(size: 26).padding(30)
            } else if let error = loader.error {
                ErrorStateView(error: error) { await loader.loadMore() }
            } else if loader.items.isEmpty, !loader.hasMore {
                EmptyStateView(text: emptyText)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

extension View {
    /// Details pages and site lists open inside the current section's navigation stack.
    func mediaDestinations() -> some View {
        navigationDestination(for: MediaItem.self) { DetailsView(item: $0) }
            .navigationDestination(for: Listing.self) { ListingView(listing: $0) }
            .navigationDestination(for: PersonLink.self) { PersonView(person: $0) }
            .navigationDestination(for: FilmPassportLink.self) { _ in FilmPassportView() }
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
