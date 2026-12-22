import SwiftUI

// «Минимум», the fourth design: text in place of every poster, cover and photo. A poster costs a
// download, a decode and a texture for each card; a line of text costs none of them, so a page of fifty
// titles loads no picture at all. Shelves and grids become lists, one title to a line.

/// A title as one line: its name, year and country, the site's badge such as «1 сезон, 6 серия», and
/// its kind. Opens the title's page.
struct TextRow: View {
    let item: MediaItem

    var body: some View {
        NavigationLink(value: item) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(item.title)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .layoutPriority(1)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
                if let badge = item.badge {
                    Text(badge)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let kind = item.kind.title {
                    // Secondary, not tertiary: on the dark theme's black, tertiary text all but vanishes.
                    Text(kind)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 92, alignment: .trailing)
                }
            }
            .font(.system(size: 13))
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.title)
    }
}

/// A shelf as a short list: its title, the first few titles, and «Показать все» for the rest.
struct TextShelf<Title: View>: View {
    let items: [MediaItem]
    let actions: (MediaItem) -> [CardAction]
    let title: Title

    @State private var isExpanded = false
    private static var collapsedCount: Int { 5 }

    var body: some View {
        let shown = isExpanded ? items : Array(items.prefix(Self.collapsedCount))
        VStack(alignment: .leading, spacing: 6) {
            title
                .font(.title3.weight(.semibold))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(shown) { item in
                    TextRow(item: item)
                        .posterMenu(item, actions: actions(item))
                    Divider()
                }
            }
            if items.count > Self.collapsedCount {
                Button(isExpanded ? String(localized: "Свернуть") : String(localized: "Показать все (\(items.count))")) {
                    isExpanded.toggle()
                }
                // In the accent, not the system's blue link: the palette stays monochrome.
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .font(.system(size: 13, weight: .medium))
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: 900, alignment: .leading)
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A grid as a list: every title, one to a line, asking for more when the last one shows.
struct TextList: View {
    let items: [MediaItem]
    var onReachEnd: () async -> Void = {}
    var actions: (MediaItem) -> [CardAction] = { _ in [] }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                TextRow(item: item)
                    .posterMenu(item, actions: actions(item))
                    .onAppear {
                        if item.id == items.last?.id {
                            Task { await onReachEnd() }
                        }
                    }
                Divider()
            }
        }
        .frame(maxWidth: 900, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
