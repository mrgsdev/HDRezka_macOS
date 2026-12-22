import SwiftUI

struct DetailsView: View {
    let item: MediaItem

    @State private var model: DetailsModel
    @Environment(WatchProgressStore.self) private var progress
    @Environment(AuthSession.self) private var auth
    @Environment(\.colorScheme) private var colorScheme
    @State private var isCreatingFolder = false
    @State private var newFolderName = ""
    /// The score a star click asks to confirm: a vote can't be changed later.
    @State private var pendingRating: Int?
    @AppStorage(CommentWriting.key) private var writesComments = false

    init(item: MediaItem) {
        self.item = item
        _model = State(initialValue: DetailsModel(item: item))
    }

    var body: some View {
        ZStack {
            switch model.state {
            case .loading:
                LoadingView()
            case let .failed(error):
                ErrorStateView(error: error) { await model.load() }
            case let .loaded(details):
                if DesignVersion.isClassicLayout {
                    classicContent(details)
                } else {
                    content(details)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if DesignVersion.isStill {
                // No blurred poster behind the page: a large blur is the costliest thing on it.
                Brand.canvas.ignoresSafeArea()
            } else if DesignVersion.isClassicLayout {
                classicBackdrop
            } else {
                backdrop
            }
        }
        .navigationTitle(model.details?.title ?? item.title)
        .task { await model.loadIfNeeded() }
        .onReceive(NotificationCenter.default.publisher(for: .dubChangedInPlayer)) { note in
            Task { await model.dubChanged(note) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .bookmarksChanged)) { model.bookmarkAdded($0) }
        .alert("Новая папка закладок", isPresented: $isCreatingFolder) {
            TextField("Название", text: $newFolderName)
            Button("Создать и добавить") {
                let name = newFolderName
                Task { await model.createBookmarkFolder(named: name) }
            }
            Button("Отмена", role: .cancel) {}
        }
        .alert("Не получилось", isPresented: Binding(
            get: { model.actionError != nil },
            set: { if !$0 { model.actionError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionError ?? "")
        }
        .alert("Оценить на \(pendingRating ?? 0) из 10?", isPresented: Binding(
            get: { pendingRating != nil },
            set: { if !$0 { pendingRating = nil } }
        ), presenting: pendingRating) { score in
            Button("Оценить") { Task { await model.rate(score) } }
            Button("Отмена", role: .cancel) {}
        } message: { _ in
            Text("Сайт принимает одну оценку от аккаунта, изменить её потом не получится.")
        }
    }

    /// The poster, blurred and brightened into a wash of its own colors over the top of the page.
    private var backdrop: some View {
        Brand.canvas
            .overlay(alignment: .top) {
                PosterImage(url: model.details?.posterURL ?? item.posterURL)
                    .frame(height: 640)
                    .blur(radius: 80)
                    .saturation(1.5)
                    .opacity(colorScheme == .dark ? 0.5 : 0.42)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.55), location: 0.55), .init(color: .clear, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
            }
            .clipped()
            .ignoresSafeArea()
    }

    private func content(_ details: MediaDetails) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.sectionSpacing) {
                header(details)
                    .padding(.horizontal, Metrics.margin)

                Group {
                    if details.isSeries {
                        EpisodesSection(model: model, details: details)
                    }

                    if !details.schedule.isEmpty {
                        ScheduleSection(seasons: details.schedule, model: model)
                    }

                    if let franchise = details.franchise {
                        FranchiseSection(franchise: franchise)
                    }

                    if !details.related.isEmpty {
                        MediaRow(title: "Смотрите также", items: details.related)
                    }

                    // Reviews may hold anything; kid mode leaves them out. With writing on, the section shows with
                    // no reviews too, for the first one.
                    if details.commentsCount > 0 || !model.comments.isEmpty || writesComments, !ParentalControl.shared.isOn {
                        CommentsSection(model: model, total: details.commentsCount)
                    }
                }
                .reveal(delay: 0.25, distance: 24)
            }
            .padding(.vertical, 32)
        }
    }

    // MARK: Header

    private func header(_ details: MediaDetails) -> some View {
        HStack(alignment: .top, spacing: 36) {
            HeroPoster(url: details.posterURL ?? item.posterURL)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    if let eyebrow = eyebrow(details) {
                        Text(eyebrow)
                            .font(.eyebrow)
                            .tracking(1.4)
                            .foregroundStyle(Brand.rose)
                    }
                    Text(details.title)
                        .font(.heroTitle)
                        .tracking(-0.4)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                    if !details.originalTitle.isEmpty {
                        Text(details.originalTitle)
                            .font(.system(size: 17))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                metaLine(details)
                if let ratings = details.info("Рейтинги") {
                    Label(ratings, systemImage: "star.fill")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Brand.gold)
                }
                if let rating = model.siteRating {
                    SiteRatingView(rating: rating, myRating: model.myRating, isRating: model.isRating) { score in
                        pendingRating = score
                    }
                }
                actions(details)
                    .padding(.vertical, 6)
                if model.translator?.isPremium == true, !auth.isPremium {
                    Label("Эта озвучка только для HDrezka Premium. Без подписки покажут короткое превью, выберите озвучку без короны.",
                          systemImage: "crown.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                if !details.description.isEmpty {
                    Text(details.description)
                        .font(.system(size: 14))
                        .lineSpacing(4)
                        .foregroundStyle(.primary.opacity(0.88))
                        .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
                        .textSelection(.enabled)
                }
                VStack(alignment: .leading, spacing: 12) {
                    if !details.directors.isEmpty {
                        listRow("Режиссёр") {
                            ForEach(details.directors) { personChip($0) }
                        }
                    }
                    if !details.cast.isEmpty {
                        listRow("В ролях") {
                            ForEach(details.cast) { personChip($0) }
                        }
                    } else if let cast = details.info("В ролях") {
                        Text("В ролях: \(cast)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
                    }
                    if !details.rankings.isEmpty {
                        listRow("Входит в списки") {
                            ForEach(details.rankings) { ranked in
                                listChip(ranked.listing, systemImage: "trophy.fill", place: ranked.place)
                            }
                        }
                    }
                    if !details.collections.isEmpty {
                        listRow("Из серии") {
                            ForEach(details.collections) { listChip($0, systemImage: "square.stack") }
                        }
                    }
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .reveal(delay: 0.08, distance: 20)
        }
    }

    /// «СЕРИАЛ · 2024» over the title: the kind and the year, the way a poster's tagline reads.
    private func eyebrow(_ details: MediaDetails) -> String? {
        let kind = item.kind.title ?? (details.isSeries ? MediaKind.series.title : nil)
        let year = (details.info("Дата выхода") ?? details.info("Год"))
            .flatMap { $0.firstMatch(of: /\b(18|19|20)\d{2}\b/).map { String($0.output.0) } }
        let parts = [kind?.uppercased(with: AppLanguage.locale), year].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
    }

    /// The date, country, genre and length, with the age as a small outlined tag at the end.
    private func metaLine(_ details: MediaDetails) -> some View {
        let parts = [
            details.info("Дата выхода") ?? details.info("Год"),
            details.info("Страна"),
            details.info("Жанр"),
            details.info("Время"),
        ].compactMap { $0 }
        let age = details.info("Возраст")
        let ageTag = age.flatMap { $0.firstMatch(of: /^\d+\+/).map { String($0.output) } }
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(parts.joined(separator: "  ·  "))
                .foregroundStyle(.secondary)
            if let age {
                if let ageTag {
                    OutlineTag(text: ageTag)
                        .foregroundStyle(.secondary)
                        .help(age)
                } else {
                    Text(age).foregroundStyle(.secondary)
                }
            }
        }
        .font(.system(size: 13))
    }

    /// A director or an actor with their photo; opens their page with all their titles.
    @ViewBuilder
    private func personChip(_ person: PersonLink) -> some View {
        let chip = HStack(spacing: 7) {
            PersonPhoto(url: person.photoURL)
                .frame(width: 24, height: 24)
            Text(person.name)
                .lineLimit(1)
        }

        if person.path != nil {
            NavigationLink(value: person) {
                chip
            }
            .buttonStyle(ChipButtonStyle(isSelected: false, leadingPadding: 4))
            .help("Все фильмы и сериалы: \(person.name)")
        } else {
            chip
                .font(.system(size: 13, weight: .medium))
                .padding(.leading, 4)
                .padding(.trailing, 14)
                .frame(height: 32)
                .background(Brand.panel, in: Capsule())
                .overlay(Capsule().strokeBorder(Brand.stroke))
        }
    }

    /// A labelled row of the site's info table, "Входит в списки" or "Из серии", whose chips wrap
    /// onto new lines: all of them in view, nothing to scroll sideways.
    private func listRow(_ title: LocalizedStringKey, @ViewBuilder chips: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 120, alignment: .leading)
                // Level with the text inside the chips.
                .padding(.top, 8)
            FlowLayout {
                chips()
            }
        }
        .frame(maxWidth: Metrics.readableWidth + 140, alignment: .leading)
    }

    /// A list to open: a best-of list with the title's place in it, or a collection.
    private func listChip(_ listing: Listing, systemImage: String, place: Int? = nil) -> some View {
        NavigationLink(value: listing) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .foregroundStyle(place.map { $0 <= 10 } == true ? Brand.gold : .secondary)
                Text(listing.title)
                    .lineLimit(1)
                if let place {
                    Text("\(place) место")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(ChipButtonStyle(isSelected: false))
        .help(place.map { String(localized: "\(listing.title): \($0) место") } ?? listing.title)
    }

    // MARK: Actions

    /// For a title the site is still waiting for: puts it in the "Скоро выйдет" widget until it comes out.
    private func reminderButton(_ details: MediaDetails) -> some View {
        let reminders = ReleaseReminders.shared
        let isOn = reminders.contains(item.path)
        return Button {
            if isOn {
                reminders.remove(item.path)
            } else {
                reminders.add(details, item: item)
            }
        } label: {
            // The same words either way; the filled bell says it's on.
            Label("Напомнить о выходе", systemImage: isOn ? "bell.fill" : "bell")
        }
        .help(isOn
            ? "Уже в виджете «Скоро выйдет». Нажмите, чтобы не напоминать"
            : "Показать в виджете «Скоро выйдет» и отметить, когда появится на сайте")
    }

    @ViewBuilder
    private func actions(_ details: MediaDetails) -> some View {
        // Wraps rather than squeezing labels down to icons when the window is narrow.
        FlowLayout(spacing: 12, lineSpacing: 10) {
            if !model.isAllowed {
                StatusPill("Недоступно в детском режиме", systemImage: "lock.fill")
            } else if let restriction = details.restriction {
                StatusPill("Недоступно в вашем регионе", systemImage: "globe")
                    .help(restriction)
            } else if details.upcomingStatus != nil {
                StatusPill("В ожидании", systemImage: "clock.fill", isMuted: false)
                reminderButton(details)
            } else if details.isSeries {
                if let target = model.resumeEpisode(progress: progress) {
                    let season = model.seasons.first { $0.id == target.episode.seasonId }?.title ?? ""
                    Button {
                        model.play(episode: target.episode)
                    } label: {
                        Label(target.entry == nil ? "Смотреть: \(season), \(target.episode.title)" : "Продолжить: \(season), \(target.episode.title)",
                              systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                } else if model.isLoadingEpisodes {
                    SpinnerRing(size: 20, lineWidth: 2.5)
                        .frame(height: 38)
                }
            } else {
                let entry = progress.entry(postId: details.postId, seasonId: nil, episodeId: nil)
                if let entry, !entry.isFinished, entry.position > 30 {
                    Button {
                        model.play()
                    } label: {
                        Label("Продолжить с \(entry.position.playbackTime)", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    Button {
                        model.play(from: 0, startingOver: true)
                    } label: {
                        Label("Сначала", systemImage: "backward.end.fill")
                    }
                } else {
                    Button {
                        model.play(from: 0)
                    } label: {
                        Label("Смотреть", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                }
            }

            if details.translators.count > 1 {
                Menu {
                    if let groups = model.translatorsBySelectedSeason {
                        let number = Int(groups.season.id).map { "\($0)" } ?? "«\(groups.season.title)»"
                        Section("Есть сезон \(number)") {
                            ForEach(groups.with) { translatorButton($0) }
                        }
                        Section("Нет сезона \(number)") {
                            ForEach(groups.without) { translatorButton($0) }
                        }
                    } else {
                        ForEach(details.translators) { translatorButton($0) }
                    }
                } label: {
                    Label(model.translator?.name ?? String(localized: "Озвучка"), systemImage: model.translator?.isPremium == true ? "crown.fill" : "waveform")
                }
                .menuStyle(.button)
                .buttonStyle(GlassButtonStyle(isMenu: true))
                .fixedSize()
                .help("Озвучка")
            } else if let translator = model.translator {
                // The only dub: said, not offered as a choice.
                Label(translator.name, systemImage: "waveform")
                    .labelStyle(PillLabelStyle())
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(height: 38)
            }

            if details.hasTrailer, model.isAllowed {
                Button {
                    Task { await model.openTrailer() }
                } label: {
                    Label("Трейлер", systemImage: "play.rectangle")
                }
                .disabled(model.isOpeningTrailer)
                .help("Откроется на YouTube в браузере")
            }

            if let folders = model.bookmarkFolders {
                bookmarkMenu(folders)
            }

            // Last, after the buttons: it is a hint, not an action.
            if details.translators.count > 1, let popularity = details.dubPopularity {
                DubPopularityLink(popularity: popularity, translators: details.translators, current: model.translator) { translator in
                    Task { await model.select(translator) }
                }
            }
        }
        // Everything but the main action; that one sets its own.
        .buttonStyle(GlassButtonStyle())
    }

    /// A dub in the menu: its name, Premium, and its seasons once the dubs are known to differ.
    private func translatorButton(_ translator: Translator) -> some View {
        Button {
            Task { await model.select(translator) }
        } label: {
            let title = [translator.name, translator.isPremium ? "Premium" : nil, model.seasonsHint(for: translator)]
                .compactMap { $0 }
                .joined(separator: " · ")
            if translator == model.translator {
                Label(title, systemImage: "checkmark")
            } else if translator.isPremium {
                Label(title, systemImage: "crown.fill")
            } else {
                Text(title)
            }
        }
    }

    /// Folders with a checkmark where the title is; picking one adds or removes it there.
    private func bookmarkMenu(_ folders: [BookmarkFolder]) -> some View {
        Menu {
            ForEach(folders) { folder in
                Button {
                    Task { await model.toggleBookmark(in: folder) }
                } label: {
                    if model.bookmarkedIn.contains(folder.id) {
                        Label(folder.name, systemImage: "checkmark")
                    } else {
                        Text(folder.name)
                    }
                }
            }
            Divider()
            Button {
                newFolderName = ""
                isCreatingFolder = true
            } label: {
                Label("Новая папка…", systemImage: "folder.badge.plus")
            }
        } label: {
            Label(model.bookmarkedIn.isEmpty ? "В закладки" : "В закладках",
                  systemImage: model.bookmarkedIn.isEmpty ? "bookmark" : "bookmark.fill")
        }
        .menuStyle(.button)
        .buttonStyle(GlassButtonStyle(isMenu: true))
        .fixedSize()
    }
}

// MARK: - Версия 1

/// The first design's page, as it was before «Кинозал»: a plain header with system buttons over a faint
/// poster wash. `DesignVersion.isClassicLayout` shows it; the alerts, tasks and menus' contents are shared.
extension DetailsView {
    private var classicBackdrop: some View {
        Brand.canvas
            .overlay(alignment: .top) {
                PosterImage(url: model.details?.posterURL ?? item.posterURL)
                    .frame(height: 520)
                    .blur(radius: 70)
                    .opacity(0.35)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
            }
            .clipped()
            .ignoresSafeArea()
    }

    private func classicContent(_ details: MediaDetails) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                classicHeader(details)
                    .padding(.horizontal, 28)

                if details.isSeries {
                    EpisodesSection(model: model, details: details)
                }

                if !details.schedule.isEmpty {
                    ScheduleSection(seasons: details.schedule, model: model)
                }

                if let franchise = details.franchise {
                    FranchiseSection(franchise: franchise)
                }

                if !details.related.isEmpty {
                    MediaRow(title: "Смотрите также", items: details.related)
                }

                // Reviews may hold anything; kid mode leaves them out.
                if details.commentsCount > 0 || !model.comments.isEmpty || writesComments, !ParentalControl.shared.isOn {
                    CommentsSection(model: model, total: details.commentsCount)
                }
            }
            .padding(.vertical, 28)
        }
    }

    // MARK: Header

    private func classicHeader(_ details: MediaDetails) -> some View {
        HStack(alignment: .top, spacing: 30) {
            // «Минимум» has the page without its poster.
            if !DesignVersion.isText {
                PosterImage(url: details.posterURL ?? item.posterURL)
                    .frame(width: 240, height: 360)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .shadowUnlessEco(color: .black.opacity(0.5), radius: 24, y: 10)
            }

            VStack(alignment: .leading, spacing: 14) {
                Text(details.title)
                    .font(.largeTitle.bold())
                    .textSelection(.enabled)
                if !details.originalTitle.isEmpty {
                    Text(details.originalTitle)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                classicMetaLine(details)
                if let ratings = details.info("Рейтинги") {
                    Label(ratings, systemImage: "star.fill")
                        .foregroundStyle(Brand.gold)
                }
                if let rating = model.siteRating {
                    SiteRatingView(rating: rating, myRating: model.myRating, isRating: model.isRating) { score in
                        pendingRating = score
                    }
                }
                classicActions(details)
                    .padding(.vertical, 6)
                if model.translator?.isPremium == true, !auth.isPremium {
                    Label("Эта озвучка только для HDrezka Premium. Без подписки покажут короткое превью, выберите озвучку без короны.",
                          systemImage: "crown.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                if !details.description.isEmpty {
                    Text(details.description)
                        .font(.body)
                        .lineSpacing(3)
                        .frame(maxWidth: 820, alignment: .leading)
                        .textSelection(.enabled)
                }
                if !details.directors.isEmpty {
                    classicListRow("Режиссёр") {
                        ForEach(details.directors) { classicPersonChip($0) }
                    }
                }
                if !details.cast.isEmpty {
                    classicListRow("В ролях") {
                        ForEach(details.cast) { classicPersonChip($0) }
                    }
                } else if let cast = details.info("В ролях") {
                    Text("В ролях: \(cast)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 820, alignment: .leading)
                }
                if !details.rankings.isEmpty {
                    classicListRow("Входит в списки") {
                        ForEach(details.rankings) { ranked in
                            classicListChip(ranked.listing, systemImage: "trophy.fill", place: ranked.place)
                        }
                    }
                }
                if !details.collections.isEmpty {
                    classicListRow("Из серии") {
                        ForEach(details.collections) { classicListChip($0, systemImage: "square.stack") }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func classicMetaLine(_ details: MediaDetails) -> some View {
        let parts = [
            details.info("Дата выхода") ?? details.info("Год"),
            details.info("Страна"),
            details.info("Жанр"),
            details.info("Время"),
            details.info("Возраст"),
        ].compactMap { $0 }
        return Text(parts.joined(separator: "  ·  "))
            .foregroundStyle(.secondary)
    }

    /// A director or an actor with their photo; opens their page with all their titles.
    @ViewBuilder
    private func classicPersonChip(_ person: PersonLink) -> some View {
        let chip = HStack(spacing: 6) {
            // «Минимум» has the name alone, without the photo.
            if !DesignVersion.isText {
                PersonPhoto(url: person.photoURL)
                    .frame(width: 22, height: 22)
            }
            Text(person.name)
                .lineLimit(1)
        }
        .font(.callout)
        .padding(.leading, DesignVersion.isText ? 12 : 4)
        .padding(.trailing, 12)
        .padding(.vertical, 4)
        .background(Brand.panel, in: Capsule())

        if person.path != nil {
            NavigationLink(value: person) {
                chip.contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Все фильмы и сериалы: \(person.name)")
        } else {
            chip
        }
    }

    /// A labelled row of the site's info table, "Входит в списки" or "Из серии", whose chips wrap
    /// onto new lines: all of them in view, nothing to scroll sideways.
    private func classicListRow(_ title: LocalizedStringKey, @ViewBuilder chips: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 128, alignment: .leading)
                // Level with the text inside the chips.
                .padding(.top, 6)
            FlowLayout {
                chips()
            }
        }
        .frame(maxWidth: 820, alignment: .leading)
    }

    /// A list to open: a best-of list with the title's place in it, or a collection.
    private func classicListChip(_ listing: Listing, systemImage: String, place: Int? = nil) -> some View {
        NavigationLink(value: listing) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .foregroundStyle(place.map { $0 <= 10 } == true ? Brand.gold : .secondary)
                Text(listing.title)
                    .lineLimit(1)
                if let place {
                    Text("\(place) место")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.callout)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Brand.panel, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(place.map { String(localized: "\(listing.title): \($0) место") } ?? listing.title)
    }

    @ViewBuilder
    private func classicActions(_ details: MediaDetails) -> some View {
        // Wraps rather than squeezing labels down to icons when the window is narrow.
        FlowLayout(spacing: 12, lineSpacing: 10) {
            if !model.isAllowed {
                Label("Недоступно в детском режиме", systemImage: "lock.fill")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Brand.panel, in: Capsule())
            } else if let restriction = details.restriction {
                Label("Недоступно в вашем регионе", systemImage: "globe")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Brand.panel, in: Capsule())
                    .help(restriction)
            } else if details.upcomingStatus != nil {
                Label("В ожидании", systemImage: "clock.fill")
                    .font(.headline)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Brand.panel, in: Capsule())
                reminderButton(details)
            } else if details.isSeries {
                if let target = model.resumeEpisode(progress: progress) {
                    let season = model.seasons.first { $0.id == target.episode.seasonId }?.title ?? ""
                    Button {
                        model.play(episode: target.episode)
                    } label: {
                        Label(target.entry == nil ? "Смотреть: \(season), \(target.episode.title)" : "Продолжить: \(season), \(target.episode.title)",
                              systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                } else if model.isLoadingEpisodes {
                    ProgressView().controlSize(.small)
                }
            } else {
                let entry = progress.entry(postId: details.postId, seasonId: nil, episodeId: nil)
                if let entry, !entry.isFinished, entry.position > 30 {
                    Button {
                        model.play()
                    } label: {
                        Label("Продолжить с \(entry.position.playbackTime)", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    Button {
                        model.play(from: 0, startingOver: true)
                    } label: {
                        Label("Сначала", systemImage: "backward.end.fill")
                    }
                } else {
                    Button {
                        model.play(from: 0)
                    } label: {
                        Label("Смотреть", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }

            if details.translators.count > 1 {
                Menu {
                    if let groups = model.translatorsBySelectedSeason {
                        let number = Int(groups.season.id).map { "\($0)" } ?? "«\(groups.season.title)»"
                        Section("Есть сезон \(number)") {
                            ForEach(groups.with) { translatorButton($0) }
                        }
                        Section("Нет сезона \(number)") {
                            ForEach(groups.without) { translatorButton($0) }
                        }
                    } else {
                        ForEach(details.translators) { translatorButton($0) }
                    }
                } label: {
                    Label(model.translator?.name ?? String(localized: "Озвучка"), systemImage: model.translator?.isPremium == true ? "crown.fill" : "waveform")
                }
                .fixedSize()
                .help("Озвучка")
            } else if let translator = model.translator {
                Label(translator.name, systemImage: "waveform")
                    .foregroundStyle(.secondary)
            }

            if details.hasTrailer, model.isAllowed {
                Button {
                    Task { await model.openTrailer() }
                } label: {
                    Label("Трейлер", systemImage: "play.rectangle")
                }
                .disabled(model.isOpeningTrailer)
                .help("Откроется на YouTube в браузере")
            }

            if let folders = model.bookmarkFolders {
                classicBookmarkMenu(folders)
            }

            // Last, after the buttons: it is a hint, not an action.
            if details.translators.count > 1, let popularity = details.dubPopularity {
                DubPopularityLink(popularity: popularity, translators: details.translators, current: model.translator) { translator in
                    Task { await model.select(translator) }
                }
            }
        }
        .controlSize(.large)
    }

    /// Folders with a checkmark where the title is; picking one adds or removes it there.
    private func classicBookmarkMenu(_ folders: [BookmarkFolder]) -> some View {
        Menu {
            ForEach(folders) { folder in
                Button {
                    Task { await model.toggleBookmark(in: folder) }
                } label: {
                    if model.bookmarkedIn.contains(folder.id) {
                        Label(folder.name, systemImage: "checkmark")
                    } else {
                        Text(folder.name)
                    }
                }
            }
            Divider()
            Button {
                newFolderName = ""
                isCreatingFolder = true
            } label: {
                Label("Новая папка…", systemImage: "folder.badge.plus")
            }
        } label: {
            Label(model.bookmarkedIn.isEmpty ? "В закладки" : "В закладках",
                  systemImage: model.bookmarkedIn.isEmpty ? "bookmark" : "bookmark.fill")
        }
        .fixedSize()
    }
}

/// The details page's poster: large, with a glow of its own colors under it, settling into place
/// as the page opens.
private struct HeroPoster: View {
    let url: URL?

    @State private var isShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)
        PosterImage(url: url)
            .frame(width: 260, height: 390)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Brand.stroke))
            .background {
                // The poster's own light spilling onto the page under it.
                PosterImage(url: url)
                    .frame(width: 240, height: 360)
                    .blur(radius: 36)
                    .opacity(colorScheme == .dark ? 0.75 : 0.55)
                    .offset(y: 22)
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.22), radius: 28, y: 16)
            .scaleEffect(isShown || reduceMotion ? 1 : 0.94)
            .opacity(isShown ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? Motion.fade : Motion.reveal) { isShown = true }
            }
            .accessibilityHidden(true)
    }
}
