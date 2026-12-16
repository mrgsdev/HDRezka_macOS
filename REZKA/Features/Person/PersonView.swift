import SwiftUI

/// An actor's or a director's page: photo, the site's info table, and a shelf of titles per role.
struct PersonView: View {
    let person: PersonLink

    private enum LoadState {
        case loading
        case loaded(PersonDetails)
        case failed(Error)
    }

    @State private var state = LoadState.loading
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            switch state {
            case .loading:
                LoadingView()
            case let .failed(error):
                ErrorStateView(error: error) { await load() }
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
            if DesignVersion.isClassicLayout {
                Brand.background
            } else {
                backdrop
            }
        }
        .navigationTitle(person.name)
        .animation(Motion.fade, value: isLoaded)
        .task {
            if case .loading = state { await load() }
        }
    }

    private var isLoaded: Bool {
        if case .loaded = state { true } else { false }
    }

    private func load() async {
        guard let path = person.path else { return }
        state = .loading
        do {
            state = .loaded(try await RezkaClient.shared.person(path: path))
        } catch where !error.isCancellation {
            state = .failed(error)
            AuthSession.shared.handle(error)
        } catch {}
    }

    /// The photo, blurred into a wash over the top of the page, as on a title's page.
    private var backdrop: some View {
        Brand.canvas
            .overlay(alignment: .top) {
                if case let .loaded(details) = state {
                    PosterImage(url: details.photoURL ?? person.photoURL)
                        .frame(height: 560)
                        .blur(radius: 80)
                        .saturation(1.3)
                        .opacity(colorScheme == .dark ? 0.42 : 0.35)
                        .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                        .transition(.opacity)
                }
            }
            .clipped()
            .ignoresSafeArea()
    }

    private func content(_ details: PersonDetails) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.sectionSpacing - 8) {
                HStack(alignment: .top, spacing: 36) {
                    PosterImage(url: details.photoURL ?? person.photoURL)
                        .frame(width: 210, height: 315)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous).strokeBorder(Brand.stroke))
                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.5 : 0.2), radius: 26, y: 14)
                        .reveal(distance: 0)

                    VStack(alignment: .leading, spacing: 12) {
                        Text(details.name)
                            .font(.heroTitle)
                            .tracking(-0.4)
                            .textSelection(.enabled)
                        if let original = details.originalName {
                            Text(original)
                                .font(.system(size: 17))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 10) {
                            ForEach(details.info, id: \.self) { row in
                                GridRow {
                                    Text(row.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text(row.value)
                                        .font(.system(size: 14))
                                        .textSelection(.enabled)
                                }
                            }
                        }
                        .padding(.top, 10)
                    }
                    .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
                    .reveal(delay: 0.08, distance: 20)
                }
                .padding(.horizontal, Metrics.margin)

                if details.careers.isEmpty {
                    Text("На сайте пока нет фильмов и сериалов с этим человеком.")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, Metrics.margin)
                }
                ForEach(details.careers) { career in
                    MediaRow(items: career.items) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(career.title)
                            if let stats = career.stats {
                                Text(stats)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 32)
        }
    }

    // MARK: Версия 1

    /// The first design's page: the photo and the info table on the plain background.
    private func classicContent(_ details: PersonDetails) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                HStack(alignment: .top, spacing: 30) {
                    // «Минимум» has the page without the photo.
                    if !DesignVersion.isText {
                        PosterImage(url: details.photoURL ?? person.photoURL)
                            .frame(width: 200, height: 300)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .shadowUnlessEco(color: .black.opacity(0.4), radius: 20, y: 8)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text(details.name)
                            .font(.largeTitle.bold())
                            .textSelection(.enabled)
                        if let original = details.originalName {
                            Text(original)
                                .font(.title3)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 8) {
                            ForEach(details.info, id: \.self) { row in
                                GridRow {
                                    Text(row.title)
                                        .font(.callout.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    Text(row.value)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                        .padding(.top, 8)
                    }
                    .frame(maxWidth: 820, alignment: .leading)
                }
                .padding(.horizontal, 28)

                if details.careers.isEmpty {
                    Text("На сайте пока нет фильмов и сериалов с этим человеком.")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 28)
                }
                ForEach(details.careers) { career in
                    MediaRow(items: career.items) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(career.title)
                            if let stats = career.stats {
                                Text(stats)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 28)
        }
    }
}

/// A small round photo of a person, or a silhouette when the site has none.
struct PersonPhoto: View {
    let url: URL?

    @ViewBuilder
    var body: some View {
        // «Минимум» shows no photo: the name beside it is enough.
        if !DesignVersion.isText {
            photo
        }
    }

    private var photo: some View {
        Group {
            if let url {
                PosterImage(url: url)
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(.secondary)
            }
        }
        .clipShape(Circle())
    }
}
