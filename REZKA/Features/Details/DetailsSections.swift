import SwiftUI

// MARK: Dub popularity

/// "Не можешь выбрать озвучку?" next to the dub menu. Like the site's tooltip, the table opens on hover
/// and stays while the pointer is on the link or the table; a click works too. A row picks that dub.
struct DubPopularityLink: View {
    let popularity: DubPopularity
    let translators: [Translator]
    let current: Translator?
    let onSelect: (Translator) -> Void

    @State private var isShown = false
    @State private var overLink = false
    @State private var overTable = false

    var body: some View {
        link
            .onHover { inside in
                overLink = inside
                hoverChanged()
            }
            .popover(isPresented: $isShown, arrowEdge: .bottom) {
                DubPopularityTable(popularity: popularity, translators: translators, current: current) { translator in
                    isShown = false
                    onSelect(translator)
                }
                .onHover { inside in
                    overTable = inside
                    hoverChanged()
                }
                // Closed by a click on a row, the table goes from under the pointer and never hears it leave.
                .onDisappear { overTable = false }
            }
    }

    @ViewBuilder
    private var link: some View {
        if DesignVersion.isClassicLayout {
            Button("Не можешь выбрать озвучку?") { isShown.toggle() }
                .linkStyleKeepingPalette()
                .controlSize(.regular)
        } else {
            Button { isShown.toggle() } label: {
                Text("Не можешь выбрать озвучку?")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Brand.rose)
                    .underline(overLink, color: Brand.rose.opacity(0.6))
                    .frame(height: 38)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    /// A short pause either way: passing over the link doesn't open the table, and moving
    /// from the link onto the table doesn't close it.
    private func hoverChanged() {
        let opening = overLink || overTable
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(opening ? 250 : 350))
            if opening, overLink || overTable {
                isShown = true
            } else if !opening, !overLink, !overTable {
                isShown = false
            }
        }
    }
}

private struct DubPopularityTable: View {
    let popularity: DubPopularity
    let translators: [Translator]
    let current: Translator?
    let onSelect: (Translator) -> Void


    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(popularity.title)
                .font(.title3.bold())
            VStack(spacing: 4) {
                ForEach(popularity.entries) { row($0) }
            }
            if !popularity.note.isEmpty {
                Text(popularity.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(width: 520)
    }

    private func row(_ entry: DubPopularity.Entry) -> some View {
        let translator = translators.first { $0.name == entry.name }
        let isCurrent = translator != nil && translator == current
        return Button {
            if let translator { onSelect(translator) }
        } label: {
            HStack(spacing: 6) {
                Text(entry.name)
                    .fontWeight(isCurrent ? .bold : .medium)
                    .lineLimit(1)
                if isCurrent {
                    Image(systemName: "checkmark")
                } else if translator?.isPremium == true {
                    Image(systemName: "crown.fill").foregroundStyle(.orange)
                }
                Spacer(minLength: 12)
                // "42,59%" as on the site; the Russian percent format would put a space before the sign.
                Text(entry.percent.formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.locale)) + "%")
                    .fontWeight(.semibold)
                    .monospacedDigit()
            }
            .font(.callout)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(alignment: .leading) {
                GeometryReader { proxy in
                    Group {
                        if DesignVersion.isClassicLayout {
                            Color.accentColor.opacity(0.35)
                        } else {
                            LinearGradient(colors: [Brand.rose.opacity(0.22), Brand.rose.opacity(0.42)], startPoint: .leading, endPoint: .trailing)
                        }
                    }
                    .frame(width: proxy.size.width * min(max(entry.percent, 0), 100) / 100)
                }
            }
            .background(Brand.panel)
            .clipShape(RoundedRectangle(cornerRadius: DesignVersion.isClassicLayout ? 6 : Radius.small, style: DesignVersion.isClassicLayout ? .circular : .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(translator == nil)
        .help(translator == nil ? "Этой озвучки нет среди доступных для просмотра" : "Смотреть в этой озвучке")
    }
}

// MARK: Rating

/// The site's rating as ten stars filled to the average, like on the site. Until the account votes,
/// hovering a star previews that score and clicking it asks to vote.
struct SiteRatingView: View {
    let rating: SiteRating
    let myRating: Int?
    let isRating: Bool
    let onRate: (Int) -> Void

    @State private var hovered: Int?


    var body: some View {
        // A narrow window drops the idle hint first, then moves the votes under the stars;
        // nothing gets squeezed into a column.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                stars
                average
                votes
                status(showsHint: true)
            }
            HStack(spacing: 12) {
                stars
                average
                votes
                status(showsHint: false)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    stars
                    average
                }
                HStack(spacing: 12) {
                    votes
                    status(showsHint: false)
                }
            }
        }
        .animation(.easeOut(duration: 0.12), value: hovered)
    }

    private var average: some View {
        Text(rating.value.formatted(.number.precision(.fractionLength(2)).locale(AppLanguage.locale)))
            .font(.headline.monospacedDigit())
    }

    private var votes: some View {
        Text("\(rating.votes.formatted(.number.locale(AppLanguage.locale))) \(Self.votesWord(rating.votes))")
            .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func status(showsHint: Bool) -> some View {
        Group {
            if isRating {
                ProgressView().controlSize(.small)
            } else if let hovered {
                Text("Оценить на \(hovered)").foregroundStyle(Color.accentColor)
            } else if let myRating {
                Label("Ваша оценка: \(myRating)", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else if !rating.canVote {
                Label("Вы уже оценили", systemImage: "checkmark.circle").foregroundStyle(.secondary)
            } else if showsHint {
                Text("Наведите на звёзды, чтобы оценить").foregroundStyle(.tertiary)
            }
        }
        .font(.callout)
        .lineLimit(1)
    }

    private var row: some View {
        HStack(spacing: 3) {
            ForEach(1...10, id: \.self) { _ in
                Image(systemName: "star.fill")
            }
        }
        .font(.system(size: 17))
    }

    private var stars: some View {
        row
            .foregroundStyle(Color.primary.opacity(0.18))
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Rectangle()
                        .fill(hovered == nil ? Brand.gold : Color.accentColor)
                        .frame(width: proxy.size.width * fill)
                }
                .mask(row)
                .allowsHitTesting(false)
            }
            .overlay {
                if rating.canVote, myRating == nil, !isRating {
                    HStack(spacing: 0) {
                        ForEach(1...10, id: \.self) { score in
                            Color.clear
                                .contentShape(Rectangle())
                                .onHover { inside in
                                    if inside { hovered = score } else if hovered == score { hovered = nil }
                                }
                                .onTapGesture { onRate(score) }
                                .help("Оценить на \(score)")
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Рейтинг на сайте")
            .accessibilityValue("\(rating.value.formatted(.number.precision(.fractionLength(2)).locale(AppLanguage.locale))) из 10")
            // The stars take a vote only from the pointer: VoiceOver gets them as actions, each asking
            // first, as a click does.
            .accessibilityActions {
                if rating.canVote, myRating == nil, !isRating {
                    ForEach(1...10, id: \.self) { score in
                        Button("Оценить на \(score)") { onRate(score) }
                    }
                }
            }
            .accessibilityIdentifier("siteRating")
    }

    /// The hovered score, or the average; star N ends at N tenths of the row.
    private var fill: CGFloat {
        CGFloat(hovered.map(Double.init) ?? min(max(rating.value, 0), 10)) / 10
    }

    /// Russian has three plural forms and English two; the number is formatted separately, with grouping.
    private static func votesWord(_ count: Int) -> String {
        guard AppLanguage.isRussian else { return count == 1 ? "vote" : "votes" }
        let tens = count % 100, ones = count % 10
        if (11...14).contains(tens) { return "голосов" }
        switch ones {
        case 1: return "голос"
        case 2...4: return "голоса"
        default: return "голосов"
        }
    }
}

// MARK: Episodes

struct EpisodesSection: View {
    let model: DetailsModel
    let details: MediaDetails
    @Environment(WatchProgressStore.self) private var progress

    private let columns = [GridItem(.adaptive(minimum: 200, maximum: 240), spacing: 16, alignment: .top)]

    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout {
            classicBody
        } else {
            cinemaBody
        }
    }

    @ViewBuilder
    private var cinemaBody: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionHeader(Text("Серии")) {
                if model.seasons.count == 1, let season = model.selectedSeason {
                    Text(season.title)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
            if model.seasons.count > 1 {
                ChoiceChips(
                    options: model.seasons.map { ($0.id, $0.title) },
                    selection: Binding(
                        get: { model.selectedSeason?.id ?? "" },
                        set: { model.selectedSeasonId = $0 }
                    )
                )
            }

            if model.isLoadingEpisodes {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(0..<6, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                            .fill(Brand.placeholder)
                            .frame(height: 118)
                            .shimmer()
                            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    }
                }
                .accessibilityHidden(true)
            } else if let error = model.episodesError {
                Text(error.localizedDescription)
                    .foregroundStyle(.secondary)
            } else if let season = model.selectedSeason {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(Array(season.episodes.enumerated()), id: \.element.id) { index, episode in
                        let scheduled = model.scheduleEpisode(for: episode)
                        EpisodeCard(
                            episode: episode,
                            entry: progress.entry(postId: details.postId, seasonId: episode.seasonId, episodeId: episode.id),
                            isWatched: scheduled.map { model.watchedEpisodes.contains($0.id) } ?? false,
                            onToggleWatched: scheduled.map { scheduled in { Task { await model.toggleWatched(scheduled) } } }
                        ) {
                            model.play(episode: episode)
                        }
                        .reveal(delay: Motion.stagger(index, step: 0.025, cap: 16))
                    }
                }
                // A new season's cards come in afresh.
                .id(season.id)
            }
        }
        .padding(.horizontal, Metrics.margin)
    }

    // The first design's section, as it was.
    @ViewBuilder
    private var classicBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                SectionTitle(text: "Серии")
                    .padding(.trailing, -28)
                if model.seasons.count > 1 {
                    Picker("Сезон", selection: Binding(
                        get: { model.selectedSeason?.id ?? "" },
                        set: { model.selectedSeasonId = $0 }
                    )) {
                        ForEach(model.seasons) { Text($0.title).tag($0.id) }
                    }
                    .labelsHidden()
                    .fixedSize()
                } else if let season = model.selectedSeason {
                    Text(season.title).foregroundStyle(.secondary)
                }
            }
            .padding(.leading, 28)

            if model.isLoadingEpisodes {
                ProgressView().padding(.horizontal, 28)
            } else if let error = model.episodesError {
                Text(error.localizedDescription)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 28)
            } else if let season = model.selectedSeason, DesignVersion.isText {
                // «Минимум»: the episodes as lines, not tiles.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(season.episodes) { episode in
                        let scheduled = model.scheduleEpisode(for: episode)
                        TextEpisodeRow(
                            episode: episode,
                            entry: progress.entry(postId: details.postId, seasonId: episode.seasonId, episodeId: episode.id),
                            isWatched: scheduled.map { model.watchedEpisodes.contains($0.id) } ?? false,
                            onToggleWatched: scheduled.map { scheduled in { Task { await model.toggleWatched(scheduled) } } }
                        ) {
                            model.play(episode: episode)
                        }
                        Divider()
                    }
                }
                .frame(maxWidth: 900, alignment: .leading)
                .padding(.horizontal, 28)
            } else if let season = model.selectedSeason {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(season.episodes) { episode in
                        let scheduled = model.scheduleEpisode(for: episode)
                        ClassicEpisodeCard(
                            episode: episode,
                            entry: progress.entry(postId: details.postId, seasonId: episode.seasonId, episodeId: episode.id),
                            isWatched: scheduled.map { model.watchedEpisodes.contains($0.id) } ?? false,
                            onToggleWatched: scheduled.map { scheduled in { Task { await model.toggleWatched(scheduled) } } }
                        ) {
                            model.play(episode: episode)
                        }
                    }
                }
                .padding(.horizontal, 28)
            }
        }
    }
}

/// An episode as a wide tile: its name at the foot, a play mark that grows under the pointer, and
/// a rose line for how far it was watched.
private struct EpisodeCard: View {
    let episode: Episode
    let entry: WatchProgressStore.Entry?
    /// Marked "просмотрено" on the site.
    var isWatched = false
    /// Set when the episode is in the site's schedule, so its mark can be changed from the context menu.
    var onToggleWatched: (() -> Void)? = nil
    let action: () -> Void

    @State private var isHovered = false

    private var isFinished: Bool { entry?.isFinished == true || isWatched }

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                Brand.placeholder
                // A faint rose light from the corner, stronger under the pointer.
                RadialGradient(colors: [Brand.rose.opacity(isHovered ? 0.35 : 0.12), .clear], center: .topTrailing, startRadius: 0, endRadius: 220)
                Image(systemName: "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isHovered ? Color.white : Color.primary.opacity(0.5))
                    .frame(width: 40, height: 40)
                    .background(isHovered ? AnyShapeStyle(Brand.roseGradient) : AnyShapeStyle(Brand.panel), in: Circle())
                    .scaleEffect(isHovered ? 1.1 : 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.bottom, 18)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(episode.title)
                            .font(.system(size: 14, weight: .semibold))
                            .lineLimit(2)
                        Spacer(minLength: 6)
                        if isFinished {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .help("Просмотрено")
                        }
                    }
                    if let entry, !entry.isFinished, !isWatched {
                        GeometryReader { proxy in
                            Capsule()
                                .fill(Brand.panel)
                                .overlay(alignment: .leading) {
                                    Capsule()
                                        .fill(Brand.roseGradient)
                                        .frame(width: max(4, proxy.size.width * entry.fraction))
                                }
                        }
                        .frame(height: 4)
                        .accessibilityLabel("Просмотрено")
                        .accessibilityValue(Text(entry.fraction, format: .percent.precision(.fractionLength(0))))
                    }
                }
                .padding(12)
            }
            .frame(height: 118)
            .opacity(isFinished && !isHovered ? 0.72 : 1)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Brand.stroke))
            .hoverLift(scale: 1.03)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(Motion.hover, value: isHovered)
        .contextMenu {
            Button(action: action) {
                Label("Смотреть", systemImage: "play.fill")
            }
            if let onToggleWatched {
                Button(action: onToggleWatched) {
                    Label(isWatched ? "Снять отметку «просмотрено»" : "Отметить просмотренной",
                          systemImage: isWatched ? "eye.slash" : "eye")
                }
            }
        }
    }
}

// MARK: Schedule

/// The site's air-date table with a per-row button for the "просмотрено" mark.
struct ScheduleSection: View {
    let seasons: [ScheduleSeason]
    let model: DetailsModel

    @State private var seasonId: String?

    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout {
            classicBody
        } else {
            cinemaBody
        }
    }

    @ViewBuilder
    private var cinemaBody: some View {
        let season = seasons.first { $0.id == seasonId } ?? seasons[0]
        VStack(alignment: .leading, spacing: 18) {
            SectionHeader("График выхода серий")
            if seasons.count > 1 {
                ChoiceChips(
                    options: seasons.map { ($0.id, $0.title) },
                    selection: Binding(get: { season.id }, set: { seasonId = $0 })
                )
            }

            VStack(spacing: 0) {
                ForEach(season.episodes) { episode in
                    ScheduleRow(episode: episode, isWatched: model.watchedEpisodes.contains(episode.id)) {
                        Task { await model.toggleWatched(episode) }
                    }
                    if episode.id != season.episodes.last?.id {
                        Divider().opacity(0.5).padding(.leading, 16)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
            .surface()
            .frame(maxWidth: 1100, alignment: .leading)
        }
        .padding(.horizontal, Metrics.margin)
    }

    // The first design's section, as it was.
    @ViewBuilder
    private var classicBody: some View {
        let season = seasons.first { $0.id == seasonId } ?? seasons[0]
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                Text("График выхода серий")
                    .font(.title2.bold())
                if seasons.count > 1 {
                    Picker("Сезон", selection: Binding(get: { season.id }, set: { seasonId = $0 })) {
                        ForEach(seasons) { Text($0.title).tag($0.id) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }

            VStack(spacing: 0) {
                ForEach(season.episodes) { episode in
                    ClassicScheduleRow(episode: episode, isWatched: model.watchedEpisodes.contains(episode.id)) {
                        Task { await model.toggleWatched(episode) }
                    }
                    if episode.id != season.episodes.last?.id {
                        Divider().opacity(0.4)
                    }
                }
            }
            .background(Brand.panel, in: RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: 1100, alignment: .leading)
        }
        .padding(.horizontal, 28)
    }
}

private struct ScheduleRow: View {
    let episode: ScheduleEpisode
    let isWatched: Bool
    let onToggle: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 18) {
            Text(episode.label)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .frame(width: 90, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(episode.title.isEmpty ? String(localized: "Без названия") : episode.title)
                    .lineLimit(1)
                if let original = episode.originalTitle {
                    Text(original)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(episode.date)
                .foregroundStyle(.secondary)
            Label(episode.isReleased ? "Вышла" : "Ожидается",
                  systemImage: episode.isReleased ? "checkmark.circle.fill" : "clock")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(episode.isReleased ? .green : .orange)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background((episode.isReleased ? Color.green : Color.orange).opacity(0.12), in: Capsule())
                .frame(width: 120, alignment: .leading)
            Button(action: onToggle) {
                Label(isWatched ? "Просмотрено" : "Не просмотрено", systemImage: isWatched ? "eye.fill" : "eye.slash")
                    .frame(width: 140, alignment: .leading)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(isWatched ? Brand.rose : .secondary)
            .help(isWatched ? "Удалить эпизод из просмотренных" : "Отметить эпизод как просмотренный")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(isHovered ? Brand.hover : .clear)
        .onHover { isHovered = $0 }
        .animation(Motion.fade, value: isHovered)
    }
}

// MARK: Franchise

/// The parts as rows in one panel, like the schedule, so the page scrolls past them with the wheel.
/// A long franchise shows its first few until expanded.
struct FranchiseSection: View {
    let franchise: Franchise

    @State private var isExpanded = false
    private let collapsedCount = 6

    @ViewBuilder
    var body: some View {
        if DesignVersion.isClassicLayout {
            classicBody
        } else {
            cinemaBody
        }
    }

    @ViewBuilder
    private var cinemaBody: some View {
        let isCollapsible = franchise.parts.count > collapsedCount
        let parts = isCollapsible && !isExpanded ? Array(franchise.parts.prefix(collapsedCount)) : franchise.parts
        VStack(alignment: .leading, spacing: 18) {
            SectionHeader(verbatim: franchise.title)

            VStack(spacing: 0) {
                ForEach(parts) { part in
                    FranchiseRow(part: part)
                    if part.id != parts.last?.id || isCollapsible {
                        Divider().opacity(0.5).padding(.leading, 16)
                    }
                }
                if isCollapsible {
                    Button {
                        isExpanded.toggle()
                    } label: {
                        Label(isExpanded ? "Свернуть" : "Показать все (\(franchise.parts.count))",
                              systemImage: isExpanded ? "chevron.up" : "chevron.down")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Brand.rose)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
            .surface()
            .frame(maxWidth: 1100, alignment: .leading)
            .animation(Motion.reveal, value: isExpanded)
        }
        .padding(.horizontal, Metrics.margin)
    }

    // The first design's section, as it was.
    @ViewBuilder
    private var classicBody: some View {
        let isCollapsible = franchise.parts.count > collapsedCount
        let parts = isCollapsible && !isExpanded ? Array(franchise.parts.prefix(collapsedCount)) : franchise.parts
        VStack(alignment: .leading, spacing: 14) {
            Text(franchise.title)
                .font(.title2.bold())

            VStack(spacing: 0) {
                ForEach(parts) { part in
                    ClassicFranchiseRow(part: part)
                    if part.id != parts.last?.id || isCollapsible {
                        Divider().opacity(0.4)
                    }
                }
                if isCollapsible {
                    Button {
                        isExpanded.toggle()
                    } label: {
                        Label(isExpanded ? "Свернуть" : "Показать все (\(franchise.parts.count))",
                              systemImage: isExpanded ? "chevron.up" : "chevron.down")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Color.accentColor)
                }
            }
            .background(Brand.panel)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: 1100, alignment: .leading)
        }
        .padding(.horizontal, 28)
    }
}

/// A part of the franchise; the one being viewed is marked and not a link.
private struct FranchiseRow: View {
    let part: FranchisePart
    @State private var isHovered = false

    var body: some View {
        if let path = part.path {
            NavigationLink(value: MediaItem(path: path, title: part.title, subtitle: part.year, posterURL: nil, kind: .unknown, badge: nil)) {
                content
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
        } else {
            content
        }
    }

    private var content: some View {
        HStack(spacing: 18) {
            HStack(spacing: 8) {
                // The part being viewed: a rose dot, like a "you are here" mark.
                Circle()
                    .fill(part.isCurrent ? Brand.rose : .clear)
                    .frame(width: 6, height: 6)
                Text("Часть \(part.number)")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
            }
            .frame(width: 96, alignment: .leading)
            Text(part.title)
                .fontWeight(part.isCurrent ? .semibold : .regular)
                .lineLimit(1)
                .foregroundStyle(part.isCurrent ? Brand.rose : .primary)
                .help(part.title)
            Spacer()
            Text(part.year)
                .foregroundStyle(.secondary)
            Group {
                if part.isCurrent {
                    Text("Сейчас")
                        .font(.callout.bold())
                        .foregroundStyle(Brand.rose)
                } else if let rating = part.rating {
                    Label(rating, systemImage: "star.fill")
                        .font(.callout)
                        .foregroundStyle(Brand.gold)
                }
            }
            .frame(width: 80, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(isHovered ? Brand.hover : .clear)
        .animation(Motion.fade, value: isHovered)
        .contentShape(Rectangle())
    }
}

// MARK: Comments

struct CommentsSection: View {
    let model: DetailsModel
    let total: Int

    @AppStorage(CommentWriting.key) private var writesComments = false
    @State private var revealedSpoilers: Set<String> = []
    /// The reply or the change open under a review; one at a time.
    @State private var openComposer: CommentComposer.Mode?
    /// The account's own review «Удалить» asks about.
    @State private var pendingDelete: Comment?

    var body: some View {
        Group {
            if DesignVersion.isClassicLayout {
                classicBody
            } else {
                cinemaBody
            }
        }
        .confirmationDialog(
            "Удалить отзыв?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { comment in
            Button("Удалить", role: .destructive) {
                Task { await model.deleteComment(comment) }
            }
        } message: { _ in
            Text("Отзыв пропадёт с сайта. Это не отменить.")
        }
        // Writing turned off in Settings meanwhile: nothing stays open.
        .onChange(of: writesComments) { _, on in
            if !on { openComposer = nil }
        }
    }

    private func toggleSpoiler(_ comment: Comment) {
        if revealedSpoilers.contains(comment.id) {
            revealedSpoilers.remove(comment.id)
        } else {
            revealedSpoilers.insert(comment.id)
        }
    }

    /// «Ответить», and «Изменить» and «Удалить» where the site offers them, while writing is on.
    private func actions(for comment: Comment) -> CommentActions? {
        guard writesComments else { return nil }
        return CommentActions(
            isDeleting: model.deletingComments.contains(comment.id),
            reply: { toggleComposer(.reply(comment.id)) },
            edit: comment.isOwn && comment.editArea != nil ? { toggleComposer(.edit(comment.id)) } : nil,
            delete: comment.isOwn && comment.deleteHash != nil ? { pendingDelete = comment } : nil
        )
    }

    private func toggleComposer(_ mode: CommentComposer.Mode) {
        withAnimation(Motion.hover) {
            openComposer = openComposer == mode ? nil : mode
        }
    }

    /// The reply under the review it answers, a step further in; the change in the review's place.
    @ViewBuilder
    private func inlineComposer(for comment: Comment) -> some View {
        if writesComments, let mode = openComposer, mode == .reply(comment.id) || mode == .edit(comment.id) {
            let depth = mode == .reply(comment.id) ? comment.depth + 1 : comment.depth
            CommentComposer(model: model, mode: mode, comment: comment) {
                withAnimation(Motion.hover) { openComposer = nil }
            }
            .id(mode)
            .padding(.leading, CGFloat(min(depth, 4)) * 36)
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private var cinemaBody: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionHeader(Text("Отзывы")) {
                Text(verbatim: "\(max(total, model.comments.count))")
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if writesComments {
                CommentComposer(model: model, mode: .new)
            }

            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(model.comments) { comment in
                    CommentCard(
                        comment: comment,
                        isRevealed: revealedSpoilers.contains(comment.id),
                        isLiking: model.likingComments.contains(comment.id),
                        toggleSpoiler: { toggleSpoiler(comment) },
                        toggleLike: { Task { await model.toggleLike(comment) } },
                        actions: actions(for: comment)
                    )
                    inlineComposer(for: comment)
                }
            }

            if let error = model.commentsError {
                Text(error.localizedDescription)
                    .foregroundStyle(.secondary)
            }
            if model.commentsError != nil || model.hasMoreComments {
                Button {
                    Task { await model.loadMoreComments() }
                } label: {
                    HStack(spacing: 8) {
                        if model.isLoadingComments { SpinnerRing(size: 14, lineWidth: 2) }
                        Text(model.commentsError != nil ? "Повторить" : "Показать ещё отзывы")
                    }
                }
                .buttonStyle(GlassButtonStyle(height: 34))
                .disabled(model.isLoadingComments)
            } else if model.isLoadingComments {
                SpinnerRing(size: 24)
            }
        }
        .padding(.horizontal, Metrics.margin)
    }

    // The first design's section, as it was.
    @ViewBuilder
    private var classicBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Отзывы (\(max(total, model.comments.count)))")
                .font(.title2.bold())

            if writesComments {
                CommentComposer(model: model, mode: .new)
            }

            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(model.comments) { comment in
                    ClassicCommentCard(
                        comment: comment,
                        isRevealed: revealedSpoilers.contains(comment.id),
                        isLiking: model.likingComments.contains(comment.id),
                        toggleSpoiler: { toggleSpoiler(comment) },
                        toggleLike: { Task { await model.toggleLike(comment) } },
                        actions: actions(for: comment)
                    )
                    inlineComposer(for: comment)
                }
            }

            if let error = model.commentsError {
                Text(error.localizedDescription)
                    .foregroundStyle(.secondary)
            }
            if model.commentsError != nil || model.hasMoreComments {
                Button {
                    Task { await model.loadMoreComments() }
                } label: {
                    HStack(spacing: 8) {
                        if model.isLoadingComments { ProgressView().controlSize(.small) }
                        Text(model.commentsError != nil ? "Повторить" : "Показать ещё отзывы")
                    }
                }
                .disabled(model.isLoadingComments)
            } else if model.isLoadingComments {
                ProgressView()
            }
        }
        .padding(.horizontal, 28)
    }
}

private struct CommentCard: View {
    let comment: Comment
    let isRevealed: Bool
    let isLiking: Bool
    let toggleSpoiler: () -> Void
    let toggleLike: () -> Void
    var actions: CommentActions?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Avatar(name: comment.author)
                VStack(alignment: .leading, spacing: 1) {
                    Text(comment.author)
                        .font(.system(size: 13, weight: .semibold))
                    Text(comment.date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if comment.canLike {
                    LikeButton(likes: comment.likes, isLiked: comment.isLiked, isBusy: isLiking, action: toggleLike)
                } else if comment.likes > 0 {
                    Label("\(comment.likes)", systemImage: "hand.thumbsup.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(text)
                .font(.system(size: 13.5))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if comment.hasSpoiler {
                Button(isRevealed ? "Скрыть спойлер" : "Показать спойлер", action: toggleSpoiler)
                    .buttonStyle(.plain)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.orange)
            }
            if let actions {
                actions
            }
        }
        .padding(16)
        .frame(maxWidth: 900, alignment: .leading)
        .surface(cornerRadius: Radius.panel)
        // Replies step in under their parent, along a thread line.
        .overlay(alignment: .leading) {
            if comment.depth > 0 {
                Capsule()
                    .fill(Brand.stroke)
                    .frame(width: 2)
                    .padding(.vertical, 6)
                    .offset(x: -18)
            }
        }
        .padding(.leading, CGFloat(min(comment.depth, 4)) * 36)
    }

    private var text: AttributedString {
        var result = AttributedString()
        for part in comment.parts {
            var piece = AttributedString(part.isSpoiler && !isRevealed ? String(localized: "[спойлер]") : part.text)
            if part.isSpoiler { piece.foregroundColor = .orange }
            result += piece
        }
        return result
    }
}

/// A round badge with the first letter of a name, in a color of its own for each name, so a thread's
/// voices tell apart at a glance.
private struct Avatar: View {
    let name: String

    private static let hues: [Color] = [
        Color(red: 0.95, green: 0.42, blue: 0.48), Color(red: 0.36, green: 0.62, blue: 0.98),
        Color(red: 0.98, green: 0.66, blue: 0.25), Color(red: 0.66, green: 0.5, blue: 0.98),
        Color(red: 0.27, green: 0.76, blue: 0.58), Color(red: 0.3, green: 0.75, blue: 0.85),
    ]

    var body: some View {
        // A stable sum of the letters, unlike `hashValue`, which changes each launch.
        let index = name.unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % Self.hues.count
        let hue = Self.hues[index]
        Text(verbatim: name.first.map { String($0).uppercased() } ?? "?")
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(LinearGradient(colors: [hue, hue.opacity(0.75)], startPoint: .top, endPoint: .bottom), in: Circle())
            .accessibilityHidden(true)
    }
}

/// The site's "Поддерживаю!": a thumb with the count, filled once the account has liked the comment;
/// a second click takes the like back.
private struct LikeButton: View {
    let likes: Int
    let isLiked: Bool
    let isBusy: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: isLiked ? "hand.thumbsup.fill" : "hand.thumbsup")
                if likes > 0 {
                    Text("\(likes)").monospacedDigit()
                }
            }
            .font(.caption)
            .foregroundStyle(isLiked ? AnyShapeStyle(Brand.rose) : AnyShapeStyle(isHovered ? .primary : .secondary))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isHovered ? Brand.hover : .clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .opacity(isBusy ? 0.5 : 1)
        .onHover { isHovered = $0 }
        .help(isLiked ? "Убрать лайк" : "Поддерживаю!")
        .accessibilityLabel(isLiked ? "Убрать лайк" : "Поддерживаю!")
        .accessibilityValue("\(likes)")
        .animation(Motion.hover, value: isLiked)
        // The first design's thumb didn't bounce: its value never changes there.
        .symbolEffect(.bounce, value: DesignVersion.isClassicLayout ? false : isLiked)
    }
}

// MARK: - Версия 1

// The first design's episode tiles, table rows and review cards, as they were before «Кинозал».

/// A section title in the details page, aligned with the header.
private struct SectionTitle: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .font(.title2.bold())
            .padding(.horizontal, 28)
    }
}

private struct ClassicEpisodeCard: View {
    let episode: Episode
    let entry: WatchProgressStore.Entry?
    /// Marked "просмотрено" on the site.
    var isWatched = false
    /// Set when the episode is in the site's schedule, so its mark can be changed from the context menu.
    var onToggleWatched: (() -> Void)? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                Brand.placeholder
                Image(systemName: "play.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.primary.opacity(0.25))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(episode.title)
                            .font(.headline)
                            .lineLimit(2)
                        Spacer()
                        if entry?.isFinished == true || isWatched {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    }
                    if let entry, !entry.isFinished, !isWatched {
                        ProgressView(value: entry.fraction)
                            .tint(.accentColor)
                    }
                }
                .padding(12)
            }
            .frame(height: 110)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .hoverLift()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(action: action) {
                Label("Смотреть", systemImage: "play.fill")
            }
            if let onToggleWatched {
                Button(action: onToggleWatched) {
                    Label(isWatched ? "Снять отметку «просмотрено»" : "Отметить просмотренной",
                          systemImage: isWatched ? "eye.slash" : "eye")
                }
            }
        }
    }
}

private struct ClassicScheduleRow: View {
    let episode: ScheduleEpisode
    let isWatched: Bool
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 18) {
            Text(episode.label)
                .font(.headline)
                .frame(width: 90, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(episode.title.isEmpty ? String(localized: "Без названия") : episode.title)
                    .lineLimit(1)
                if let original = episode.originalTitle {
                    Text(original)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(episode.date)
                .foregroundStyle(.secondary)
            Label(episode.isReleased ? "Вышла" : "Ожидается",
                  systemImage: episode.isReleased ? "checkmark.circle.fill" : "clock")
                .font(.callout)
                .foregroundStyle(episode.isReleased ? .green : .orange)
                .frame(width: 110, alignment: .leading)
            Button(action: onToggle) {
                Label(isWatched ? "Просмотрено" : "Не просмотрено", systemImage: isWatched ? "eye.fill" : "eye.slash")
                    .frame(width: 140, alignment: .leading)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(isWatched ? Color.accentColor : .secondary)
            .help(isWatched ? "Удалить эпизод из просмотренных" : "Отметить эпизод как просмотренный")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// A part of the franchise; the one being viewed is marked and not a link.
private struct ClassicFranchiseRow: View {
    let part: FranchisePart
    @State private var isHovered = false

    var body: some View {
        if let path = part.path {
            NavigationLink(value: MediaItem(path: path, title: part.title, subtitle: part.year, posterURL: nil, kind: .unknown, badge: nil)) {
                content
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
        } else {
            content
        }
    }

    private var content: some View {
        HStack(spacing: 18) {
            Text("Часть \(part.number)")
                .font(.headline)
                .frame(width: 90, alignment: .leading)
            Text(part.title)
                .lineLimit(1)
                .foregroundStyle(part.isCurrent ? Color.accentColor : .primary)
                .help(part.title)
            Spacer()
            Text(part.year)
                .foregroundStyle(.secondary)
            Group {
                if part.isCurrent {
                    Text("Сейчас")
                        .font(.callout.bold())
                        .foregroundStyle(Color.accentColor)
                } else if let rating = part.rating {
                    Label(rating, systemImage: "star.fill")
                        .font(.callout)
                        .foregroundStyle(Brand.gold)
                }
            }
            .frame(width: 80, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(isHovered ? Brand.hover : .clear)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .contentShape(Rectangle())
    }
}

private struct ClassicCommentCard: View {
    let comment: Comment
    let isRevealed: Bool
    let isLiking: Bool
    let toggleSpoiler: () -> Void
    let toggleLike: () -> Void
    var actions: CommentActions?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(comment.author)
                    .font(.headline)
                Text(comment.date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if comment.canLike {
                    LikeButton(likes: comment.likes, isLiked: comment.isLiked, isBusy: isLiking, action: toggleLike)
                } else if comment.likes > 0 {
                    Label("\(comment.likes)", systemImage: "hand.thumbsup.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if comment.hasSpoiler {
                Button(isRevealed ? "Скрыть спойлер" : "Показать спойлер", action: toggleSpoiler)
                    .buttonStyle(.link)
                    .foregroundStyle(.orange)
            }
            if let actions {
                actions
            }
        }
        .padding(16)
        .frame(maxWidth: 900, alignment: .leading)
        .background(Brand.panel, in: RoundedRectangle(cornerRadius: 12))
        // Replies step in under their parent.
        .padding(.leading, CGFloat(min(comment.depth, 4)) * 36)
    }

    private var text: AttributedString {
        var result = AttributedString()
        for part in comment.parts {
            var piece = AttributedString(part.isSpoiler && !isRevealed ? String(localized: "[спойлер]") : part.text)
            if part.isSpoiler { piece.foregroundColor = .orange }
            result += piece
        }
        return result
    }
}

// MARK: - Версия 4

/// «Минимум»'s episode: one line with its name and how far it was watched. Plays on a click; its
/// «просмотрено» mark changes from the context menu, as on the tiles.
private struct TextEpisodeRow: View {
    let episode: Episode
    let entry: WatchProgressStore.Entry?
    var isWatched = false
    var onToggleWatched: (() -> Void)? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "play.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                Text(episode.title)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Spacer(minLength: 12)
                if entry?.isFinished == true || isWatched {
                    Text("Просмотрено")
                        .foregroundStyle(.secondary)
                } else if let entry {
                    Text(entry.fraction, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 13))
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(action: action) {
                Label("Смотреть", systemImage: "play.fill")
            }
            if let onToggleWatched {
                Button(action: onToggleWatched) {
                    Label(isWatched ? "Снять отметку «просмотрено»" : "Отметить просмотренной",
                          systemImage: isWatched ? "eye.slash" : "eye")
                }
            }
        }
    }
}
