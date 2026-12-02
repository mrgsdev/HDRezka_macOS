import SwiftUI

/// The site's collections ("Фильмы Netflix", "Сериалы 2024 года"…), with announcements first.
struct CollectionsView: View {
    let model: CollectionsModel

    private let columns = [GridItem(.adaptive(minimum: 220, maximum: 300), spacing: 20, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 26) {
                    CollectionCard(listing: .announcements, coverURL: nil, count: nil, icon: "megaphone")
                    ForEach(model.items) { collection in
                        CollectionCard(listing: collection.listing, coverURL: collection.coverURL, count: collection.count)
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
            .padding(Metrics.margin)
        }
        .screenBackground()
        .navigationTitle("Подборки")
        .task {
            if model.items.isEmpty { await model.loadMore() }
        }
    }
}

private struct CollectionCard: View {
    let listing: Listing
    let coverURL: URL?
    let count: Int?
    /// Drawn instead of a cover, for entries the site shows without one.
    var icon: String? = nil

    var body: some View {
        NavigationLink(value: listing) {
            VStack(alignment: .leading, spacing: 8) {
                Color.clear
                    .aspectRatio(250 / 144, contentMode: .fit)
                    .overlay {
                        if let icon {
                            ZStack {
                                Brand.placeholder
                                Image(systemName: icon).font(.system(size: 44)).foregroundStyle(.secondary)
                            }
                        } else {
                            PosterImage(url: coverURL)
                        }
                    }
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
                    .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 10))
                    .hoverEffect(.lift)

                Text(listing.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
