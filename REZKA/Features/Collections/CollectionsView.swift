import SwiftUI

/// The site's collections ("Фильмы Netflix", "Сериалы 2024 года"…), with announcements first.
struct CollectionsView: View {
    let model: CollectionsModel

    private let columns = [GridItem(.adaptive(minimum: 260, maximum: 380), spacing: Metrics.posterGap, alignment: .top)]

    var body: some View {
        ScrollView {
            if DesignVersion.isText {
                textList
            } else if DesignVersion.isClassicLayout {
                classicGrid
            } else {
                grid
            }
        }
        .navigationTitle("Подборки")
        .task {
            if model.items.isEmpty { await model.loadMore() }
        }
    }

    private var grid: some View {
        VStack(alignment: .leading, spacing: 24) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: Metrics.posterGap) {
                CollectionCard(listing: .announcements, coverURL: nil, count: nil, icon: "megaphone.fill")
                    .reveal()
                ForEach(Array(model.items.enumerated()), id: \.element.id) { index, collection in
                    CollectionCard(listing: collection.listing, coverURL: collection.coverURL, count: collection.count)
                        .reveal(delay: Motion.stagger((index + 1) % 6, step: 0.04))
                        .onAppear {
                            if collection.id == model.items.last?.id {
                                Task { await model.loadMore() }
                            }
                        }
                }
            }

            Group {
                if model.isLoading, model.items.isEmpty {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: Metrics.posterGap) {
                        ForEach(0..<9, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                                .fill(Brand.placeholder)
                                .aspectRatio(CollectionCard.aspectRatio, contentMode: .fit)
                                .shimmer()
                                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                        }
                    }
                    .accessibilityHidden(true)
                } else if model.isLoading {
                    SpinnerRing(size: 26).padding(30)
                } else if let error = model.error {
                    ErrorStateView(error: error) { await model.loadMore() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.vertical, 24)
    }

    // MARK: Версия 4

    /// «Минимум»: the collections as a list of names with their counts, no covers to load.
    private var textList: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            textRow(.announcements, count: nil)
            Divider()
            ForEach(model.items) { collection in
                textRow(collection.listing, count: collection.count)
                    .onAppear {
                        if collection.id == model.items.last?.id {
                            Task { await model.loadMore() }
                        }
                    }
                Divider()
            }
            Group {
                if model.isLoading {
                    ProgressView().padding(30)
                } else if let error = model.error {
                    ErrorStateView(error: error) { await model.loadMore() }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: 900, alignment: .leading)
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func textRow(_ listing: Listing, count: Int?) -> some View {
        NavigationLink(value: listing) {
            HStack(alignment: .firstTextBaseline) {
                Text(listing.title)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Spacer(minLength: 12)
                if let count {
                    Text(count, format: .number)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .font(.system(size: 13))
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Версия 1

    private let classicColumns = [GridItem(.adaptive(minimum: 250, maximum: 250), spacing: 24, alignment: .top)]

    private var classicGrid: some View {
        VStack(alignment: .leading, spacing: 24) {
            LazyVGrid(columns: classicColumns, alignment: .leading, spacing: 28) {
                ClassicCollectionCard(listing: .announcements, coverURL: nil, count: nil, icon: "megaphone")
                ForEach(model.items) { collection in
                    ClassicCollectionCard(listing: collection.listing, coverURL: collection.coverURL, count: collection.count)
                        .onAppear {
                            if collection.id == model.items.last?.id {
                                Task { await model.loadMore() }
                            }
                        }
                }
            }

            Group {
                if model.isLoading {
                    ProgressView().padding(30)
                } else if let error = model.error {
                    ErrorStateView(error: error) { await model.loadMore() }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(28)
    }
}

/// A collection as a wide cover with its name over a shade at the foot, like a poster for the list.
private struct CollectionCard: View {
    /// The site's covers, a little wider than 16:9.
    static let aspectRatio: CGFloat = 280 / 158

    let listing: Listing
    let coverURL: URL?
    let count: Int?
    /// Drawn instead of a cover, for entries the site shows without one.
    var icon: String? = nil

    var body: some View {
        NavigationLink(value: listing) {
            Color.clear
                .aspectRatio(Self.aspectRatio, contentMode: .fit)
                .overlay { cover }
                .overlay(alignment: .bottomLeading) {
                    Text(listing.title)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .shadow(color: .black.opacity(0.4), radius: 4, y: 1)
                        .padding(14)
                }
                .overlay(alignment: .topTrailing) {
                    if let count {
                        Text("\(count)")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .foregroundStyle(.white)
                            .background(.black.opacity(0.58), in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
                            .padding(9)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Brand.stroke))
                .hoverLift(scale: 1.03)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(listing.title)
    }

    /// The site's cover under a shade for the title, or the app's own rose for an entry without one.
    @ViewBuilder
    private var cover: some View {
        ZStack {
            if let icon {
                Brand.roseGradient
                Image(systemName: icon)
                    .font(.system(size: 64, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.22))
                    .rotationEffect(.degrees(-12))
                    .offset(x: 70, y: -16)
            } else {
                PosterImage(url: coverURL)
            }
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.82)], startPoint: .center, endPoint: .bottom)
        }
    }
}

// MARK: - Версия 1

/// The first design's collection: a small cover with its name under it.
private struct ClassicCollectionCard: View {
    let listing: Listing
    let coverURL: URL?
    let count: Int?
    /// Drawn instead of a cover, for entries the site shows without one.
    var icon: String? = nil

    var body: some View {
        NavigationLink(value: listing) {
            VStack(alignment: .leading, spacing: 8) {
                Group {
                    if let icon {
                        ZStack {
                            Brand.placeholder
                            Image(systemName: icon).font(.system(size: 44)).foregroundStyle(.secondary)
                        }
                    } else {
                        PosterImage(url: coverURL)
                    }
                }
                .frame(width: 250, height: 144)
                .overlay(alignment: .bottomTrailing) {
                    if let count {
                        Text("\(count)")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .foregroundStyle(.white)
                            .background(.black.opacity(0.75), in: Capsule())
                            .padding(7)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .hoverLift()

                Text(listing.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(2)
                    .frame(width: 250, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
