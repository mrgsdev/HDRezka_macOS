import SwiftUI

/// "Что посмотреть?": a reel of posters that spins to a random title, or shows one at once, or a
/// scratch card hiding it; with what it landed on and buttons to watch it or roll again.
struct RouletteView: View {
    enum Mode: String {
        case reel, scratch
    }

    @Bindable var model: RouletteModel
    /// Picks at once instead of spinning the reel; remembered on this Mac.
    @AppStorage("rouletteWithoutAnimation") private var withoutAnimation = false
    @AppStorage("rouletteMode") private var mode = Mode.reel
    /// The pick the scratch card has shown, so its details wait until then.
    @State private var scratchedPick: String?

    private var menu: SectionMenu? { SiteMenu.shared.menus[model.section] }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Group {
                    if DesignVersion.isClassicLayout { classicFilters } else { filters }
                }
                .padding(.horizontal, DesignVersion.isClassicLayout ? 28 : Metrics.margin)
                if model.isEmptyForAge, let limit = ParentalControl.shared.limit {
                    Group {
                        if DesignVersion.isClassicLayout { classicEmptyForAge(limit) } else { emptyForAge(limit) }
                    }
                    .frame(height: 420)
                } else {
                    Group {
                        if mode == .scratch {
                            let item = model.phase == .done ? model.pick?.item : nil
                            ScratchCard(item: item) { scratchedPick = item?.id }
                                // A new card, a new foil.
                                .id(item?.id ?? "")
                                .frame(maxWidth: .infinity)
                        } else if DesignVersion.isText {
                            TextReel(model: model)
                        } else {
                            RouletteReel(model: model)
                        }
                    }
                    // «Минимум»'s reel is a few lines of text and needs less room.
                    .frame(height: DesignVersion.isText && mode == .reel ? 200 : 420)
                    .overlay {
                        if model.phase == .loading { LoadingPill() }
                    }

                    // Right under the reel, so rolling again is never below the fold.
                    if DesignVersion.isClassicLayout { classicControls } else { controls }
                }

                if model.phase == .done, let pick = model.pick, mode == .reel || scratchedPick == pick.item.id {
                    RouletteResult(model: pick)
                        .padding(.horizontal, DesignVersion.isClassicLayout ? 28 : Metrics.margin)
                        .transition(.opacity.combined(with: .offset(y: 12)))
                } else if let error = model.error {
                    Text(error.localizedDescription)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.vertical, 24)
            .animation(.easeOut(duration: 0.3), value: model.phase == .done)
            .animation(.easeOut(duration: 0.25), value: model.phase == .loading)
        }
        .navigationTitle("Что посмотреть?")
        .navigationSubtitle(model.section.title)
        .task { await SiteMenu.shared.loadIfNeeded() }
        .task(id: model.key) {
            // A pause first, so dragging the years or ticking several genres loads once.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await model.prepare()
        }
    }

    /// As on Kinopoisk's random film page: what kind, which genres and countries, and which years.
    private var filters: some View {
        FlowLayout(spacing: 10, lineSpacing: 12) {
            // Not shows: they are mostly concerts, which the roulette leaves out.
            ChoiceChips(options: CatalogSection.allCases.filter { $0 != .show }.map { ($0, $0.title) }, selection: $model.section)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Раздел")

            MultiChoice(
                empty: String(localized: "Все жанры"), many: String(localized: "Жанры"),
                options: (menu?.genres ?? []).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending },
                selection: $model.genres, label: \.title
            )
            .disabled(menu == nil)

            MultiChoice(
                empty: String(localized: "Все страны"), many: String(localized: "Страны"),
                options: RouletteModel.countryOptions, selection: $model.countries, label: { $0 }
            )

            Menu {
                Button {
                    model.minIMDb = nil
                } label: {
                    if model.minIMDb == nil {
                        Label("Любой рейтинг IMDb", systemImage: "checkmark")
                    } else {
                        Text("Любой рейтинг IMDb")
                    }
                }
                ForEach(RouletteModel.imdbOptions, id: \.self) { value in
                    Button {
                        model.minIMDb = value
                    } label: {
                        if model.minIMDb == value {
                            Label("IMDb от \(value.formatted(.number.locale(AppLanguage.locale)))", systemImage: "checkmark")
                        } else {
                            Text("IMDb от \(value.formatted(.number.locale(AppLanguage.locale)))")
                        }
                    }
                }
            } label: {
                if let value = model.minIMDb {
                    Text("IMDb от \(value.formatted(.number.locale(AppLanguage.locale)))")
                } else {
                    Text("Любой рейтинг IMDb")
                }
            }
            .menuStyle(.button)
            .buttonStyle(GlassButtonStyle(height: 32, isMenu: true))
            .fixedSize()
            .help("Только с таким рейтингом IMDb или выше")

            YearRangeSlider(range: $model.years, bounds: RouletteModel.allYears)
                .frame(width: 300)

            if model.hasFilters {
                Button("Сбросить", action: model.resetFilters)
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Brand.rose)
                    .frame(height: 32)
                    .transition(.opacity)
            }
        }
        .animation(Motion.fade, value: model.hasFilters)
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(model.phase == .spinning)
    }

    /// In kid mode, where nothing in the section and filters fits the age: says so in place of the reel,
    /// and offers what usually does.
    private func emptyForAge(_ limit: AgeLimit) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.shield")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 76, height: 76)
                .background(Brand.panel, in: Circle())
                .overlay(Circle().strokeBorder(Brand.stroke))
            Text("Для возраста \(limit.title) крутить \(model.section.title.lowercased()) нельзя")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("Детский режим не нашёл здесь ничего подходящего. Возраст меняется в Настройках.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                if model.section != .cartoons {
                    Button("Крутить мультфильмы") { model.section = .cartoons }
                        .buttonStyle(PrimaryButtonStyle())
                }
                if model.hasFilters {
                    Button("Сбросить фильтры", action: model.resetFilters)
                        .buttonStyle(GlassButtonStyle())
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
    }

    private var controls: some View {
        HStack(spacing: 18) {
            ChoiceChips(options: [(Mode.reel, String(localized: "Барабан")), (Mode.scratch, String(localized: "Скретч-карта"))], selection: $mode)
                .fixedSize()
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Режим")

            Button {
                Task { await model.roll(animated: mode == .reel && !withoutAnimation && !DesignVersion.isStill) }
            } label: {
                if mode == .scratch {
                    Label(model.phase == .done ? "Новая карта" : "Взять карту", systemImage: "rectangle.portrait.on.rectangle.portrait.angled.fill")
                        .frame(minWidth: 130)
                } else {
                    Label(model.phase == .done ? "Крутить ещё" : "Крутить", systemImage: "dice.fill")
                        .frame(minWidth: 130)
                }
            }
            .buttonStyle(PrimaryButtonStyle(height: 42))
            .keyboardShortcut(.defaultAction)
            // Nothing to roll from until the first list has come, unless it failed and a roll should retry.
            .disabled(model.isBusy || (model.reel.isEmpty && model.error == nil))

            // «Эко» and «Минимум» never spin the reel, so there is nothing to switch off.
            if mode == .reel, !DesignVersion.isStill {
                Toggle("Без анимации", isOn: $withoutAnimation)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Версия 1

    // The first design's system controls, as they were.

    /// As on Kinopoisk's random film page: what kind, which genres and countries, and which years.
    private var classicFilters: some View {
        FlowLayout(spacing: 12, lineSpacing: 12) {
            Picker("Раздел", selection: $model.section) {
                // Not shows: they are mostly concerts, which the roulette leaves out.
                ForEach(CatalogSection.allCases.filter { $0 != .show }) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            MultiChoice(
                empty: String(localized: "Все жанры"), many: String(localized: "Жанры"),
                options: (menu?.genres ?? []).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending },
                selection: $model.genres, label: \.title
            )
            .disabled(menu == nil)

            MultiChoice(
                empty: String(localized: "Все страны"), many: String(localized: "Страны"),
                options: RouletteModel.countryOptions, selection: $model.countries, label: { $0 }
            )

            Picker("IMDb", selection: $model.minIMDb) {
                Text("Любой рейтинг IMDb").tag(Double?.none)
                ForEach(RouletteModel.imdbOptions, id: \.self) { value in
                    Text("IMDb от \(value.formatted(.number.locale(AppLanguage.locale)))").tag(Double?.some(value))
                }
            }
            .labelsHidden()
            .fixedSize()
            .help("Только с таким рейтингом IMDb или выше")

            YearRangeSlider(range: $model.years, bounds: RouletteModel.allYears)
                .frame(width: 300)

            if model.hasFilters {
                Button("Сбросить", action: model.resetFilters)
                    .linkStyleKeepingPalette()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(model.phase == .spinning)
    }

    /// In kid mode, where nothing in the section and filters fits the age: says so in place of the reel,
    /// and offers what usually does.
    private func classicEmptyForAge(_ limit: AgeLimit) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.shield")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Для возраста \(limit.title) крутить \(model.section.title.lowercased()) нельзя")
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("Детский режим не нашёл здесь ничего подходящего. Возраст меняется в Настройках.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                if model.section != .cartoons {
                    Button("Крутить мультфильмы") { model.section = .cartoons }
                        .buttonStyle(.borderedProminent)
                }
                if model.hasFilters {
                    Button("Сбросить фильтры", action: model.resetFilters)
                }
            }
            .controlSize(.large)
            .padding(.top, 6)
        }
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
    }

    private var classicControls: some View {
        HStack(spacing: 18) {
            Picker("Режим", selection: $mode) {
                Text("Барабан").tag(Mode.reel)
                Text("Скретч-карта").tag(Mode.scratch)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Button {
                Task { await model.roll(animated: mode == .reel && !withoutAnimation && !DesignVersion.isStill) }
            } label: {
                if mode == .scratch {
                    Label(model.phase == .done ? "Новая карта" : "Взять карту", systemImage: "rectangle.portrait.on.rectangle.portrait.angled.fill")
                        .frame(minWidth: 130)
                } else {
                    Label(model.phase == .done ? "Крутить ещё" : "Крутить", systemImage: "dice.fill")
                        .frame(minWidth: 130)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            // Nothing to roll from until the first list has come, unless it failed and a roll should retry.
            .disabled(model.isBusy || (model.reel.isEmpty && model.error == nil))

            // «Эко» and «Минимум» never spin the reel, so there is nothing to switch off.
            if mode == .reel, !DesignVersion.isStill {
                Toggle("Без анимации", isOn: $withoutAnimation)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// The posters in a row: the one in the middle full size and lit from behind, the others smaller
/// and dimmer the further out. While the reel spins, its position comes from the spin each frame.
private struct RouletteReel: View {
    let model: RouletteModel

    /// Space between neighbouring cards whatever their size.
    private static let gap: CGFloat = 18
    /// Cards shrink this much per step from the middle, down to `minScale`.
    private static let shrink: CGFloat = 0.16
    private static let minScale: CGFloat = 0.62

    var body: some View {
        GeometryReader { proxy in
            let width = min(230, (proxy.size.height - 50) / 1.5)
            TimelineView(.animation(paused: model.spin == nil)) { context in
                let position = model.spin?.position(at: context.date) ?? model.position
                ZStack {
                    if !DesignVersion.isStill {
                        glow(width: width)
                    }
                    ForEach(visibleIndices(around: position), id: \.self) { index in
                        let distance = Double(index) - position
                        card(model.reel[index], width: width, distance: distance)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
    }

    private func visibleIndices(around position: Double) -> [Int] {
        guard !model.reel.isEmpty else { return [] }
        let middle = Int(position.rounded())
        return Array(max(0, middle - 6)...min(model.reel.count - 1, middle + 6))
    }

    @ViewBuilder
    private func card(_ item: MediaItem, width: CGFloat, distance: Double) -> some View {
        let away = abs(CGFloat(distance))
        let isPick = model.phase == .done && away < 0.01
        let poster = ReelCard(item: item, width: width, isLit: away < 0.5)
            .scaleEffect(max(Self.minScale, 1 - Self.shrink * away))
            .opacity(1 - 0.28 * min(away, 2.5))
            .blur(radius: DesignVersion.isStill ? 0 : min(away, 2) * 1.2)
            .offset(x: offset(for: CGFloat(distance), width: width))
            .zIndex(-Double(away))
        if isPick {
            NavigationLink(value: item) { poster }
                .buttonStyle(.plain)
                .help("Открыть карточку")
                .posterMenu(item)
        } else {
            poster
        }
    }

    /// Centre-to-centre distance summed over the shrinking widths between here and the middle,
    /// so the gaps stay even as the cards get smaller.
    private func offset(for distance: CGFloat, width: CGFloat) -> CGFloat {
        let away = abs(distance)
        let flat = (1 - Self.minScale) / Self.shrink
        let covered = away <= flat
            ? away - Self.shrink / 2 * away * away
            : flat - Self.shrink / 2 * flat * flat + Self.minScale * (away - flat)
        return (covered * width + Self.gap * away) * (distance < 0 ? -1 : 1)
    }

    private func glow(width: CGFloat) -> some View {
        let color = model.glow ?? (DesignVersion.isClassicLayout ? Color(red: 0.85, green: 0.1, blue: 0.12) : Brand.rose)
        return Ellipse()
            .fill(RadialGradient(colors: [color.opacity(0.7), color.opacity(0)], center: .center, startRadius: 0, endRadius: width * 1.5))
            // Within the reel's height, so the scroll view's edge never cuts it off straight.
            .frame(width: width * 4.2, height: width * 1.55)
            .blur(radius: 24)
            .allowsHitTesting(false)
    }
}

/// A poster with its title and year over the bottom, as on the reel.
private struct ReelCard: View {
    let item: MediaItem
    let width: CGFloat
    let isLit: Bool

    var body: some View {
        PosterImage(url: item.posterURL)
            .frame(width: width, height: width * 1.5)
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.headline)
                        .lineLimit(2)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(.white)
                .padding(14)
                .padding(.top, 30)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [.black.opacity(0), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
            }
            .clipShape(RoundedRectangle(cornerRadius: DesignVersion.isClassicLayout ? 16 : Radius.hero, style: DesignVersion.isClassicLayout ? .circular : .continuous))
            .overlay(RoundedRectangle(cornerRadius: DesignVersion.isClassicLayout ? 16 : Radius.hero, style: DesignVersion.isClassicLayout ? .circular : .continuous).strokeBorder(.white.opacity(isLit ? 0.25 : 0.1)))
            .shadowUnlessEco(color: .black.opacity(isLit ? 0.5 : 0.2), radius: isLit ? 24 : 8, y: 10)
    }
}

/// What the reel stopped on: the title, ratings and description from its page, and the buttons to watch it.
private struct RouletteResult: View {
    let model: DetailsModel
    @Environment(WatchProgressStore.self) private var progress

    @ViewBuilder
    var body: some View {
        Group {
            if DesignVersion.isClassicLayout {
                classicBody
            } else {
                cinemaBody
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .dubChangedInPlayer)) { note in
            Task { await model.dubChanged(note) }
        }
    }

    private var cinemaBody: some View {
        VStack(spacing: 10) {
            Text(model.item.title)
                .font(.system(size: 30, weight: .bold))
                .tracking(-0.3)
                .multilineTextAlignment(.center)
            if !model.item.subtitle.isEmpty {
                Text(model.item.subtitle)
                    .foregroundStyle(.secondary)
            }
            if let details = model.details {
                if let ratings = details.info("Рейтинги") {
                    Label(ratings, systemImage: "star.fill")
                        .foregroundStyle(Brand.gold)
                }
                if !details.description.isEmpty {
                    Text(details.description)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .frame(maxWidth: 680)
                }
            } else {
                SpinnerRing(size: 20, lineWidth: 2.5)
            }
            HStack(spacing: 12) {
                watchButton
                NavigationLink(value: model.item) {
                    Label("Открыть карточку", systemImage: "info.circle")
                }
                .buttonStyle(GlassButtonStyle())
            }
            .padding(.top, 6)
        }
    }

    /// Same choice as the title page's main button: the next episode, or the film from where it stopped.
    @ViewBuilder
    private var watchButton: some View {
        if !model.isAllowed {
            StatusPill("Недоступно в детском режиме", systemImage: "lock.fill")
        } else if model.details?.restriction != nil {
            StatusPill("Недоступно в вашем регионе", systemImage: "globe")
        } else if let details = model.details, details.upcomingStatus == nil {
            if details.isSeries {
                if let target = model.resumeEpisode(progress: progress) {
                    Button {
                        model.play(episode: target.episode)
                    } label: {
                        Label(target.entry == nil ? "Смотреть" : "Продолжить", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                } else if model.isLoadingEpisodes {
                    SpinnerRing(size: 20, lineWidth: 2.5)
                }
            } else {
                let entry = progress.entry(postId: details.postId, seasonId: nil, episodeId: nil)
                let resumes = entry.map { !$0.isFinished && $0.position > 30 } ?? false
                Button {
                    model.play(from: resumes ? nil : 0)
                } label: {
                    Label(resumes ? "Продолжить" : "Смотреть", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    // MARK: Версия 1

    private var classicBody: some View {
        VStack(spacing: 10) {
            // «Минимум»'s reel already shows the title in large type right above.
            if !DesignVersion.isText {
                Text(model.item.title)
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                if !model.item.subtitle.isEmpty {
                    Text(model.item.subtitle)
                        .foregroundStyle(.secondary)
                }
            }
            if let details = model.details {
                if let ratings = details.info("Рейтинги") {
                    Label(ratings, systemImage: "star.fill")
                        .foregroundStyle(Brand.gold)
                }
                if !details.description.isEmpty {
                    Text(details.description)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .frame(maxWidth: 680)
                }
            } else {
                ProgressView().controlSize(.small)
            }
            HStack(spacing: 12) {
                classicWatchButton
                NavigationLink(value: model.item) {
                    Label("Открыть карточку", systemImage: "info.circle")
                }
            }
            .controlSize(.large)
            .padding(.top, 6)
        }
    }

    /// Same choice as the title page's main button: the next episode, or the film from where it stopped.
    @ViewBuilder
    private var classicWatchButton: some View {
        if !model.isAllowed {
            Label("Недоступно в детском режиме", systemImage: "lock.fill")
                .foregroundStyle(.secondary)
        } else if model.details?.restriction != nil {
            Label("Недоступно в вашем регионе", systemImage: "globe")
                .foregroundStyle(.secondary)
        } else if let details = model.details, details.upcomingStatus == nil {
            if details.isSeries {
                if let target = model.resumeEpisode(progress: progress) {
                    Button {
                        model.play(episode: target.episode)
                    } label: {
                        Label(target.entry == nil ? "Смотреть" : "Продолжить", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                } else if model.isLoadingEpisodes {
                    ProgressView().controlSize(.small)
                }
            } else {
                let entry = progress.entry(postId: details.postId, seasonId: nil, episodeId: nil)
                let resumes = entry.map { !$0.isFinished && $0.position > 30 } ?? false
                Button {
                    model.play(from: resumes ? nil : 0)
                } label: {
                    Label(resumes ? "Продолжить" : "Смотреть", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

/// A button that opens a list of checkboxes, for picking any number of genres or countries.
private struct MultiChoice<Option: Hashable>: View {
    /// Shown with nothing picked, e.g. "Все жанры".
    let empty: String
    /// Shown with the count when several are picked, e.g. "Жанры: 3".
    let many: String
    let options: [Option]
    @Binding var selection: Set<Option>
    let label: (Option) -> String

    @State private var isOpen = false

    private var summary: String {
        switch selection.count {
        case 0: empty
        case 1: selection.first.map(label) ?? empty
        default: "\(many): \(selection.count)"
        }
    }

    @ViewBuilder
    private var button: some View {
        if DesignVersion.isClassicLayout {
            Button {
                isOpen.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text(summary)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Button {
                isOpen.toggle()
            } label: {
                Text(summary)
            }
            .buttonStyle(GlassButtonStyle(height: 32, isProminent: !selection.isEmpty, isMenu: true))
        }
    }

    var body: some View {
        button
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 8) {
                        ForEach(options, id: \.self) { option in
                            Toggle(label(option), isOn: Binding(
                                get: { selection.contains(option) },
                                set: { if $0 { selection.insert(option) } else { selection.remove(option) } }
                            ))
                            .toggleStyle(.checkbox)
                        }
                    }
                }
                .frame(maxHeight: 360)
                Group {
                    if DesignVersion.isClassicLayout {
                        Button("Сбросить") { selection = [] }
                    } else {
                        Button("Сбросить") { selection = [] }
                            .buttonStyle(GlassButtonStyle(height: 30))
                    }
                }
                .disabled(selection.isEmpty)
            }
            .padding(16)
            .frame(width: 380)
        }
    }
}

/// Two handles on one track for a span of years, like the slider on Kinopoisk's random film page.
private struct YearRangeSlider: View {
    @Binding var range: ClosedRange<Int>
    let bounds: ClosedRange<Int>

    private let handle: CGFloat = 16

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(verbatim: String(range.lowerBound))
                Spacer()
                Text("Годы")
                    .foregroundStyle(.tertiary)
                Spacer()
                Text(verbatim: String(range.upperBound))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            // The handles below say the same.
            .accessibilityHidden(true)

            GeometryReader { proxy in
                let track = proxy.size.width - handle
                let x = { (year: Int) in CGFloat(year - bounds.lowerBound) / CGFloat(bounds.count - 1) * track }
                let year = { (x: CGFloat) in bounds.lowerBound + Int((min(max(x, 0), track) / track * CGFloat(bounds.count - 1)).rounded()) }
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.quaternary)
                        .frame(height: 4)
                        .padding(.horizontal, handle / 2)
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: x(range.upperBound) - x(range.lowerBound), height: 4)
                        .offset(x: x(range.lowerBound) + handle / 2)
                    knob
                        .offset(x: x(range.lowerBound))
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("years")).onChanged { value in
                            range = min(year(value.location.x - handle / 2), range.upperBound)...range.upperBound
                        })
                        .accessibilityElement()
                        .accessibilityLabel("Первый год")
                        .accessibilityValue(Text(verbatim: String(range.lowerBound)))
                        .accessibilityAdjustableAction { direction in
                            let first = range.lowerBound + (direction == .increment ? 1 : -1)
                            range = min(max(first, bounds.lowerBound), range.upperBound)...range.upperBound
                        }
                    knob
                        .offset(x: x(range.upperBound))
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("years")).onChanged { value in
                            range = range.lowerBound...max(year(value.location.x - handle / 2), range.lowerBound)
                        })
                        .accessibilityElement()
                        .accessibilityLabel("Последний год")
                        .accessibilityValue(Text(verbatim: String(range.upperBound)))
                        .accessibilityAdjustableAction { direction in
                            let last = range.upperBound + (direction == .increment ? 1 : -1)
                            range = range.lowerBound...max(min(last, bounds.upperBound), range.lowerBound)
                        }
                }
                .frame(maxHeight: .infinity)
                .coordinateSpace(.named("years"))
            }
            .frame(height: handle + 4)
        }
        // The two handles are VoiceOver's own, each moved a year at a time: dragging is all the pointer has.
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Годы")
    }

    private var knob: some View {
        Circle()
            .fill(.white)
            .frame(width: handle, height: handle)
            .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            .overlay(Circle().strokeBorder(.black.opacity(0.1)))
    }
}

/// Over the reel while titles for the new filters load: a quiet card in the app's own colours,
/// a spinner beside the words, like the rest of the app's loading states.
private struct LoadingPill: View {
    var body: some View {
        HStack(spacing: 10) {
            SpinnerRing(size: 16, lineWidth: 2.5)
            Text("Загружается, подождите…")
                .font(.callout.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        // «Эко» and «Минимум»: an opaque fill, with no blur behind it and no shadow under it.
        .background(DesignVersion.isStill ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.regularMaterial),
                    in: Capsule())
        .overlay(Capsule().strokeBorder(Brand.stroke))
        .shadowUnlessEco(color: .black.opacity(0.25), radius: 12, y: 4)
        .transition(.opacity)
    }
}

/// «Минимум»'s reel: the title under the middle in large type, its neighbours dimmed above and below,
/// like a slot machine's window. No posters: the reel loads no picture. The pick opens its page.
private struct TextReel: View {
    let model: RouletteModel

    var body: some View {
        let middle = Int(model.position.rounded())
        VStack(spacing: 12) {
            line(at: middle - 1)
            if model.reel.indices.contains(middle) {
                let item = model.reel[middle]
                let title = VStack(spacing: 4) {
                    Text(item.title)
                        .font(.system(size: 26, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .foregroundStyle(.secondary)
                    }
                }
                if model.phase == .done {
                    NavigationLink(value: item) { title }
                        .buttonStyle(.plain)
                        .help("Открыть карточку")
                        .posterMenu(item)
                } else {
                    title
                }
            }
            line(at: middle + 1)
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func line(at index: Int) -> some View {
        Text(model.reel.indices.contains(index) ? model.reel[index].title : " ")
            .font(.system(size: 15))
            .foregroundStyle(.tertiary)
            .lineLimit(1)
            .accessibilityHidden(true)
    }
}
